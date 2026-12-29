% Run directly: it calls the receiver chain if it has not been run yet.
if ~exist('RD_map', 'var')
    receiver;
end

%% 1. Windowing: Compare Spectral Leakage
% Each window is a0 - a1*cos(2*pi*n/L) + a2*cos(4*pi*n/L)
win_names = {'Rectangular (none)', 'Hann', 'Hamming', 'Blackman'};
win_coef  = [1.00  0.00  0.00;
             0.50  0.50  0.00;
             0.54  0.46  0.00;
             0.42  0.50  0.08];
num_win   = length(win_names);

n_r = (0 : params.N_fft - 1).';       % Index along subcarriers
n_d = (0 : params.M - 1);             % Index along sensing symbols
RD_win = cell(1, num_win);            % Windowed Range-Doppler maps

% Leakage is read far from both targets: 60 m, on the 0 m/s line of Target 1
r_leak = round(60 / params.dR) + 1;
d_zero = params.M/2 + 1;

fprintf('\n=== WINDOW COMPARISON ===\n');
fprintf('%-20s %-24s %-20s\n', 'Window', 'Leakage at 60 m (dB)', 'SNR loss (dB)');

for w = 1:num_win
    a    = win_coef(w, :);
    wr   = a(1) - a(2)*cos(2*pi*n_r/params.N_fft) + a(3)*cos(4*pi*n_r/params.N_fft);
    wd   = a(1) - a(2)*cos(2*pi*n_d/params.M)     + a(3)*cos(4*pi*n_d/params.M);
    loss = 10*log10(mean(wr.^2)/mean(wr)^2) + 10*log10(mean(wd.^2)/mean(wd)^2);

    wr = wr / mean(wr);               % Keep the peak level unchanged
    wd = wd / mean(wd);

    % The range window must follow the true frequency order (-N/2 ... N/2-1),
    % so the subcarriers are shifted before windowing and shifted back after it.
    H_win = ifftshift(fftshift(H_grid, 1) .* wr, 1) .* wd;

    range_w   = ifft(H_win, params.N_fft, 1);
    RD_win{w} = fftshift(fft(range_w, params.M, 2), 2);

    col     = abs(RD_win{w}(:, d_zero));
    leak_dB = 20*log10(col(r_leak) / max(col));
    fprintf('%-20s %-24.1f %-20.2f\n', win_names{w}, leak_dB, loss);
end

%% Plot: Window Comparison
figure('Name', 'Window Comparison', 'Position', [80, 80, 1050, 750]);
peak_dB = 20*log10(max(abs(RD_win{1}(:))));
for w = 1:num_win
    subplot(2, 2, w);
    imagesc(vel_axis, range_axis(1:9), 20*log10(abs(RD_win{w}(1:9, :)) + eps));
    set(gca, 'YDir', 'normal');
    clim([peak_dB - 60, peak_dB]);
    colorbar; colormap('jet');
    xlabel('Radial Velocity (m/s)'); ylabel('Range (m)');
    title(win_names{w});
end
exportgraphics(gcf, fullfile(params.fig_dir, 'window_comparison.pdf'), 'ContentType', 'vector');

%% 2. Target Detection: CFAR + Local-Peak Selection
Pfa_target    = 1e-4;                 % Requirement
Pfa_design    = 4e-5;                 % CFAR setting. The Hann window correlates neighbouring
                                      % cells and raises Pfa, so a stricter value is used.
cfar_method   = 'OS';                 % 'OS' (selected) or 'CA'
max_range_bin = 8;                    % Search 0 ... 52.5 m
RD_rect = RD_win{1};                  % No window
RD_hann = RD_win{2};                  % Selected window

[det_rect, ~]          = cfar_detect(RD_rect, Pfa_design, max_range_bin, cfar_method);
[det_hann, peaks_hann] = cfar_detect(RD_hann, Pfa_design, max_range_bin, cfar_method);

fprintf('\n=== TARGET DETECTION (%s-CFAR, Pfa < %.0e) ===\n', cfar_method, Pfa_target);
fprintf('True number of targets       : %d\n', length(target_R));
fprintf('CFAR, no window              : %d cells\n', sum(det_rect(:)));
fprintf('CFAR, Hann                   : %d cells\n', sum(det_hann(:)));
fprintf('CFAR, Hann + peak selection  : %d targets\n', sum(peaks_hann(:)));

%% 3. Interpolation: Estimate the Position Between Cells
[r_det, d_det]   = find(peaks_hann);
[R_est, v_est]   = interpolate_peaks(RD_hann, peaks_hann, params);

fprintf('\n=== TARGET ESTIMATES ===\n');
fprintf('%-10s %-22s %-22s\n', 'Detection', 'Cell centre', 'After interpolation');
for k = 1:length(r_det)
    fprintf('%-10d %-22s %-22s\n', k, ...
        sprintf('%.1f m, %.2f m/s', range_axis(r_det(k)), vel_axis(d_det(k))), ...
        sprintf('%.2f m, %.2f m/s', R_est(k), v_est(k)));
end
fprintf('True targets:\n');
for k = 1:length(target_R)
    fprintf('%-10d %.2f m, %.2f m/s\n', k, target_R(k), target_v(k));
end

%% Plot: Detection Steps
det_maps   = {det_rect, det_hann, peaks_hann};
det_titles = {'CFAR, no window', 'CFAR, Hann', 'CFAR, Hann + peak selection'};

figure('Name', 'Target Detection', 'Position', [100, 100, 1200, 380]);
for k = 1:3
    subplot(1, 3, k);
    imagesc(vel_axis, range_axis(1:max_range_bin), double(det_maps{k}(1:max_range_bin, :)));
    set(gca, 'YDir', 'normal');
    colormap(gca, 'gray'); clim([0 1]);
    hold on;
    plot(target_v, target_R, 'ro', 'MarkerSize', 10, 'LineWidth', 1.5);   % True positions
    xlabel('Radial Velocity (m/s)'); ylabel('Range (m)');
    title(sprintf('%s: %d', det_titles{k}, sum(det_maps{k}(:))));
end
exportgraphics(gcf, fullfile(params.fig_dir, 'detection_steps.pdf'), 'ContentType', 'vector');

%% 4. Communication Performance: BER vs. SNR
SNR_list   = [0:2:14, 15, 16:2:20];   % SNR values to test (dB)
num_frames = 30;                      % Repetitions at each SNR
num_err    = zeros(size(SNR_list));   % Total bit errors at each SNR
bits_frame = 2 * length(data_idx) * params.M;    % Data bits in one frame

for s = 1:length(SNR_list)
    for f = 1:num_frames

        % Transmitter: random QPSK symbols -> IFFT -> CP
        X_f   = (sign(randn(params.N_fft, params.M)) + ...
                 1j * sign(randn(params.N_fft, params.M))) / sqrt(2);
        x_f   = ifft(X_f, params.N_fft, 1);
        x_f   = [x_f(end - params.N_cp + 1 : end, :); x_f];
        tx_f  = x_f(:);

        % Communication channel: direct path + delayed path + noise
        rx_f  = tx_f + comm_gain2 * [zeros(comm_delay, 1); tx_f(1 : end - comm_delay)];
        rx_f  = awgn(rx_f, SNR_list(s), 'measured');

        % Receiver: remove CP -> FFT -> estimate H from pilots -> Y / H
        rx_f  = reshape(rx_f, params.N_fft + params.N_cp, params.M);
        Y_f   = fft(rx_f(params.N_cp + 1 : end, :), params.N_fft, 1);
        H_f   = interp1(pilot_idx, Y_f(pilot_idx, :) ./ X_f(pilot_idx, :), ...
                        (1 : params.N_fft).', 'linear', 'extrap');
        X_hat = Y_f ./ H_f;

        % Count the errors on data subcarriers only (one bit in I, one bit in Q)
        err_I = (real(X_hat(data_idx, :)) < 0) ~= (real(X_f(data_idx, :)) < 0);
        err_Q = (imag(X_hat(data_idx, :)) < 0) ~= (imag(X_f(data_idx, :)) < 0);
        num_err(s) = num_err(s) + sum(err_I(:)) + sum(err_Q(:));
    end
end

ber_curve  = num_err / (bits_frame * num_frames);
ber_theory = 0.5 * erfc(sqrt(10.^(SNR_list/10) / 2));     % Ideal channel, noise only

fprintf('\n=== BER vs. SNR (%d frames, %d bits per point) ===\n', num_frames, bits_frame*num_frames);
fprintf('%-10s %-10s %-12s %-12s\n', 'SNR (dB)', 'Errors', 'BER', 'Ideal BER');
for s = 1:length(SNR_list)
    fprintf('%-10d %-10d %-12.2e %-12.2e\n', SNR_list(s), num_err(s), ber_curve(s), ber_theory(s));
end

%% Plot: BER vs. SNR
figure('Name', 'BER vs SNR', 'Position', [120, 120, 700, 500]);
semilogy(SNR_list, ber_curve, 'bo-', 'LineWidth', 1.5, 'MarkerFaceColor', 'b'); hold on;
semilogy(SNR_list, ber_theory, 'k--', 'LineWidth', 1.2);
semilogy([0 20], [1e-3 1e-3], 'r--', 'LineWidth', 1.2);
semilogy([15 15], [1e-6 1], 'g--', 'LineWidth', 1.2);
grid on; xlim([0 20]); ylim([1e-6 1]);
xlabel('SNR (dB)'); ylabel('Bit Error Rate (BER)');
legend('Our system', 'Ideal channel (noise only)', 'Target: BER = 10^{-3}', 'SNR = 15 dB', ...
       'Location', 'southwest');
exportgraphics(gcf, fullfile(params.fig_dir, 'ber_curve.pdf'), 'ContentType', 'vector');

%% 5. Sensing Performance: Detection Probability (Pd) vs. SNR
SNR_radar  = -40:2:-20;               % Echo SNR values to test (dB)
num_trials = 200;                     % Trials at each SNR
R_limits   = [7.5, 30];               % Random target range (m)
v_limits   = [1, 20];                 % Random speed of the moving target (m/s)
case_names = {'Stationary Target', 'Moving Target'};
Pd         = zeros(2, length(SNR_radar));

% Hann window for both axes (range window in FFT order)
a      = win_coef(2, :);
wr     = ifftshift(a(1) - a(2)*cos(2*pi*n_r/params.N_fft));
wd     = a(1) - a(2)*cos(2*pi*n_d/params.M);
W_hann = (wr / mean(wr)) * (wd / mean(wd));

for c = 1:2
    for s = 1:length(SNR_radar)
        sigma = 10^(-SNR_radar(s)/20) / sqrt(2);
        for t = 1:num_trials

            % Random target position; the moving target may approach or recede
            R_t = R_limits(1) + diff(R_limits) * rand;
            v_t = (c == 2) * sign(rand - 0.5) * (v_limits(1) + diff(v_limits) * rand);

            % Channel after Y / X: delay phase x Doppler phase + noise
            % (QPSK has constant amplitude, so the division does not change the noise)
            H_t = exp(-1j*2*pi*f_sub*2*R_t/params.c) * ...
                  exp( 1j*2*pi*(2*v_t/params.lambda)*n_d*params.T_rep);
            H_t = H_t + sigma * (randn(size(H_t)) + 1j*randn(size(H_t)));

            % Same radar chain: Hann -> IFFT -> FFT -> CFAR -> peak selection
            RD_t = fftshift(fft(ifft(H_t .* W_hann, params.N_fft, 1), params.M, 2), 2);
            [~, pk] = cfar_detect(RD_t, Pfa_design, max_range_bin, cfar_method);

            % "Found" = a detection within one cell of the true position
            [r_t, d_t] = find(pk);
            found = any(abs((r_t(:) - 1)*params.dR - R_t) <= params.dR & ...
                        abs(reshape(vel_axis(d_t), [], 1) - v_t) <= params.dv);
            Pd(c, s) = Pd(c, s) + found / num_trials;
        end
    end
end

fprintf('\n=== Pd vs. SNR (%d trials per point, random target position) ===\n', num_trials);
fprintf('%-10s %-14s %-14s\n', 'SNR (dB)', 'Stationary', 'Moving');
for s = 1:length(SNR_radar)
    fprintf('%-10d %-14s %-14s\n', SNR_radar(s), ...
        sprintf('%.1f%%', 100*Pd(1, s)), sprintf('%.1f%%', 100*Pd(2, s)));
end

%% Plot: Pd vs. SNR
figure('Name', 'Pd vs SNR', 'Position', [140, 140, 1050, 420]);
for c = 1:2
    subplot(1, 2, c);
    plot(SNR_radar, 100*Pd(c, :), 'bo-', 'LineWidth', 1.5, 'MarkerFaceColor', 'b'); hold on;
    plot([-40 -20], [90 90], 'r--', 'LineWidth', 1.2);
    grid on; xlim([-40 -20]); ylim([0 105]);
    xlabel('SNR (dB)'); ylabel('Detection Probability P_d (%)');
    legend('Our system', 'Target: P_d = 90%', 'Location', 'southeast');
    title(case_names{c});
end
exportgraphics(gcf, fullfile(params.fig_dir, 'pd_curve.pdf'), 'ContentType', 'vector');

%% 6. Sensing Performance: False Alarm Probability (Pfa)
num_maps   = 2000;                    % Range-Doppler maps that contain only noise
false_cnt  = 0;

for t = 1:num_maps
    % No target: only noise enters the radar chain
    H_t  = (randn(params.N_fft, params.M) + 1j*randn(params.N_fft, params.M)) / sqrt(2);
    RD_t = fftshift(fft(ifft(H_t .* W_hann, params.N_fft, 1), params.M, 2), 2);
    det  = cfar_detect(RD_t, Pfa_design, max_range_bin, cfar_method);
    false_cnt = false_cnt + sum(det(:));          % Every detection is a false alarm
end

num_cells = num_maps * max_range_bin * params.M;
Pfa_meas  = false_cnt / num_cells;

fprintf('\n=== FALSE ALARM PROBABILITY (%s-CFAR, noise only) ===\n', cfar_method);
fprintf('Tested cells    : %d\n', num_cells);
fprintf('False alarms    : %d\n', false_cnt);
fprintf('Measured Pfa    : %.2e (Requirement: < %.0e)\n', Pfa_meas, Pfa_target);