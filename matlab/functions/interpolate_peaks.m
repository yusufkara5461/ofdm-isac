function [R_est, v_est] = interpolate_peaks(RD_map, peaks, params)
% Interpolation: estimate where each peak lies BETWEEN two cells.
% Valid for a Hann window: r = (larger neighbour)/(peak), shift = (2r-1)/(r+1)

A = abs(RD_map);
[Nr, Nd] = size(A);
[r_idx, d_idx] = find(peaks);
R_est = zeros(length(r_idx), 1);
v_est = zeros(length(r_idx), 1);

for k = 1:length(r_idx)
    r = r_idx(k);  d = d_idx(k);

    % Neighbours of the peak (map edges wrap around)
    r_prev = A(mod(r - 2, Nr) + 1, d);   r_next = A(mod(r, Nr) + 1, d);
    d_prev = A(r, mod(d - 2, Nd) + 1);   d_next = A(r, mod(d, Nd) + 1);

    r_shift = hann_shift(r_prev, A(r, d), r_next);
    d_shift = hann_shift(d_prev, A(r, d), d_next);

    R_est(k) = (r - 1 + r_shift) * params.dR;
    v_est(k) = (d - 1 - Nd/2 + d_shift) * params.dv;
end
end

function shift = hann_shift(prev, peak, next)
ratio = max(prev, next) / peak;
shift = max((2*ratio - 1) / (ratio + 1), 0);   % 0 ... 0.5 cell
if prev > next
    shift = -shift;                            % The target is on the left side
end
end