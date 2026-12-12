
% Fundamental Parameters
params.c       = 3e8;                  % Speed of Light 
params.fc      = 3.5e9;                % Carrier Frequency 3.5 GHz
params.lambda  = params.c / params.fc; % Wavelenght 
params.B       = 20e6;                 % Bantwidth: 20 MHz
params.fs      = params.B;             % Sample Frequency 

% OFDM Parameters
params.N_fft   = 256;           
params.N_cp    = 32;          
params.M       = 128;          
params.mod_ord = 4;                    % QPSK (4-QAM)

% Frequency Parameters
params.df      = params.fs / params.N_fft;              % Sub Carrier Interval (Hz)
params.T_sym   = 1 / params.df;                         % Valueable Symbol Period (s)
params.T_cp    = params.N_cp / params.fs;               
params.T_ofdm  = params.T_sym + params.T_cp;            % Total Symbol Period (s)
params.T_frame = params.M * params.T_ofdm;              % Total Frame Period (s)

% Radar Sensing Parameters
params.dR      = params.c / (2 * params.B);             % Range Resolution (m)
params.R_max   = params.c / (2 * params.df);            
params.R_cp    = (params.c * params.T_cp) / 2;          
params.dv      = params.lambda / (2 * params.T_frame);  
params.v_max   = params.lambda / (4 * params.T_ofdm);   

% Results 
fprintf('=== OFDM-ISAC SYSTEM REVİEW ===\n');
fprintf('Sub Carrier Interval (df)   : %.2f kHz\n', params.df / 1e3);
fprintf('Symbol Period : %.2f us ', params.T_ofdm*1e6, params.T_sym*1e6, params.T_cp*1e6);
fprintf('Frame Period (T_frame)    : %.2f ms\n', params.T_frame * 1e3);
fprintf('------------------------------------------\n');
fprintf('Range Resolution (dR)     : %.2f m (Hedef: 7.5 m)\n', params.dR);
fprintf('Max Range (R_max)     : %.1f m (CP Korumasi: %.1f m)\n', params.R_max, params.R_cp);
fprintf('Hiz Resolution (dv)        : %.2f m/s (%.1f km/sa)\n', params.dv, params.dv*3.6);
fprintf('Max Velocity (v_max)    : +/- %.1f m/s\n', params.v_max);