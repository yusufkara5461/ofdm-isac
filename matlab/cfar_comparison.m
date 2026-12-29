% CA-CFAR vs OS-CFAR: can a weak target be found near a strong one?
% Both targets are at the same range; only their velocity difference changes.
if ~exist('params', 'var')
    parameters;
end
rng(1);

%% Settings
R_both     = 18;                      % Range of both targets (m)
gain_weak  = 0.3;                     % Weak target gain (strong target = 1)
dv_list    = 1 : 0.25 : 4;            % Velocity differences to test (m/s)
num_trials = 100;                     % Noise realizations per point
SNR_cmp    = 15;                      % SNR (dB)
Pfa_design = 4e-5;
methods_   = {'CA', 'OS'};

%% Hann Window and Axes
n_sub = (-params.N_fft/2 : params.N_fft/2 - 1).';     % True subcarrier order
m_sym = 0 : params.M - 1;
wr = 0.5 + 0.5*cos(2*pi*n_sub/params.N_fft);
wd = 0.5 - 0.5*cos(2*pi*m_sym/params.M);
win = (wr / mean(wr)) * (wd / mean(wd));

range_axis = (0 : params.N_fft - 1) * params.dR;
vel_axis   = (-params.M/2 : params.M/2 - 1) * params.dv;

sigma  = 10^(-SNR_cmp/20) / sqrt(2);
target = @(R, v) exp(-1j*2*pi*n_sub*params.df*2*R/params.c) ...
                 * exp(1j*2*pi*(2*v/params.lambda)*m_sym*params.T_rep);
make_RD = @(H) fftshift(fft(ifft(ifftshift(H .* win, 1), params.N_fft, 1), params.M, 2), 2);
noise   = @() sigma * (randn(params.N_fft, params.M) + 1j*randn(params.N_fft, params.M));

%% Probability of Finding the Weak Target
P_found = zeros(2, length(dv_list));
for q = 1:length(dv_list)
    for t = 1:num_trials
        v1 = 2 + params.dv * rand;    % Random position inside a velocity cell
        v2 = v1 + dv_list(q);
        RD = make_RD(target(R_both, v1) + gain_weak * target(R_both, v2) + noise());
        for k = 1:2
            [~, pk] = cfar_detect(RD, Pfa_design, 8, methods_{k});
            [~, d]  = find(pk);
            P_found(k, q) = P_found(k, q) + any(abs(vel_axis(d) - v2) <= params.dv) / num_trials;
        end
    end
end

fprintf('\n=== CA-CFAR vs OS-CFAR (weak target gain %.1f) ===\n', gain_weak);
fprintf('%-22s %-10s %-10s\n', 'Velocity diff. (m/s)', 'CA', 'OS');
for q = 1:length(dv_list)
    fprintf('%-22.2f %-10s %-10s\n', dv_list(q), ...
        sprintf('%.0f%%', 100*P_found(1, q)), sprintf('%.0f%%', 100*P_found(2, q)));
end

%% Plots
figure('Name', 'CFAR Comparison', 'Position', [100, 100, 1100, 420]);

% Plot 1: One example, cut through the range cell of the targets
v1 = 2; v2 = 3.75;
RD = make_RD(target(R_both, v1) + gain_weak * target(R_both, v2) + noise());
[~, ~, th_CA] = cfar_detect(RD, Pfa_design, 8, 'CA');
[~, ~, th_OS] = cfar_detect(RD, Pfa_design, 8, 'OS');
r_cut = round(R_both / params.dR) + 1;

subplot(1, 2, 1);
plot(vel_axis, 20*log10(abs(RD(r_cut, :)) + eps), 'k-', 'LineWidth', 1.5); hold on;
plot(vel_axis, 10*log10(th_CA(r_cut, :)), 'r--', 'LineWidth', 1.5);
plot(vel_axis, 10*log10(th_OS(r_cut, :)), 'b-.', 'LineWidth', 1.5);
grid on; xlim([-3 9]);
xlabel('Radial Velocity (m/s)'); ylabel('Power (dB)');
legend('Signal', 'CA threshold', 'OS threshold', 'Location', 'northeast');
title(sprintf('Targets at %.2f and %.2f m/s', v1, v2));

% Plot 2: Detection probability of the weak target
subplot(1, 2, 2);
plot(dv_list, 100*P_found(1, :), 'ro--', 'LineWidth', 1.5); hold on;
plot(dv_list, 100*P_found(2, :), 'bs-', 'LineWidth', 1.5);
grid on; ylim([-5 105]);
xlabel('Velocity Difference (m/s)'); ylabel('Weak Target Found (%)');
legend('CA-CFAR', 'OS-CFAR', 'Location', 'southeast');
title(sprintf('Weak Target Detection (%d trials per point)', num_trials));
exportgraphics(gcf, fullfile(params.fig_dir, 'cfar_comparison.pdf'), 'ContentType', 'vector');