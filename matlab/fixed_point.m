% Fixed-point model of the radar chain, compared with the floating-point model.
% The FFTs are computed exactly and rounded at their OUTPUT; the internal rounding
% of the FFT IP is measured separately (see check_fft_result.m).
if ~exist('rx_stream', 'var')
    channel;
end

%% 1. Word Lengths (change them here if the FPGA resources require it)
input_scale = 1/8;                    % Applied on the PC, overflow is very rare down to -28 dB
bits_in     = 16;                     % Input word length
bits_mid    = 18;                     % Word length of all later stages
make_fmt = @(b_in, b) struct( ...     % [word length, ruler limit]
    'x',      [b_in, 1], ...
    'Y',      [b, 16], ...
    'H',      [b, 16], ...
    'Hw',     [b, 16], ...
    'range',  [b, 1/2], ...
    'rangew', [b, 1/2], ...
    'RD',     [b, 1/16]);
fmt = make_fmt(bits_in, bits_mid);

%% 2. One Example: Floating Point vs. Fixed Point
rx_mat_f = reshape(rx_stream, params.N_fft + params.N_cp, params.M);
x_in     = rx_mat_f(params.N_cp + 1 : end, :) * input_scale;
ref      = radar_chain(x_in, X_grid, params, []);
fxp      = radar_chain(x_in, X_grid, params, fmt);

sqnr   = @(r, z) 10*log10(sum(abs(r(:)).^2) / sum(abs(r(:) - z(:)).^2));
stages = {'x', 'Y', 'H', 'range', 'RD'};
labels = {'Input', 'FFT output (Y)', 'Y/X (H)', 'Range IFFT', 'Doppler FFT'};

fprintf('\n=== FIXED-POINT STAGES (SNR = %d dB) ===\n', SNR_dB);
fprintf('%-16s %-6s %-10s %-12s %-12s %-10s\n', 'Stage', 'Bits', 'Ruler', 'Largest', 'SQNR (dB)', 'Overflows');
for s = 1:length(stages)
    f = fmt.(stages{s});
    v = ref.(stages{s});
    fprintf('%-16s %-6d %-10s %-12.4f %-12.1f %-10d\n', labels{s}, f(1), sprintf('+/-%g', f(2)), ...
        max(abs([real(v(:)); imag(v(:))])), sqnr(v, fxp.(stages{s})), fxp.overflow.(stages{s}));
end

%% 3. Do Both Models Find the Same Targets?
SNR_fx    = [15, 0, -20, -26, -28];   % SNR values to test (dB)
trials_fx = 100;                      % Trials per SNR, random single target
k_fx = [0 : params.N_fft/2 - 1, -params.N_fft/2 : -1].';
t_fx = (0 : params.N_fft - 1).' / params.fs + (0 : params.M - 1) * params.T_rep;
rng(1);

fprintf('\n=== FLOATING vs. FIXED POINT TARGETS (%d trials per SNR) ===\n', trials_fx);
fprintf('%-10s %-12s %-12s %-20s %-20s %-10s\n', 'SNR (dB)', 'Found float', 'Found fixed', ...
        'Max diff. R (cell)', 'Max diff. v (cell)', 'Overflows');
for s = 1:length(SNR_fx)
    n_found = [0 0];  max_diff = [0 0];  n_over = 0;
    for t = 1:trials_fx
        R_t = 7.5 + 22.5*rand;   v_t = 40*rand - 20;
        X_t = (sign(randn(params.N_fft, params.M)) + 1j*sign(randn(params.N_fft, params.M))) / sqrt(2);
        e_t = ifft(X_t .* exp(-1j*2*pi*k_fx*params.df*2*R_t/params.c), params.N_fft, 1) ...
              .* exp(1j*2*pi*(2*v_t/params.lambda)*t_fx);
        e_t = reshape(awgn(e_t(:), SNR_fx(s), 'measured'), size(e_t)) * input_scale;

        est   = nan(2, 2);                          % Rows: float, fixed; columns: R, v
        fmts  = {[], fmt};
        for m = 1:2
            o = radar_chain(e_t, X_t, params, fmts{m});
            [~, pk] = cfar_detect(o.RD_map, 4e-5, 8, 'OS');
            [R_h, v_h] = interpolate_peaks(o.RD_map, pk, params);
            hit = find(abs(R_h - R_t) <= params.dR & abs(v_h - v_t) <= params.dv, 1);
            if ~isempty(hit)
                est(m, :)  = [R_h(hit), v_h(hit)];
                n_found(m) = n_found(m) + 1;
            end
        end
        n_over = n_over + sum(cell2mat(struct2cell(o.overflow)));
        if ~any(isnan(est(:)))
            max_diff = max(max_diff, abs(est(1, :) - est(2, :)) ./ [params.dR, params.dv]);
        end
    end
    fprintf('%-10d %-12d %-12d %-20.1e %-20.1e %-10d\n', SNR_fx(s), n_found(1), n_found(2), ...
            max_diff(1), max_diff(2), n_over);
end

%% 4. Word-Length Sweep
bits_list = 8:2:20;
sq_sweep  = zeros(size(bits_list));
for w = 1:length(bits_list)
    z = radar_chain(x_in, X_grid, params, make_fmt(bits_in, bits_list(w)));
    sq_sweep(w) = sqnr(ref.RD, z.RD);
end

figure('Name', 'Fixed-Point Analysis', 'Position', [120, 120, 700, 450]);
plot(bits_list, sq_sweep, 'bo-', 'LineWidth', 1.5, 'MarkerFaceColor', 'b'); hold on;
plot(bits_mid, sq_sweep(bits_list == bits_mid), 'rs', 'MarkerSize', 12, 'LineWidth', 2);
plot(bits_list([1 end]), [40 40], 'r--', 'LineWidth', 1.2);
grid on; xticks(bits_list);
xlabel('Word Length After the Input (bits)'); ylabel('Range-Doppler Map SQNR (dB)');
legend('Input: 16 bits', sprintf('Selected: %d bits', bits_mid), 'Limit: 40 dB', 'Location', 'southeast');
exportgraphics(gcf, fullfile(params.fig_dir, 'word_length.pdf'), 'ContentType', 'vector');

%% 5. Communication: BER With the Quantized FFT Output
rc_mat = reshape(rx_comm_stream, params.N_fft + params.N_cp, params.M);
x_comm = rc_mat(params.N_cp + 1 : end, :) * input_scale;
p_idx  = (1 : 8 : params.N_fft).';
d_idx  = setdiff((1 : params.N_fft).', p_idx);
n_err  = [0 0 0];                     % Float Y/H, fixed Y/H, fixed Y*conj(H)
for m = 1:3
    fmts = {[], fmt, fmt};
    o    = radar_chain(x_comm, X_grid, params, fmts{m});
    H_p  = o.Y(p_idx, :) ./ X_grid(p_idx, :);
    H_c  = interp1(p_idx, H_p, (1 : params.N_fft).', 'linear', 'extrap');
    if m < 3
        Z = o.Y ./ H_c;
    else
        q_step = fmt.Y(2) / 2^(fmt.Y(1) - 1);      % Same word length as Y
        H_c    = round(H_c / q_step) * q_step;
        Z      = o.Y .* conj(H_c);                 % No division: signs are the same
    end
    dI   = (real(Z(d_idx, :)) < 0) ~= (real(X_grid(d_idx, :)) < 0);
    dQ   = (imag(Z(d_idx, :)) < 0) ~= (imag(X_grid(d_idx, :)) < 0);
    n_err(m) = sum(dI(:)) + sum(dQ(:));
end
fprintf('\n=== COMMUNICATION (SNR = %d dB, %d data bits) ===\n', SNR_dB, 2*numel(dI));
fprintf('Bit errors, floating point              : %d\n', n_err(1));
fprintf('Bit errors, fixed point                 : %d\n', n_err(2));
fprintf('Bit errors, fixed point, no division    : %d\n', n_err(3));

%% 6. Test Vectors for the Verilog Testbenches (integers, "I Q" per line)
% x, X_ref, Y, H, Hw : 256 subcarriers/samples of symbol 1, then symbol 2, ...
% range              : 16 range cells of symbol 1, then symbol 2, ...
% RD                 : 128 velocity cells of range cell 1, then range cell 2, ...
%                      (natural FFT order, not shifted)
vec_dir = fullfile(fileparts(which('parameters')), 'test_vectors');
if ~exist(vec_dir, 'dir'), mkdir(vec_dir); end
vec = struct('x', fxp.int.x, 'X_ref', sign(real(X_grid)) + 1j*sign(imag(X_grid)), ...
             'Y', fxp.int.Y, 'H', fxp.int.H, 'Hw', fxp.int.Hw, ...
             'range', fxp.int.range, 'RD', fxp.int.RD.');
names = fieldnames(vec);
for s = 1:length(names)
    v   = vec.(names{s});
    fid = fopen(fullfile(vec_dir, [names{s} '.txt']), 'w');
    fprintf(fid, '%d %d\n', [real(v(:)), imag(v(:))].');
    fclose(fid);
end
fprintf('\nTest vectors saved in: %s\n', vec_dir);

%% 7. Largest Value at Each Stage (basis of the input scaling and the ranges)
snr_lv    = [15, 0, -20, -24, -28];   % SNR values to test (dB)
trials_lv = 100;                      % Trials per SNR, two random targets
rng(2);

fprintf('\n=== LARGEST VALUES (%d trials per SNR, two targets) ===\n', trials_lv);
fprintf('%-10s %-10s %-10s %-10s %-10s %-10s %-10s %-10s\n', 'SNR (dB)', 'Input', ...
        'Input/4', 'Input/8', 'FFT out', 'H', 'Range', 'Doppler');
peak_of = @(z) max(abs([real(z(:)); imag(z(:))]));
for s = 1:length(snr_lv)
    top = zeros(1, 5);                % Input, Y, H, range, RD
    for t = 1:trials_lv
        X_t = (sign(randn(params.N_fft, params.M)) + 1j*sign(randn(params.N_fft, params.M))) / sqrt(2);
        e_t = zeros(params.N_fft, params.M);
        for g = [1, 0.7]              % Reflection gains of the two targets
            R_t = 7.5 + 22.5*rand;   v_t = 40*rand - 20;
            e_t = e_t + g * exp(1j*2*pi*rand) ...
                  * ifft(X_t .* exp(-1j*2*pi*k_fx*params.df*2*R_t/params.c), params.N_fft, 1) ...
                  .* exp(1j*2*pi*(2*v_t/params.lambda)*t_fx);
        end
        e_t = reshape(awgn(e_t(:), snr_lv(s), 'measured'), size(e_t));
        o   = radar_chain(e_t * input_scale, X_t, params, []);
        top = max(top, [peak_of(e_t), peak_of(o.Y), peak_of(o.H), peak_of(o.range), peak_of(o.RD)]);
    end
    fprintf('%-10d %-10.2f %-10.2f %-10.2f %-10.2f %-10.2f %-10.3f %-10.4f\n', ...
            snr_lv(s), top(1), top(1)/4, top(1)/8, top(2), top(3), top(4), top(5));
end