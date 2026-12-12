function prepare_fft_test(W)
% Reproducible, toolbox-free FFT input and floating-point reference.
% W is the width of EACH I/Q component. Run once per candidate.
if nargin == 0, W = 16; end
assert(ismember(W,[8 10 12 14 16]));
root = fileparts(fileparts(mfilename('fullpath')));
folder = fullfile(root,'vivado','fft_test','vectors');
if ~exist(folder,'dir'), mkdir(folder); end
N = 256; n = (0:N-1).';
X = ((1-2*(sin((n+1)*12.9898)>0)) + ...
    1j*(1-2*(sin((n+1)*78.233)>0)))/sqrt(2);
x = ifft(X);
% Each column is one already aligned, CP-removed symbol.
% Circular delay represents a delay contained within the CP.
samples = [0.5*(n==0), 0.25*ones(N,1), ...
    0.25*exp(1j*2*pi*7*n/N), 0.25*exp(-1j*2*pi*11*n/N), ...
    x, circshift(x,2), circshift(x,3).*exp(1j*2*pi*1085*n/20e6)];
scale = 2^(W-1);
rawI = round(real(samples)*scale); rawQ = round(imag(samples)*scale);
clipped = nnz(rawI < -scale | rawI > scale-1) + nnz(rawQ < -scale | rawQ > scale-1);
qi = min(max(rawI,-scale),scale-1); qq = min(max(rawQ,-scale),scale-1);
quantized = (qi+1j*qq)/scale;
gold = fft(quantized,N,1); original = fft(samples,N,1);
sqnr = 10*log10(sum(abs(original(:)).^2)/sum(abs(original(:)-gold(:)).^2));
fid = fopen(fullfile(folder,sprintf('input_w%d.txt',W)),'w');
assert(fid>=0); fprintf(fid,'%d %d\n',[qi(:) qq(:)].'); fclose(fid);
writematrix([real(gold(:)) imag(gold(:))],fullfile(folder,sprintf('gold_w%d.txt',W)),'Delimiter',' ');
save(fullfile(folder,sprintf('reference_w%d.mat',W)),'samples','quantized','gold','W','clipped','sqnr');
fprintf('W=%d F=%d frames=7 clipping=%d input SQNR=%.2f dB\n',W,W-1,clipped,sqnr);
assert(clipped==0,'Input saturation occurred');
end
