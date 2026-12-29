% Test scenarios: compare the true target positions with the estimated ones.
% Every scenario is an independent experiment that uses the full radar chain.
if ~exist('params', 'var')
    parameters;
end
rng(1);

%% Scenario List
% Columns: ranges (m), velocities (m/s, + approaching), gains, SNR (dB, Inf = no noise)
scn = { 15,       0,        1,        Inf;
        18,       4.8,      1,        15;
        28,      -12,       1,        0;
        11,       1.5,      1,       -20;
       [18, 26], [0, 4.8], [1, 0.7],  15;
       [18, 26], [0, 4.8], [1, 0.7],  0 };
num_trials_s = 100;                   % Repetitions with different data and noise

%% Fixed Parts of the Radar Chain
k_s    = [0 : params.N_fft/2 - 1, -params.N_fft/2 : -1].';       % Subcarriers, FFT order
f_s    = k_s * params.df;
t_s    = (0 : params.N_fft - 1).' / params.fs + (0 : params.M - 1) * params.T_rep;
win_r  = 0.5 + 0.5*cos(2*pi*k_s/params.N_fft);                   % Hann, FFT order
win_d  = 0.5 - 0.5*cos(2*pi*(0 : params.M - 1)/params.M);
W_s    = (win_r / mean(win_r)) * (win_d / mean(win_d));

fprintf('\n=== SCENARIO RESULTS (%d trials each) ===\n', num_trials_s);
fprintf('%-4s %-9s %-19s %-19s %-9s %-10s %-10s\n', 'No', 'SNR', 'True', ...
        'Estimated (mean)', 'Found', 'R err (m)', 'v err (m/s)');

false_total = zeros(size(scn, 1), 1);
for q = 1:size(scn, 1)
    [R_true, v_true, gain, snr_q] = scn{q, :};
    num_tgt = length(R_true);
    R_all = nan(num_trials_s, num_tgt);          % Estimates of every trial
    v_all = nan(num_trials_s, num_tgt);

    for t = 1:num_trials_s
        % Transmitter: random QPSK symbols
        X_s = (sign(randn(params.N_fft, params.M)) + ...
               1j * sign(randn(params.N_fft, params.M))) / sqrt(2);

        % Echo: delay (phase in frequency) and Doppler (phase in time)
        echo = zeros(params.N_fft, params.M);
        for i = 1:num_tgt
            tau  = 2 * R_true(i) / params.c;
            fd   = 2 * v_true(i) / params.lambda;
            echo = echo + gain(i) * ifft(X_s .* exp(-1j*2*pi*f_s*tau), params.N_fft, 1) ...
                                 .* exp(1j*2*pi*fd*t_s);
        end
        if isfinite(snr_q)
            echo = reshape(awgn(echo(:), snr_q, 'measured'), size(echo));
        end

        % Receiver: FFT -> Y/X -> Hann -> IFFT -> FFT -> OS-CFAR -> interpolation
        H_s  = fft(echo, params.N_fft, 1) ./ X_s;
        RD_s = fftshift(fft(ifft(H_s .* W_s, params.N_fft, 1), params.M, 2), 2);
        [~, pk_s]    = cfar_detect(RD_s, 4e-5, 8, 'OS');
        % Without noise, CFAR would detect numerical rounding residue. Ignore
        % everything more than 100 dB below the strongest cell.
        pk_s = pk_s & abs(RD_s) > 1e-5 * max(abs(RD_s(:)));
        [R_hat, v_hat] = interpolate_peaks(RD_s, pk_s, params);

        % Match every true target with a detection closer than one cell
        for i = 1:num_tgt
            m = find(abs(R_hat - R_true(i)) <= params.dR & ...
                     abs(v_hat - v_true(i)) <= params.dv, 1);
            if ~isempty(m)
                R_all(t, i) = R_hat(m);
                v_all(t, i) = v_hat(m);
            end
        end
        false_total(q) = false_total(q) + length(R_hat) - sum(~isnan(R_all(t, :)));
    end

    % Print the results; errors are RMS values over the trials with a detection
    for i = 1:num_tgt
        ok    = ~isnan(R_all(:, i));
        R_rms = sqrt(mean((R_all(ok, i) - R_true(i)).^2));
        v_rms = sqrt(mean((v_all(ok, i) - v_true(i)).^2));
        if isfinite(snr_q), snr_txt = sprintf('%d dB', snr_q); else, snr_txt = 'no noise'; end
        fprintf('%-4d %-9s %-19s %-19s %-9s %-10.3f %-10.4f\n', q, snr_txt, ...
            sprintf('%.1f m, %.1f m/s', R_true(i), v_true(i)), ...
            sprintf('%.2f m, %.2f m/s', mean(R_all(ok, i)), mean(v_all(ok, i))), ...
            sprintf('%d/%d', sum(ok), num_trials_s), R_rms, v_rms);
    end
end
fprintf('\nFalse detections per trial  :');
fprintf('  No %d: %.2f', [1:size(scn, 1); false_total.' / num_trials_s]);
fprintf('\n');