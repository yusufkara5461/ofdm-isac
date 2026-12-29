% Make the helper functions visible to all scripts
addpath(fullfile(fileparts(mfilename('fullpath')), 'functions'));

% Folder where every script saves its figures
params.fig_dir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~exist(params.fig_dir, 'dir'), mkdir(params.fig_dir); end

% Fundamental Parameters
params.c       = 3e8;                  % Speed of light (m/s)
params.fc      = 3.5e9;                % Carrier frequency: 3.5 GHz
params.lambda  = params.c / params.fc; % Wavelength (m)
params.B       = 20e6;                 % Bandwidth: 20 MHz
params.fs      = params.B;             % Sampling frequency (Hz)

% OFDM Parameters
params.N_fft   = 256;
params.N_cp    = 32;
params.M       = 128;                  % Number of SENSING symbols per radar frame
params.mod_ord = 4;                    % QPSK (4-QAM)

% Time / Frequency Parameters
params.df      = params.fs / params.N_fft;              % Subcarrier spacing (Hz)
params.T_sym   = 1 / params.df;                         % Useful symbol period (s)
params.T_cp    = params.N_cp / params.fs;               % CP duration (s)
params.T_ofdm  = params.T_sym + params.T_cp;            % Total symbol period (s)

% Sensing symbol spacing
% Radar uses one of every K_sense OFDM symbols. The others carry data only.
params.K_sense = 70;
params.T_rep   = params.K_sense * params.T_ofdm;        % Time between sensing symbols (s)
params.T_frame = params.M * params.T_rep;               % Radar observation time (s)

% Radar Sensing Parameters
params.dR      = params.c / (2 * params.B);             % Range resolution (m)
params.R_max   = params.c / (2 * params.df);            % Unambiguous range (m)
params.R_cp    = (params.c * params.T_cp) / 2;          % Range protected by CP (m)
params.dv      = params.lambda / (2 * params.T_frame);  % Velocity resolution (m/s)
params.v_max   = params.lambda / (4 * params.T_rep);    % Unambiguous velocity (m/s)

% Results
fprintf('=== OFDM-ISAC SYSTEM REVIEW ===\n');
fprintf('Subcarrier Spacing (df)   : %.2f kHz\n', params.df / 1e3);
fprintf('Symbol Period             : %.2f us (useful %.2f + CP %.2f)\n', ...
        params.T_ofdm*1e6, params.T_sym*1e6, params.T_cp*1e6);
fprintf('Sensing Spacing (T_rep)   : %.3f ms (1 of every %d symbols)\n', ...
        params.T_rep*1e3, params.K_sense);
fprintf('Observation Time (T_frame): %.1f ms\n', params.T_frame * 1e3);
fprintf('------------------------------------------\n');
fprintf('Range Resolution (dR)     : %.2f m\n', params.dR);
fprintf('Max Range (R_max)         : %.1f m (CP protection: %.1f m)\n', params.R_max, params.R_cp);
fprintf('Velocity Resolution (dv)  : %.2f m/s (%.1f km/h)\n', params.dv, params.dv*3.6);
fprintf('Max Velocity (v_max)      : +/- %.1f m/s\n', params.v_max);