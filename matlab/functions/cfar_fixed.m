function [detections, peaks, info] = cfar_fixed(RD_int, Pfa, max_range_bin, beta_bits)
% OS-CFAR with integers only, as it will run on the FPGA. No sorting is needed.
%   cfar_detect : sort the training cells, take number K, test P > alpha * P(K)
%   this file   : count the training cells below P/alpha, test count >= K
% Both tests give the same decision.
%   RD_int    : Range-Doppler map as integers, zero velocity in the centre
%   beta_bits : fractional bits of the constant 1/alpha
%   info      : constants and the count of every searched cell

guard_r = 2;  guard_d = 3;             % Same window as cfar_detect
train_r = 3;  train_d = 4;
[Nr, Nd] = size(RD_int);
hr   = guard_r + train_r;
hd   = guard_d + train_d;
rows = 1 : max_range_bin;

% Constants, calculated once on the PC
N_train = (2*hr + 1)*(2*hd + 1) - (2*guard_r + 1)*(2*guard_d + 1);
K       = round(0.75 * N_train);
i       = 0 : K - 1;
alpha   = fzero(@(a) sum(log((N_train - i) ./ (N_train - i + a))) - log(Pfa), [0, 1000]);
beta    = round(2^beta_bits / alpha);  % Integer value of 1/alpha

% Power of every cell and one multiplication per tested cell
P     = real(RD_int).^2 + imag(RD_int).^2;
limit = floor(P(rows, :) * beta / 2^beta_bits);

% Count the training cells below the limit
count = zeros(max_range_bin, Nd);
for dr = -hr:hr
    for dd = -hd:hd
        if abs(dr) <= guard_r && abs(dd) <= guard_d
            continue;                  % Guard cell or the tested cell itself
        end
        cell_p = P(mod(rows + dr - 1, Nr) + 1, mod((1:Nd) + dd - 1, Nd) + 1);
        count  = count + (cell_p < limit);
    end
end
detections = false(Nr, Nd);
detections(rows, :) = count >= K;

% Local-peak selection. Integers can be equal, so ">=" is used on one side:
% exactly one of two equal neighbours is kept.
is_peak = true(Nr, Nd);
for dr = -1:1
    for dd = -1:1
        neighbour = circshift(P, [dr, dd]);
        if dr < 0 || (dr == 0 && dd < 0)
            is_peak = is_peak & (P >= neighbour);
        elseif dr > 0 || dd > 0
            is_peak = is_peak & (P > neighbour);
        end
    end
end
peaks = detections & is_peak;
info  = struct('alpha', alpha, 'beta', beta, 'K', K, 'N_train', N_train, ...
               'P', P, 'limit', limit, 'count', count);
end