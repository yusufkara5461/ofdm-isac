% 20 MHz vs 40 MHz: what does bandwidth improve, and what can interpolation do?
% The main system stays at 20 MHz; 40 MHz is used only in this comparison.
if ~exist('params', 'var')
    parameters;
end
rng(1);

%% Settings
B_list     = [20e6, 40e6];            % Bandwidths to compare (Hz)
SNR_b      = 15;                      % Same SNR for both (dB)
v_b        = 4.8;                     % All targets have the same velocity (m/s)
R_single   = 18;                      % Test A: one target (m)
R_pair     = [14, 26];                % Test B: two targets (m)
sep_list   = 4 : 1 : 26;              % Target separations to test (m)
num_trials_b = 100;                   % Trials per separation
tol        = 3;                       % Allowed position error for "separated" (m)

%% Parameters and Hann Window of Each Bandwidth
p_b = repmat(params, 1, 2);           % One parameter set per bandwidth
for b = 1:2
    q         = params;
    q.B       = B_list(b);
    q.fs      = q.B;
    q.df      = q.fs / q.N_fft;
    q.T_ofdm  = (q.N_fft + q.N_cp) / q.fs;
    q.K_sense = round(params.T_rep / q.T_ofdm);     % Keep the same velocity settings
    q.T_rep   = q.K_sense * q.T_ofdm;
    q.dR      = q.c / (2 * q.B);
    q.dv      = q.lambda / (2 * q.M * q.T_rep);
    p_b(b)    = q;
end
k_b   = [0 : params.N_fft/2 - 1, -params.N_fft/2 : -1].';      % Subcarriers, FFT order
m_b   = 0 : params.M - 1;
win_r = 0.5 + 0.5*cos(2*pi*k_b/params.N_fft);
win_d = 0.5 - 0.5*cos(2*pi*m_b/params.M);
W_b   = (win_r / mean(win_r)) * (win_d / mean(win_d));

% Channel after Y / X for one target, noise, and the Range-Doppler map
sig_b  = 10^(-SNR_b/20) / sqrt(2);
target = @(q, R, v) exp(-1j*2*pi*k_b*q.df*2*R/q.c) * exp(1j*2*pi*(2*v/q.lambda)*m_b*q.T_rep);
noise  = @() sig_b * (randn(params.N_fft, params.M) + 1j*randn(params.N_fft, params.M));
make_RD = @(H) fftshift(fft(ifft(H .* W_b, params.N_fft, 1), params.M, 2), 2);

%% Test A: One Target
fprintf('\n=== TEST A: ONE TARGET AT %.1f m ===\n', R_single);
fprintf('%-12s %-16s %-16s %-20s\n', 'Bandwidth', 'Cell size (m)', 'Cell centre (m)', 'Interpolated (m)');
for b = 1:2
    q  = p_b(b);
    RD = make_RD(target(q, R_single, v_b) + noise());
    A  = abs(RD);
    [~, i_max] = max(A(:));
    pk = false(size(A));  pk(i_max) = true;
    [r_max, ~] = ind2sub(size(A), i_max);
    R_int = interpolate_peaks(RD, pk, q);
    fprintf('%-12s %-16.2f %-16.2f %-20.2f\n', sprintf('%d MHz', q.B/1e6), q.dR, (r_max - 1)*q.dR, R_int);
end

%% Test B: Two Targets, Increasing Separation
P_sep = zeros(2, length(sep_list));
for b = 1:2
    q     = p_b(b);
    r_max = ceil(52.5 / q.dR) + 1;                   % Search 0 ... 52.5 m
    for s = 1:length(sep_list)
        for t = 1:num_trials_b
            R1 = 10 + 7.5*rand;                      % Random position and phase
            R2 = R1 + sep_list(s);
            H  = target(q, R1, v_b) + exp(1j*2*pi*rand) * target(q, R2, v_b) + noise();
            RD = make_RD(H);
            [~, pk] = cfar_detect(RD, 4e-5, r_max, 'OS');
            [R_hat, v_hat] = interpolate_peaks(RD, pk, q);
            i1 = find(abs(R_hat - R1) <= tol & abs(v_hat - v_b) <= 2*q.dv);
            i2 = find(abs(R_hat - R2) <= tol & abs(v_hat - v_b) <= 2*q.dv);
            both = ~isempty(i1) && ~isempty(i2) && length(union(i1, i2)) >= 2;
            P_sep(b, s) = P_sep(b, s) + both / num_trials_b;
        end
    end
end

fprintf('\n=== TEST B: TWO TARGETS SEPARATED (%d trials per point) ===\n', num_trials_b);
fprintf('%-18s %-10s %-10s\n', 'Separation (m)', '20 MHz', '40 MHz');
for s = 1:length(sep_list)
    fprintf('%-18d %-10s %-10s\n', sep_list(s), ...
        sprintf('%.0f%%', 100*P_sep(1, s)), sprintf('%.0f%%', 100*P_sep(2, s)));
end

%% Plots
figure('Name', 'Bandwidth Comparison', 'Position', [100, 100, 1100, 420]);
styles = {'ro--', 'bs-'};

% Plot 1: Range cut of one example with two targets
subplot(1, 2, 1); hold on;
for b = 1:2
    q   = p_b(b);
    H   = target(q, R_pair(1), v_b) + 1j * target(q, R_pair(2), v_b) + noise();
    A   = abs(make_RD(H));
    [~, d_cut] = max(max(A(1:20, :), [], 1));
    cut = A(:, d_cut) / max(A(:, d_cut));
    n_c = 1 : ceil(45 / q.dR) + 1;
    plot((n_c - 1)*q.dR, cut(n_c), styles{b}, 'LineWidth', 1.5);
end
plot(R_pair(1)*[1 1], [0 1.1], 'k:', 'LineWidth', 1.5);
plot(R_pair(2)*[1 1], [0 1.1], 'k:', 'LineWidth', 1.5);
grid on; xlim([0 45]); ylim([0 1.1]);
xlabel('Range (m)'); ylabel('Normalized Magnitude');
legend('20 MHz', '40 MHz', 'True positions', 'Location', 'northeast');
title(sprintf('Two Targets at %d m and %d m', R_pair(1), R_pair(2)));

% Plot 2: How far apart must two targets be?
subplot(1, 2, 2); hold on;
for b = 1:2
    plot(sep_list, 100*P_sep(b, :), styles{b}, 'LineWidth', 1.5);
end
grid on; xlim([sep_list(1) sep_list(end)]); ylim([0 105]);
xlabel('Target Separation (m)'); ylabel('Both Targets Separated (%)');
legend('20 MHz', '40 MHz', 'Location', 'southeast');
title('Separation of Two Targets');
exportgraphics(gcf, fullfile(params.fig_dir, 'bandwidth_comparison.pdf'), 'ContentType', 'vector');