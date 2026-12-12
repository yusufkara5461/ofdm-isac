function result = check_fft_result(W, minSqnr)
% Compare Vivado integers against FFT of the identical quantized input.
% Default threshold is a provisional engineering target, not Form 3 criteria.
if nargin<1, W=16; end
if nargin<2, minSqnr=40; end
root=fileparts(fileparts(mfilename('fullpath')));
folder=fullfile(root,'vivado','fft_test','vectors');
input=readmatrix(fullfile(folder,sprintf('input_w%d.txt',W)));
output=readmatrix(fullfile(folder,sprintf('output_w%d.txt',W)));
assert(isequal(size(input),[1792 2]),'Expected 7 x 256 input samples');
assert(isequal(size(output),size(input)),'Missing or extra output samples');
x=reshape(complex(input(:,1),input(:,2))/2^(W-1),256,[]);
y=reshape(complex(output(:,1),output(:,2))/2^(W-1),256,[]);
ref=fft(x,256,1); error=y-ref;
sqnr=10*log10(sum(abs(ref).^2,1)./max(sum(abs(error).^2,1),realmin));
maxError=max(abs(error),[],1);
caseName=["impulse";"dc";"tone_plus7";"tone_minus11";"ofdm";"delay2";"doppler1085"];
passed=sqnr>=minSqnr;
result=table(caseName,sqnr.',maxError.',passed.','VariableNames',{'Case','SQNR_dB','MaxAbsError','Pass'});
disp(result);
writetable(result,fullfile(folder,sprintf('metrics_w%d.csv',W)));
assert(all(passed),'Numerical acceptance failed; inspect scaling/order/precision');
end
