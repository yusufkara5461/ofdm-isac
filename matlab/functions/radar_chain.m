function out = radar_chain(x, X, params, fmt)
% Radar processing from the CP-removed samples to the Range-Doppler map.
%   x   : received samples after input scaling (N_fft x M)
%   X   : transmitted QPSK symbols             (N_fft x M)
%   fmt : fixed-point formats; use [] for floating point
%   out : value of every stage, plus integers and overflow counts if fixed

N_store = 16;                          % Range cells kept in memory
N = params.N_fft;  M = params.M;

% Hann windows (range window in FFT order), 16-bit coefficients if fixed
k  = [0 : N/2 - 1, -N/2 : -1].';
wr = 0.5 + 0.5*cos(2*pi*k/N);
wd = 0.5 - 0.5*cos(2*pi*(0 : M - 1)/M);
if ~isempty(fmt)
    wr = round(wr * 2^15) / 2^15;
    wd = round(wd * 2^15) / 2^15;
end
out.overflow = struct();
out.int      = struct();

% 1) Input
out = store(out, 'x', x, fmt);

% 2) FFT demodulation
out = store(out, 'Y', fft(out.x, N, 1), fmt);

% 3) Y / X without a divider. QPSK needs only additions and subtractions:
%    result = Y * conj(X) / sqrt(2), a constant scale that does not affect detection
sI = sign(real(X));  sQ = sign(imag(X));
a  = real(out.Y);    b  = imag(out.Y);
out = store(out, 'H', ((a.*sI + b.*sQ) + 1j*(b.*sI - a.*sQ)) / 2, fmt);

% 4) Range window
out = store(out, 'Hw', out.H .* wr, fmt);

% 5) Range IFFT, only the first cells are stored
r   = ifft(out.Hw, N, 1);
out = store(out, 'range', r(1:N_store, :), fmt);

% 6) Velocity window and Doppler FFT
out = store(out, 'rangew', out.range .* wd, fmt);
out = store(out, 'RD', fft(out.rangew, M, 2) / M, fmt);

out.RD_map = fftshift(out.RD, 2);      % Zero velocity in the centre
end

function out = store(out, name, value, fmt)
% Keep the value as it is (floating point) or quantize it (fixed point)
if isempty(fmt)
    out.(name) = value;
    return;
end
bits    = fmt.(name)(1);               % Word length
limit   = fmt.(name)(2);               % Ruler: -limit ... +limit
scale   = 2^(bits - 1) / limit;
max_int = 2^(bits - 1) - 1;
re = round(real(value) * scale);
im = round(imag(value) * scale);
out.overflow.(name) = sum(re(:) > max_int | re(:) < -max_int - 1) + ...
                      sum(im(:) > max_int | im(:) < -max_int - 1);
re = min(max(re, -max_int - 1), max_int);
im = min(max(im, -max_int - 1), max_int);
out.int.(name) = re + 1j*im;
out.(name)     = (re + 1j*im) / scale;
end