if ~exist('params', 'var')
    parameters;
end
if ~exist('rx_stream', 'var')
    channel;
end

%% Floating-Point Reference (Radar Branch)
rx_mat         = reshape(rx_stream, params.N_fft + params.N_cp, params.M);
rx_radar_no_cp = rx_mat(params.N_cp + 1 : end, :);

Y_ref      = fft(rx_radar_no_cp, params.N_fft, 1);
H_ref      = Y_ref ./ X_grid;
range_ref  = ifft(H_ref, params.N_fft, 1);
RD_ref     = fftshift(fft(range_ref, params.M, 2), 2) / params.M;
RD_ref_dB  = 20 * log10(abs(RD_ref) + eps);

%% Bit-Width Sweep (8, 10, 12, 14, 16 bits)
bit_widths  = [8, 10, 12, 14, 16];
sqnr_list   = zeros(size(bit_widths));
ber_fxp     = zeros(size(bit_widths));
selected_bw = 12; % Chosen bit-width for visual comparison and vector export

% Prepare 10 frames at 15 dB SNR to evaluate communication BER vs. bit-width
SNR_test     = 15;
num_frames   = 10;
bits_per_sym = log2(params.mod_ord);
total_bits   = params.N_fft * params.M * bits_per_sym;
pilot_idx    = 1 : 8 : params.N_fft;

% Floating-point BER baseline at 15 dB SNR
comm_delay = 3;
comm_gain2 = 0.25;
rx_comm    = tx_stream + comm_gain2 * [zeros(comm_delay, 1); tx_stream(1 : end - comm_delay)];
rx_comm_15 = awgn(rx_comm, SNR_test, 'measured');
rc_mat     = reshape(rx_comm_15, params.N_fft + params.N_cp, params.M);
rc_no_cp   = rc_mat(params.N_cp + 1 : end, :);

Y_comm_ref = fft(rc_no_cp, params.N_fft, 1);
H_comm_ref = Y_comm_ref ./ X_grid;
H_est_ref  = zeros(params.N_fft, params.M);
for m = 1:params.M
    H_est_ref(:, m) = interp1(pilot_idx, H_comm_ref(pilot_idx, m), 1:params.N_fft, 'linear', 'extrap');
end
Y_eq_ref    = Y_comm_ref ./ H_est_ref;
bits_ref    = [real(Y_eq_ref(:)) < 0, imag(Y_eq_ref(:)) < 0].';
ber_float   = sum(tx_bits ~= bits_ref(:)) / length(tx_bits);

for b = 1:length(bit_widths)
    W = bit_widths(b);

    % --- A. Radar Fixed-Point Processing ---
    rx_q    = to_fixed(rx_radar_no_cp, W, 1); % Range [-1, 1)
    X_q     = to_fixed(X_grid, W, 1);         % Range [-1, 1)
    Y_q     = to_fixed(fft(rx_q, params.N_fft, 1), W, 3);
    H_q     = to_fixed(Y_q ./ X_q, W, 3);
    rng_q   = to_fixed(ifft(H_q, params.N_fft, 1), W, 2);
    RD_q    = to_fixed(fftshift(fft(rng_q, params.M, 2), 2) / params.M, W, 2);

    % Compute SQNR (Signal-to-Quantization-Noise Ratio)
    sig_power   = sum(abs(RD_ref(:)).^2);
    noise_power = sum(abs(RD_ref(:) - RD_q(:)).^2);
    sqnr_list(b) = 10 * log10(sig_power / noise_power);

    if W == selected_bw
        RD_sel_dB = 20 * log10(abs(RD_q) + eps);
    end

    % --- B. Communication Fixed-Point BER at 15 dB SNR ---
    err_count = 0;
    for frame = 1:num_frames
        f_bits  = randi([0 1], total_bits, 1);
        b_pairs = reshape(f_bits, 2, []).';
        f_syms  = ((1 - 2*b_pairs(:,1)) + 1j*(1 - 2*b_pairs(:,2))) / sqrt(2);
        f_X     = reshape(f_syms, params.N_fft, params.M);

        t_no_cp = ifft(f_X, params.N_fft, 1);
        t_cp    = [t_no_cp(end - params.N_cp + 1 : end, :); t_no_cp];
        f_tx    = t_cp(:);

        f_rx    = f_tx + comm_gain2 * [zeros(comm_delay, 1); f_tx(1 : end - comm_delay)];
        f_noisy = awgn(f_rx, SNR_test, 'measured');
        f_mat   = reshape(f_noisy, params.N_fft + params.N_cp, params.M);
        f_ncp   = f_mat(params.N_cp + 1 : end, :);

        % Quantize receiver signals
        f_rx_q  = to_fixed(f_ncp, W, 1);
        f_X_q   = to_fixed(f_X, W, 1);
        f_Y_q   = to_fixed(fft(f_rx_q, params.N_fft, 1), W, 3);
        f_H_q   = to_fixed(f_Y_q ./ f_X_q, W, 3);

        f_H_est = zeros(params.N_fft, params.M);
        for m = 1:params.M
            f_H_est(:, m) = interp1(pilot_idx, f_H_q(pilot_idx, m), 1:params.N_fft, 'linear', 'extrap');
        end
        f_H_est_q = to_fixed(f_H_est, W, 3);
        f_Y_eq_q  = to_fixed(f_Y_q ./ f_H_est_q, W, 3);

        rx_b_mat  = [real(f_Y_eq_q(:)) < 0, imag(f_Y_eq_q(:)) < 0].';
        err_count = err_count + sum(f_bits ~= rx_b_mat(:));
    end
    ber_fxp(b) = err_count / (total_bits * num_frames);
end

%% Export Reference Test Vectors (for Selected Bit-Width)
[~, rx_int] = to_fixed(rx_radar_no_cp(:), selected_bw, 1);
[~, X_int]  = to_fixed(X_grid(:), selected_bw, 1);
[~, RD_int] = to_fixed(RD_ref(:), selected_bw, 2);

writematrix([real(rx_int), imag(rx_int)], 'rx_input_fxp.txt', 'Delimiter', ' ');
writematrix([real(X_int),  imag(X_int)],  'x_ref_fxp.txt',    'Delimiter', ' ');
writematrix([real(RD_int), imag(RD_int)], 'rd_golden_fxp.txt','Delimiter', ' ');

%%  Summary & Visualization
idx_sel = find(bit_widths == selected_bw);
fprintf('\n=== FIXED-POINT ANALYSIS SUMMARY ===\n');
fprintf('Selected Bit-Width  : %d-bit\n', selected_bw);
fprintf('Range-Doppler SQNR  : %.2f dB\n', sqnr_list(idx_sel));
fprintf('Fixed-Point BER     : %.6f (Floating-Point: %.6f)\n', ber_fxp(idx_sel), ber_float);
fprintf('Test Vectors Saved  : rx_input_fxp.txt, x_ref_fxp.txt, rd_golden_fxp.txt\n');

range_axis = (0 : params.N_fft - 1) * params.dR;
vel_axis   = (-params.M/2 : params.M/2 - 1) * params.dv;

figure('Name', 'Fixed-Point Quantization Analysis', 'Position', [80, 80, 1100, 750]);

% Plot 1: SQNR vs. Bit-Width
subplot(2, 2, 1);
plot(bit_widths, sqnr_list, 'bo-', 'LineWidth', 1.5, 'MarkerFaceColor', 'b');
grid on; xticks(bit_widths);
xlabel('Word Length (Bits)'); ylabel('SQNR (dB)');
title('Range-Doppler Map SQNR vs. Bit-Width');

% Plot 2: BER vs. Bit-Width at 15 dB SNR
subplot(2, 2, 2);
semilogy(bit_widths, ber_fxp, 'rs-', 'LineWidth', 1.5, 'MarkerFaceColor', 'r'); hold on;
yline(1e-3, 'k--', 'BER = 10^{-3} Limit');
yline(max(ber_float, 1e-6), 'b--', 'Floating-Point Ref');
grid on; xticks(bit_widths); ylim([1e-5 1e-1]);
xlabel('Word Length (Bits)'); ylabel('Bit Error Rate (BER)');
title('Communication BER vs. Bit-Width (15 dB SNR)');

% Plot 3: Floating-Point Range-Doppler Map
subplot(2, 2, 3);
imagesc(vel_axis, range_axis(1:9), RD_ref_dB(1:9, :));
set(gca, 'YDir', 'normal'); colorbar; colormap('jet'); xlim([-150 150]);
xlabel('Radial Velocity (m/s)'); ylabel('Range (m)');
title('Floating-Point (Double) Range-Doppler Map');

% Plot 4: Selected Fixed-Point Range-Doppler Map
subplot(2, 2, 4);
imagesc(vel_axis, range_axis(1:9), RD_sel_dB(1:9, :));
set(gca, 'YDir', 'normal'); colorbar; colormap('jet'); xlim([-150 150]);
xlabel('Radial Velocity (m/s)'); ylabel('Range (m)');
title(sprintf('Fixed-Point (%d-Bit) Range-Doppler Map', selected_bw));

%% Local Helper Function: Signed Fixed-Point Quantizer
function [q_val, q_int] = to_fixed(x, total_bits, int_bits)
    frac_bits = total_bits - int_bits;
    scale     = 2^frac_bits;
    max_int   =  2^(total_bits - 1) - 1;
    min_int   = -2^(total_bits - 1);

    % Quantize real and imaginary parts separately
    re_int = min(max(round(real(x) * scale), min_int), max_int);
    im_int = min(max(round(imag(x) * scale), min_int), max_int);

    q_int = re_int + 1j * im_int;
    q_val = q_int / scale;
end