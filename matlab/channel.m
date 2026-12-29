transmitter;

%% Target Parameters
% Values are intentionally NOT multiples of dR / dv
target_R     = [18.0, 26.0];          % Target distances (m)
target_v     = [0.0,  4.8];           % Radial velocities (m/s), positive = approaching
target_alpha = [1.0,  0.7];           % Reflection gains
SNR_dB       = 15;

%% Subcarrier and Time Axes
% Subcarriers in FFT order: 0 ... N/2-1, -N/2 ... -1
k_sub = [0 : params.N_fft/2 - 1, -params.N_fft/2 : -1].';
f_sub = k_sub * params.df;                          % Subcarrier frequencies (Hz)

n_fast = (0 : params.N_fft - 1).' / params.fs;      % Time inside a symbol (s)
t_slow = (0 : params.M - 1) * params.T_rep;         % Sensing symbol start times (s)
t_grid = n_fast + t_slow;                           % N_fft x M time matrix (s)

%% Add Target Echoes (Delay + Doppler Shift)
echo_no_cp = zeros(params.N_fft, params.M);         % Sum of echoes

for i = 1:length(target_R)

    tau = (2 * target_R(i)) / params.c;             % Round-trip delay (s)
    fd  = (2 * target_v(i) * params.fc) / params.c; % Doppler frequency (Hz)
    assert(tau <= params.T_cp, 'Target delay exceeds the cyclic prefix');
    assert(abs(target_v(i)) < params.v_max, 'Target velocity exceeds v_max');

    % A delay in time is a linear phase in frequency: X(f) * exp(-j*2*pi*f*tau).
    % This also allows delays that are not a whole number of samples.
    delayed_sig = ifft(X_grid .* exp(-1j * 2 * pi * f_sub * tau), params.N_fft, 1);

    % Apply Doppler frequency shift and reflection gain
    doppler_shift = exp(1j * 2 * pi * fd * t_grid);
    echo_no_cp    = echo_no_cp + target_alpha(i) * delayed_sig .* doppler_shift;
end

% The CP part is a placeholder; the receiver discards it.
rx_echo = [echo_no_cp(end - params.N_cp + 1 : end, :); echo_no_cp];
rx_echo = rx_echo(:);

%% Add White Gaussian Noise to the Radar Echo
rx_stream = awgn(rx_echo, SNR_dB, 'measured');

%% Communication Channel (Transmitter -> User)
% The user receives the SAME transmitted signal through a different channel:
% a direct path plus one weaker delayed path.
comm_delay = 3;                       % Second path delay (samples)
comm_gain2 = 0.25;                    % Second path gain
rx_comm_clean  = tx_stream + comm_gain2 * [zeros(comm_delay, 1); tx_stream(1 : end - comm_delay)];
rx_comm_stream = awgn(rx_comm_clean, SNR_dB, 'measured');

%% Summary
fprintf('\n=== CHANNEL SUMMARY ===\n');
for i = 1:length(target_R)
    fprintf('Target %d    : R = %.1f m (%.2f range cells), v = %.1f m/s (%.2f velocity cells)\n', ...
            i, target_R(i), target_R(i)/params.dR, target_v(i), target_v(i)/params.dv);
end
fprintf('Channel SNR : %d dB\n', SNR_dB);