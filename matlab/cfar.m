% OS-CFAR with integers and counting, compared with the floating-point version.
if ~exist('params', 'var')
    parameters;
end
rng(1);

%% 1. Settings
input_scale = 1/8;                     % Same formats as in fixed_point.m
fmt = struct('x', [16, 1], 'Y', [18, 16], 'H', [18, 16], 'Hw', [18, 16], ...
             'range', [18, 1/2], 'rangew', [18, 1/2], 'RD', [18, 1/16]);
Pfa_design = 4e-5;                     % Same as the other scripts
num_rows   = 8;                        % Searched range cells
beta_bits  = 12;                       % Fractional bits of 1/alpha
snr_c      = [15, 0, -20, -28];        % SNR values to test (dB)
trials_c   = 200;                      % Trials per SNR, random single target
trials_n   = 2000;                     % Noise-only maps for the false alarm rate

k_c = [0 : params.N_fft/2 - 1, -params.N_fft/2 : -1].';
t_c = (0 : params.N_fft - 1).' / params.fs + (0 : params.M - 1) * params.T_rep;
qpsk = @() (sign(randn(params.N_fft, params.M)) + 1j*sign(randn(params.N_fft, params.M))) / sqrt(2);
echo_of = @(X, R, v) ifft(X .* exp(-1j*2*pi*k_c*params.df*2*R/params.c), params.N_fft, 1) ...
                     .* exp(1j*2*pi*(2*v/params.lambda)*t_c);

%% 2. One Example: the Target Cell and an Empty Cell
X_t = qpsk();
e_t = echo_of(X_t, 18, 4.8);
e_t = reshape(awgn(e_t(:), -20, 'measured'), size(e_t)) * input_scale;
o   = radar_chain(e_t, X_t, params, fmt);
[~, ~, info] = cfar_fixed(fftshift(o.int.RD, 2), Pfa_design, num_rows, beta_bits);
[~, best]    = max(reshape(info.P(1:num_rows, :), [], 1));
[r1, d1]     = ind2sub([num_rows, params.M], best);
r2 = 6;  d2 = 20;                      % A cell far from the target

fprintf('\n=== ONE EXAMPLE (18 m, 4.8 m/s, SNR = -20 dB) ===\n');
fprintf('alpha = %.2f, stored as 1/alpha = %d/%d, needed count = %d of %d\n', ...
        info.alpha, info.beta, 2^beta_bits, info.K, info.N_train);
fprintf('%-24s %-16s %-16s\n', '', 'Target cell', 'Empty cell');
fprintf('%-24s %-16d %-16d\n', 'Power P', info.P(r1, d1), info.P(r2, d2));
fprintf('%-24s %-16d %-16d\n', 'Limit P/alpha', info.limit(r1, d1), info.limit(r2, d2));
fprintf('%-24s %-16d %-16d\n', 'Cells below the limit', info.count(r1, d1), info.count(r2, d2));
answer = {'no', 'YES'};
fprintf('%-24s %-16s %-16s\n', 'Target?', answer{1 + (info.count(r1, d1) >= info.K)}, ...
        answer{1 + (info.count(r2, d2) >= info.K)});

%% 3. Random Targets: Do Both Versions Decide the Same?
fprintf('\n=== DECISIONS (%d trials per SNR, %d cells per map) ===\n', trials_c, num_rows*params.M);
fprintf('%-10s %-13s %-13s %-18s %-18s\n', 'SNR (dB)', 'Found float', 'Found fixed', ...
        'Different cells', 'Different peaks');
for s = 1:length(snr_c)
    n_found = [0 0];  n_diff = [0 0];
    for t = 1:trials_c
        R_t = 7.5 + 22.5*rand;   v_t = 40*rand - 20;
        X_t = qpsk();
        e_t = echo_of(X_t, R_t, v_t);
        e_t = reshape(awgn(e_t(:), snr_c(s), 'measured'), size(e_t)) * input_scale;

        o_f = radar_chain(e_t, X_t, params, []);
        o_i = radar_chain(e_t, X_t, params, fmt);
        RD_i = fftshift(o_i.int.RD, 2);
        [det_f, pk_f] = cfar_detect(o_f.RD_map, Pfa_design, num_rows, 'OS');
        [det_i, pk_i] = cfar_fixed(RD_i, Pfa_design, num_rows, beta_bits);
        n_diff = n_diff + [sum(det_f(:) ~= det_i(:)), sum(pk_f(:) ~= pk_i(:))];

        [R_h, v_h] = interpolate_peaks(o_f.RD_map, pk_f, params);
        n_found(1) = n_found(1) + any(abs(R_h - R_t) <= params.dR & abs(v_h - v_t) <= params.dv);
        [R_h, v_h] = interpolate_fixed(RD_i, pk_i, params, 8, 'approx');
        n_found(2) = n_found(2) + any(abs(R_h - R_t) <= params.dR & abs(v_h - v_t) <= params.dv);
    end
    fprintf('%-10d %-13d %-13d %-18d %-18d\n', snr_c(s), n_found(1), n_found(2), n_diff(1), n_diff(2));
end

%% 4. Noise Only: False Alarm Rate
n_false = [0 0];
for t = 1:trials_n
    X_t = qpsk();
    w_t = (randn(params.N_fft, params.M) + 1j*randn(params.N_fft, params.M)) / sqrt(2*params.N_fft);
    o_f = radar_chain(w_t, X_t, params, []);
    o_i = radar_chain(w_t, X_t, params, fmt);
    det_f = cfar_detect(o_f.RD_map, Pfa_design, num_rows, 'OS');
    det_i = cfar_fixed(fftshift(o_i.int.RD, 2), Pfa_design, num_rows, beta_bits);
    n_false = n_false + [sum(det_f(:)), sum(det_i(:))];
end
cells = trials_n * num_rows * params.M;
fprintf('\n=== FALSE ALARMS (%d noise-only cells) ===\n', cells);
fprintf('Floating point : %d  ->  %.2e\n', n_false(1), n_false(1) / cells);
fprintf('Integer        : %d  ->  %.2e\n', n_false(2), n_false(2) / cells);