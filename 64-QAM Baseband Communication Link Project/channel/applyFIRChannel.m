function rxSignal = applyFIRChannel(txSignal, h)
% applyFIRChannel - Apply FIR multipath channel via linear convolution
%
% INPUTS:
%   txSignal - Complex transmitted signal vector (column or row)
%   h        - Channel impulse response (normalized, row or column vector)
%
% OUTPUT:
%   rxSignal - Channel output (same orientation as txSignal)
%             Length = length(txSignal) + length(h) - 1  (full linear convolution)
%             The caller must handle transient trimming.
%
% Note: We keep the FULL convolution output here. The extra (L-1) samples
%       at the end are filter transients caused by the channel. The alignment
%       function handles trimming before BER/EVM calculation.

assert(~isempty(txSignal), 'applyFIRChannel: txSignal is empty');
assert(~isempty(h), 'applyFIRChannel: channel h is empty');

isRow = isrow(txSignal);
txSignal = txSignal(:);  % Force column
h = h(:);                % Force column

% Linear convolution — channel introduces ISI
rxSignal = conv(txSignal, h);

if isRow
    rxSignal = rxSignal.';
end

end
