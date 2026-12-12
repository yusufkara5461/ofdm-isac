if ~exist('params', 'var')
    parameters;
end
if ~exist('RD_map', 'var')
    receiver;
end

%% 1. Communication Performance: Multi-Frame BER vs. SNR Sweep
SNR_list   = [0:2:14, 15, 16:2:20]; % Include 15 dB target point explicitly
num_frames = 15;                    % ~1 million bits per SNR point
ber_sim    = zeros(size(SNR_list));
pilot_idx  = 1 : 8 : params.N_fft;

bits_per_sym = log2(params.mod_ord);
total_bits   = params.N_fft * params.M * bits_per_sym;

% Two-path communication channel parameters
comm_delay = 3;
comm_gain2 = 0.25;

for idx = 1:length(SNR_list)
    total_errors = 0;

    for frame = 1:num_frames
        % Generate random bits and QPSK symbols for each frame
        frame_bits = randi([0 1], total_bits, 1);
        bit_pairs  = reshape(frame_bits, 2, []).';
        I_syms     = 1 - 2 * bit_pairs(:, 1);
        Q_syms     = 1 - 2 * bit_pairs(:, 2);
        frame_syms = (I_syms + 1j * Q_syms) / sqrt(2);

        % OFDM modulation (IFFT + Add CP)
        frame_X    = reshape(frame_syms, params.N_fft, params.M);
        time_no_cp = ifft(frame_X, params.N_fft, 1);
        cp_part    = time_no_cp(end - params.N_cp + 1 : end, :);
        time_cp    = [cp_part; time_no_cp];
        frame_tx   = time_cp(:);

        % Pass through two-path channel and add AWGN
        rx_clean = frame_tx + comm_gain2 * [zeros(comm_delay, 1); frame_tx(1 : end - comm_delay)];
        rx_noisy = awgn(rx_clean, SNR_list(idx), 'measured');

        % Remove CP and apply FFT
        rx_mat   = reshape(rx_noisy, params.N_fft + params.N_cp, params.M);
        rx_no_cp = rx_mat(params.N_cp + 1 : end, :);
        Y_grid   = fft(rx_no_cp, params.N_fft, 1);

        % Pilot-aided channel estimation and equalization
        H_grid = Y_grid ./ frame_X;
        H_est  = zeros(params.N_fft, params.M);
        for m = 1:params.M
            H_est(:, m) = interp1(pilot_idx, H_grid(pilot_idx, m), 1:params.N_fft, 'linear', 'extrap');
        end

        Y_eq        = Y_grid ./ H_est;
        rx_vec      = Y_eq(:);
        rx_bits_mat = [real(rx_vec) < 0, imag(rx_vec) < 0].';
        rx_bits_tmp = rx_bits_mat(:);

        % Accumulate bit errors across frames
        total_errors = total_errors + sum(frame_bits ~= rx_bits_tmp);
    end

    ber_sim(idx) = total_errors / (total_bits * num_frames);
end

% Theoretical QPSK BER curve (Eb/N0 = SNR - 3.01 dB for QPSK)
EbNo_list  = SNR_list - 10 * log10(bits_per_sym);
ber_theory = berawgn(EbNo_list, 'psk', params.mod_ord, 'nondiff');

%% 2. Radar Sensing Performance: 2D CA-CFAR Target Detection
RD_power   = abs(RD_map).^2;
Pfa_target = 1e-4;

% Guard and training window sizes around the cell under test
guard_r = 1;  guard_d = 2;
train_r = 3;  train_d = 4;

total_cells = (2*(train_r + guard_r) + 1) * (2*(train_d + guard_d) + 1);
guard_cells = (2*guard_r + 1) * (2*guard_d + 1);
N_train     = total_cells - guard_cells;
alpha_cfar  = N_train * (Pfa_target^(-1 / N_train) - 1);

max_range_bin = 8; % Covers 0 m to 52.5 m (checks 30 m detection zone)
detections    = zeros(max_range_bin, params.M);

for r = 1:max_range_bin
    for d = 1:params.M
        noise_sum = 0;
        for dr = -(train_r + guard_r) : (train_r + guard_r)
            for dd = -(train_d + guard_d) : (train_d + guard_d)
                % Skip cell under test and guard cells
                if abs(dr) <= guard_r && abs(dd) <= guard_d
                    continue;
                end
                rr = mod(r + dr - 1, params.N_fft) + 1;
                cc = mod(d + dd - 1, params.M) + 1;
                noise_sum = noise_sum + RD_power(rr, cc);
            end
        end

        threshold = alpha_cfar * (noise_sum / N_train);
        if RD_power(r, d) > threshold
            detections(r, d) = 1;
        end
    end
end

[det_r_idx, det_d_idx] = find(detections == 1);
est_R = range_axis(det_r_idx);
est_v = vel_axis(det_d_idx);

%% 3. Print Quantitative Evaluation Summary
idx_15dB = find(SNR_list == 15);
fprintf('\n=== QUANTITATIVE PERFORMANCE SUMMARY ===\n');
fprintf('Simulated Bits/SNR  : %d bits (%d frames)\n', total_bits * num_frames, num_frames);
fprintf('BER at 15 dB SNR    : %.6f (Requirement: < 0.001)\n', ber_sim(idx_15dB));
fprintf('Detected Targets    : %d (True Targets: %d)\n', length(est_R), length(target_R));
for k = 1:length(est_R)
    fprintf('  -> Detection %d    : Range = %.1f m, Velocity = %.1f m/s\n', k, est_R(k), est_v(k));
end

%% 4. Plots
figure('Name', 'System Performance Metrics', 'Position', [100, 100, 1050, 420]);

% Plot 1: BER vs. SNR Curve
subplot(1, 2, 1);
semilogy(SNR_list, ber_theory, 'k--', 'LineWidth', 1.5); hold on;
semilogy(SNR_list, ber_sim, 'bo-', 'LineWidth', 1.5, 'MarkerFaceColor', 'b');
yline(1e-3, 'r--', 'BER = 10^{-3} Limit');
xline(15, 'g--', '15 dB SNR');
grid on; ylim([1e-6 1]);
xlabel('SNR (dB)'); ylabel('Bit Error Rate (BER)');
legend('Theoretical AWGN', 'Simulated Channel', 'Location', 'southwest');
title('QPSK BER Performance');

% Plot 2: 2D CA-CFAR Binary Detection Map
subplot(1, 2, 2);
imagesc(vel_axis, range_axis(1:max_range_bin), detections);
set(gca, 'YDir', 'normal');
colormap(gca, 'gray');
xlim([-150 150]);
xlabel('Radial Velocity (m/s)'); ylabel('Range (m)');
title('2D CA-CFAR Target Detections (P_{fa} = 10^{-4})');