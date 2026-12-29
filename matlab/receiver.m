channel;

%% ===================== RADAR BRANCH (uses the echo) =====================
% Serial-to-parallel and CP removal
rx_mat   = reshape(rx_stream, params.N_fft + params.N_cp, params.M);
rx_no_cp = rx_mat(params.N_cp + 1 : end, :);

% FFT demodulation
Y_grid = fft(rx_no_cp, params.N_fft, 1);

% The radar knows X, so Y / X removes the data and leaves the channel H
H_grid = Y_grid ./ X_grid;

% Range-Doppler map
range_prof = ifft(H_grid, params.N_fft, 1);             % IFFT inside each column -> range
RD_map     = fftshift(fft(range_prof, params.M, 2), 2); % FFT inside each row     -> velocity
RD_mag_dB  = 20 * log10(abs(RD_map) + eps);

%% ============= COMMUNICATION BRANCH (uses the user's signal) =============
% Serial-to-parallel, CP removal and FFT
rxc_mat   = reshape(rx_comm_stream, params.N_fft + params.N_cp, params.M);
rxc_no_cp = rxc_mat(params.N_cp + 1 : end, :);
Y_comm    = fft(rxc_no_cp, params.N_fft, 1);

% The user knows X only on the pilot subcarriers
pilot_idx = (1 : 8 : params.N_fft).';
data_idx  = setdiff((1 : params.N_fft).', pilot_idx);

% Channel estimate on the pilots, then interpolation to all subcarriers
H_pilot = Y_comm(pilot_idx, :) ./ X_grid(pilot_idx, :);
H_est   = interp1(pilot_idx, H_pilot, (1 : params.N_fft).', 'linear', 'extrap');

% Equalization: Y / H gives the transmitted symbols
Y_eq = Y_comm ./ H_est;

% QPSK demapping (positive -> 0, negative -> 1)
rx_bits_mat = [real(Y_eq(:)) < 0, imag(Y_eq(:)) < 0].';

% BER is counted on DATA subcarriers only (pilots never produce errors)
tx_bits_3d = reshape(tx_bits,     2, params.N_fft, params.M);
rx_bits_3d = reshape(rx_bits_mat, 2, params.N_fft, params.M);
bit_errors = tx_bits_3d(:, data_idx, :) ~= rx_bits_3d(:, data_idx, :);

num_errors = sum(bit_errors(:));
num_bits   = numel(bit_errors);
ber        = num_errors / num_bits;

%% Summary & Visualization
range_axis = (0 : params.N_fft - 1) * params.dR;
vel_axis   = (-params.M/2 : params.M/2 - 1) * params.dv;

fprintf('\n=== RECEIVER & ISAC SUMMARY ===\n');
fprintf('Bit Errors       : %d / %d (data subcarriers only)\n', num_errors, num_bits);
fprintf('Measured BER     : %.6f (Target: < 0.001 at 15 dB)\n', ber);

figure('Name', 'OFDM-ISAC Receiver Outputs', 'Position', [100, 100, 1050, 420]);

% Plot 1: 2D Range-Doppler Map (Zoomed to 0 - 60 m)
subplot(1, 2, 1);
imagesc(vel_axis, range_axis(1:9), RD_mag_dB(1:9, :));
set(gca, 'YDir', 'normal');
colorbar; colormap('jet');
xlabel('Radial Velocity (m/s)');
ylabel('Range (m)');
title('2D-FFT Range-Doppler Map');

% Plot 2: Equalized QPSK Constellation (data subcarriers)
eq_data = Y_eq(data_idx, :);
subplot(1, 2, 2);
plot(real(eq_data(1:2000)), imag(eq_data(1:2000)), 'b.');
grid on; axis equal; xlim([-1.5 1.5]); ylim([-1.5 1.5]);
xlabel('In-Phase (I)'); ylabel('Quadrature (Q)');
title(sprintf('Equalized QPSK (BER = %.6f)', ber));
exportgraphics(gcf, fullfile(params.fig_dir, 'receiver_outputs.pdf'), 'ContentType', 'vector');