
transmitter;

%% Target Parameters
% Target 1: Stationary at 15 m          Target 2: Moving at 22.5 m
target_R     = [15.0, 22.5];          % Target distances (m)
target_v     = [0.0,  46.5];          % Radial velocities (m/s)
target_alpha = [1.0,  0.7];           % Reflection gains s
SNR_dB       = 15;            

%% Add Target Echoes (Delay + Doppler Shift)
N_total = length(tx_stream);
t       = (0 : N_total - 1).' / params.fs;  % Time vector (seconds)
rx_echo = zeros(N_total, 1);                % Empty vector to sum echoes

for i = 1:length(target_R)

    tau = (2 * target_R(i)) / params.c;
    fd  = (2 * target_v(i) * params.fc) / params.c;

    % Shift signal in time by adding zeros to the front
    delay_samples = round(tau * params.fs);
    delayed_sig   = [zeros(delay_samples, 1); tx_stream(1 : end - delay_samples)];      %sinyalin gecikme durumu 2 örnek kaymasına neden oluyor
                                                                                        %Bunu telafi etmek için 2 örnek kaydırılır
    % Apply Doppler frequency shift and reflection amplitude
    doppler_shift = exp(1j * 2 * pi * fd * t);
    echo_i        = target_alpha(i) * delayed_sig .* doppler_shift;

    % Sum all target echoes
    rx_echo = rx_echo + echo_i;
end

%% Add White Gaussian Noise 
rx_stream = awgn(rx_echo, SNR_dB, 'measured');

%% Summary
fprintf('\n=== CHANNEL SUMMARY ===\n');
fprintf('Target 1    : R = %.1f m, v = %.1f m/s (Delay: %d samples)\n', ...
        target_R(1), target_v(1), round((2*target_R(1)/params.c)*params.fs));
fprintf('Target 2    : R = %.1f m, v = %.1f m/s (Delay: %d samples)\n', ...
        target_R(2), target_v(2), round((2*target_R(2)/params.c)*params.fs));
fprintf('Channel SNR : %d dB\n', SNR_dB);
