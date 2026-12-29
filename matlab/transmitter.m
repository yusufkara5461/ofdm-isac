parameters;
rng(1);   % Fixed seed: same bits and noise in every run

%% Bit Generation & QPSK Mapping
bits_per_sym = log2(params.mod_ord);
total_bits   = params.N_fft * params.M * bits_per_sym;
tx_bits      = randi([0 1], total_bits, 1);

% Map bits to QPSK symbols (0 -> +1, 1 -> -1)
bit_pairs = reshape(tx_bits, 2, []).';
I_syms    = 1 - 2 * bit_pairs(:, 1);
Q_syms    = 1 - 2 * bit_pairs(:, 2);
tx_syms   = (I_syms + 1j * Q_syms) / sqrt(2);

%% Resource Grid & IFFT
X_grid        = reshape(tx_syms, params.N_fft, params.M);          % Reference grid for radar
tx_time_no_cp = ifft(X_grid, params.N_fft, 1);

%% 3. Add Cyclic Prefix (CP)
cp_part    = tx_time_no_cp(end - params.N_cp + 1 : end, :);
tx_time_cp = [cp_part; tx_time_no_cp];
tx_stream  = tx_time_cp(:);

%% Plots
papr_dB = 10 * log10(max(abs(tx_stream).^2) / mean(abs(tx_stream).^2));

figure('Name', 'OFDM Transmitter Signals', 'Position', [100, 100, 1100, 380]);

subplot(1, 3, 1);
plot(real(X_grid(:)), imag(X_grid(:)), 'bo', 'MarkerSize', 8, 'LineWidth', 1.5);
grid on; axis equal; xlim([-1.2 1.2]); ylim([-1.2 1.2]);
xlabel('In-Phase (I)'); ylabel('Quadrature (Q)');
title('QPSK Constellation');

subplot(1, 3, 2);
t_us = (0 : params.N_fft + params.N_cp - 1) / params.fs * 1e6;
plot(t_us, real(tx_time_cp(:, 1)), 'b-', 'LineWidth', 1); hold on;
xline(params.T_cp * 1e6, 'r--', 'LineWidth', 1.5, 'Label', 'CP End');
grid on;
xlabel('Time (\mus)'); ylabel('Amplitude (Real)');
title('Single OFDM Symbol');

subplot(1, 3, 3);
[pxx, f_axis] = pwelch(tx_stream, 512, 256, 512, params.fs, 'centered');
plot(f_axis / 1e6, 10*log10(pxx), 'k-', 'LineWidth', 1.2);
grid on;
xlabel('Frequency (MHz)'); ylabel('PSD (dB/Hz)');
title('Baseband Spectrum');