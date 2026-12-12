
channel;

%% Serial-to-Parallel & Remove Cyclic Prefix (CP)
rx_mat   = reshape(rx_stream, params.N_fft + params.N_cp, params.M);
rx_no_cp = rx_mat(params.N_cp + 1 : end, :); % CP-removed time-domain matrix

%% FFT Demodulation 
Y_grid = fft(rx_no_cp, params.N_fft, 1);

%% Remove Transmitted Symbols (Element-Wise Division)
% Dividing Y_grid by known X_grid removes random data modulation
H_grid = Y_grid ./ X_grid;

%% 2D-FFT Range-Doppler Map
range_prof = ifft(H_grid, params.N_fft, 1);             % IDFT along rows -> Range
RD_map     = fftshift(fft(range_prof, params.M, 2), 2); % DFT along columns -> Velocity
RD_mag_dB  = 20 * log10(abs(RD_map) + eps);

%% Channel Equalization & QPSK Demapping
% Estimate channel per symbol using pilot subcarriers 
pilot_idx = 1 : 8 : params.N_fft;
H_est     = zeros(params.N_fft, params.M);

for m = 1:params.M
    H_est(:, m) = interp1(pilot_idx, H_grid(pilot_idx, m), 1:params.N_fft, 'linear', 'extrap');
end

Y_eq = Y_grid ./ H_est; % Equalized QPSK symbols

% Demap complex symbols back to bits (Real > 0 -> 0, Real < 0 -> 1)
rx_syms_vec = Y_eq(:);
rx_I_bits   = real(rx_syms_vec) < 0;
rx_Q_bits   = imag(rx_syms_vec) < 0;

rx_bits_mat = [rx_I_bits, rx_Q_bits].';
rx_bits     = rx_bits_mat(:);

num_errors = sum(tx_bits ~= rx_bits);
ber        = num_errors / length(tx_bits);

%% Summary & Visualization
range_axis = (0 : params.N_fft - 1) * params.dR;
vel_axis   = (-params.M/2 : params.M/2 - 1) * params.dv;

fprintf('\n=== RECEIVER & ISAC SUMMARY ===\n');
fprintf('Bit Errors       : %d / %d\n', num_errors, length(tx_bits));
fprintf('Measured BER     : %.5f (Target: < 0.001 at 15 dB)\n', ber);

figure('Name', 'OFDM-ISAC Receiver Outputs', 'Position', [100, 100, 1050, 420]);

% Plot 1: 2D Range-Doppler Map (Zoomed to 0 - 60 m)
subplot(1, 2, 1);
imagesc(vel_axis, range_axis(1:9), RD_mag_dB(1:9, :));
set(gca, 'YDir', 'normal');
colorbar; colormap('jet');
xlim([-150 150]);
xlabel('Radial Velocity (m/s)');
ylabel('Range (m)');
title('2D-FFT Range-Doppler Map');

% Plot 2: Equalized QPSK Constellation
subplot(1, 2, 2);
plot(real(rx_syms_vec(1:2000)), imag(rx_syms_vec(1:2000)), 'b.');
grid on; axis equal; xlim([-1.5 1.5]); ylim([-1.5 1.5]);
xlabel('In-Phase (I)'); ylabel('Quadrature (Q)');
title(sprintf('Equalized QPSK (BER = %.4f)', ber));