function [detections, peaks, threshold] = cfar_detect(RD_map, Pfa, max_range_bin, method)
% 2D CFAR detection followed by local-peak selection.
%   method     : 'CA' = average of the training cells (default)
%                'OS' = one value picked from the sorted training cells
%   detections : every cell above the threshold       (logical map)
%   peaks      : only the strongest cell of each group (logical map)
%   threshold  : threshold of every searched cell

if nargin < 4
    method = 'CA';
end

guard_r = 2;  guard_d = 3;     % Guard cells: skip the target's own energy
train_r = 3;  train_d = 4;     % Training cells: measure the surrounding noise

[Nr, Nd] = size(RD_map);
P    = abs(RD_map).^2;
hr   = guard_r + train_r;      % Half window size (range)
hd   = guard_d + train_d;      % Half window size (velocity)
rows = 1 : max_range_bin;      % Search only the range cells of interest

% Collect the training cells of every tested cell (edges wrap around)
N_train = (2*hr + 1)*(2*hd + 1) - (2*guard_r + 1)*(2*guard_d + 1);
train   = zeros(max_range_bin, Nd, N_train);
n = 0;
for dr = -hr:hr
    for dd = -hd:hd
        if abs(dr) <= guard_r && abs(dd) <= guard_d
            continue;          % Guard cell or the tested cell itself
        end
        n = n + 1;
        train(:, :, n) = P(mod(rows + dr - 1, Nr) + 1, mod((1:Nd) + dd - 1, Nd) + 1);
    end
end

% Noise level and threshold multiplier
switch method
    case 'CA'
        noise = mean(train, 3);
        alpha = N_train * (Pfa^(-1 / N_train) - 1);
    case 'OS'
        k      = round(0.75 * N_train);          % 75th percentile of the sorted cells
        sorted = sort(train, 3);
        noise  = sorted(:, :, k);
        i      = 0 : k - 1;                      % Pfa = prod((N-i)/(N-i+alpha))
        alpha  = fzero(@(a) sum(log((N_train - i) ./ (N_train - i + a))) - log(Pfa), [0, 1000]);
    otherwise
        error('Unknown CFAR method: %s', method);
end

threshold  = alpha * noise;
detections = false(Nr, Nd);
detections(rows, :) = P(rows, :) > threshold;

% Local-peak selection: keep a cell only if it is the largest of its 3x3 group
is_peak = true(Nr, Nd);
for dr = -1:1
    for dd = -1:1
        if dr ~= 0 || dd ~= 0
            is_peak = is_peak & (P > circshift(P, [dr, dd]));
        end
    end
end
peaks = detections & is_peak;
end