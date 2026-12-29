function [R_est, v_est, steps] = interpolate_fixed(RD_int, peaks, params, frac_bits, method)
% Interpolation with integers only, as it will run on the FPGA.
%   RD_int    : Range-Doppler map as integers, zero velocity in the centre
%   peaks     : logical map of the selected peaks
%   frac_bits : number of fractional bits of the shift (1 cell = 2^frac_bits)
%   method    : 'sqrt'   = magnitude with an integer square root
%               'approx' = magnitude with shifts and additions only
%   steps     : intermediate integers of the last peak

I = abs(real(RD_int));
Q = abs(imag(RD_int));
switch method
    case 'sqrt'
        A = floor(sqrt(I.^2 + Q.^2));
    case 'approx'
        big   = max(I, Q);
        small = min(I, Q);
        A     = max(big, big - floor(big/8) + floor(small/2));
    otherwise
        error('Unknown magnitude method: %s', method);
end

[Nr, Nd]       = size(A);
[r_idx, d_idx] = find(peaks);
R_est = zeros(length(r_idx), 1);
v_est = zeros(length(r_idx), 1);
steps = struct();
one   = 2^frac_bits;                   % Integer value of one cell

for k = 1:length(r_idx)
    r = r_idx(k);  d = d_idx(k);
    range_abc = [A(mod(r - 2, Nr) + 1, d), A(r, d), A(mod(r, Nr) + 1, d)];
    vel_abc   = [A(r, mod(d - 2, Nd) + 1), A(r, d), A(r, mod(d, Nd) + 1)];
    sr = hann_shift_int(range_abc, one);
    sv = hann_shift_int(vel_abc, one);

    % Integer positions; the multiplication by the cell size is done on the PC
    pos_r = (r - 1) * one + sr;
    pos_v = (d - 1 - Nd/2) * one + sv;
    R_est(k) = pos_r / one * params.dR;
    v_est(k) = pos_v / one * params.dv;
    steps = struct('range_abc', range_abc, 'vel_abc', vel_abc, 'shift_r', sr, ...
                   'shift_v', sv, 'pos_r', pos_r, 'pos_v', pos_v);
end
end

function shift = hann_shift_int(abc, one)
% abc = [previous cell, peak, next cell]
% (2n/p - 1)/(n/p + 1) is written as (2n - p)/(n + p): one division instead of two
n     = max(abc(1), abc(3));
p     = abc(2);
num   = max(2*n - p, 0);
shift = floor(num * one / (n + p));
if abc(1) > abc(3)
    shift = -shift;                    % The target is on the left side
end
end
