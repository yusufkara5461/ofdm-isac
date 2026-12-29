% Interpolation with integers, compared with the floating-point version.
if ~exist('params', 'var')
    parameters;
end
rng(1);

%% 1. Settings
input_scale = 1/8;                     % Same formats as in fixed_point.m
fmt = struct('x', [16, 1], 'Y', [18, 16], 'H', [18, 16], 'Hw', [18, 16], ...
             'range', [18, 1/2], 'rangew', [18, 1/2], 'RD', [18, 1/16]);
frac_sel  = 8;                         % Fractional bits used in the example
frac_list = [2, 4, 6, 8, 10];          % Fractional bits to compare
methods_i = {'sqrt', 'approx'};        % Magnitude methods to compare
snr_i     = [15, 0, -20, -28];         % SNR values to test (dB)
trials_i  = 200;                       % Trials per SNR, random single target

k_i = [0 : params.N_fft/2 - 1, -params.N_fft/2 : -1].';
t_i = (0 : params.N_fft - 1).' / params.fs + (0 : params.M - 1) * params.T_rep;
qpsk = @() (sign(randn(params.N_fft, params.M)) + 1j*sign(randn(params.N_fft, params.M))) / sqrt(2);
echo_of = @(X, R, v) ifft(X .* exp(-1j*2*pi*k_i*params.df*2*R/params.c), params.N_fft, 1) ...
                     .* exp(1j*2*pi*(2*v/params.lambda)*t_i);

%% 2. One Example, Step by Step
R_t = 18;  v_t = 4.8;
X_t = qpsk();
e_t = echo_of(X_t, R_t, v_t);
e_t = reshape(awgn(e_t(:), 15, 'measured'), size(e_t)) * input_scale;
o   = radar_chain(e_t, X_t, params, fmt);
[~, pk] = cfar_detect(o.RD_map, 4e-5, 8, 'OS');
[R_h, v_h, st] = interpolate_fixed(fftshift(o.int.RD, 2), pk, params, frac_sel, 'sqrt');

fprintf('\n=== ONE EXAMPLE (true: %.1f m, %.1f m/s, %d fractional bits) ===\n', R_t, v_t, frac_sel);
fprintf('%-34s %-24s %-24s\n', '', 'Range', 'Velocity');
fprintf('%-34s %-24s %-24s\n', 'Magnitudes [previous peak next]', ...
        sprintf('%d ', st.range_abc), sprintf('%d ', st.vel_abc));
fprintf('%-34s %-24d %-24d\n', sprintf('Shift (%d = one cell)', 2^frac_sel), st.shift_r, st.shift_v);
fprintf('%-34s %-24d %-24d\n', 'Position sent to the PC', st.pos_r, st.pos_v);
fprintf('%-34s %-24s %-24s\n', 'Result', sprintf('%.3f m', R_h(end)), sprintf('%.4f m/s', v_h(end)));

%% 3. Many Random Targets
n_snr = length(snr_i);  n_f = length(frac_list);  n_m = length(methods_i);
err_ref = nan(trials_i, 2, n_snr);             % Floating point: error in R and v
err_int = nan(trials_i, 2, n_snr, n_f, n_m);   % Integers: error in R and v
for s = 1:n_snr
    for t = 1:trials_i
        R_t = 7.5 + 22.5*rand;   v_t = 40*rand - 20;
        X_t = qpsk();
        e_t = echo_of(X_t, R_t, v_t);
        e_t = reshape(awgn(e_t(:), snr_i(s), 'measured'), size(e_t)) * input_scale;

        near = @(R, v) find(abs(R - R_t) <= params.dR & abs(v - v_t) <= params.dv, 1);

        o = radar_chain(e_t, X_t, params, []);
        [~, pk] = cfar_detect(o.RD_map, 4e-5, 8, 'OS');
        [R_h, v_h] = interpolate_peaks(o.RD_map, pk, params);
        hit = near(R_h, v_h);
        if ~isempty(hit), err_ref(t, :, s) = [R_h(hit) - R_t, v_h(hit) - v_t]; end

        o = radar_chain(e_t, X_t, params, fmt);
        [~, pk] = cfar_detect(o.RD_map, 4e-5, 8, 'OS');
        for f = 1:n_f
            for m = 1:n_m
                [R_h, v_h] = interpolate_fixed(fftshift(o.int.RD, 2), pk, params, frac_list(f), methods_i{m});
                hit = near(R_h, v_h);
                if ~isempty(hit), err_int(t, :, s, f, m) = [R_h(hit) - R_t, v_h(hit) - v_t]; end
            end
        end
    end
end

%% 4. Results
rms_of = @(x) sqrt(mean(x(~isnan(x)).^2));
for q = 1:2
    names_q = {'RANGE ERROR (m, RMS)', 'VELOCITY ERROR (m/s, RMS)'};
    fprintf('\n=== %s, %d trials per SNR ===\n', names_q{q}, trials_i);
    fprintf('%-30s', 'Method');  fprintf('%-12s', sprintf('%d dB', snr_i(1)));
    for s = 2:n_snr, fprintf('%-12s', sprintf('%d dB', snr_i(s))); end
    fprintf('\n%-30s', 'Floating point');
    for s = 1:n_snr, fprintf('%-12.4f', rms_of(err_ref(:, q, s))); end
    fprintf('\n');
    for m = 1:n_m
        for f = 1:n_f
            fprintf('%-30s', sprintf('%s, %d fractional bits', methods_i{m}, frac_list(f)));
            for s = 1:n_snr, fprintf('%-12.4f', rms_of(err_int(:, q, s, f, m))); end
            fprintf('\n');
        end
    end
end
fprintf('\nDetected targets (floating / integer):');
for s = 1:n_snr
    fprintf('  %d dB: %d/%d', snr_i(s), sum(~isnan(err_ref(:, 1, s))), sum(~isnan(err_int(:, 1, s, 1, 1))));
end
fprintf('\n');
