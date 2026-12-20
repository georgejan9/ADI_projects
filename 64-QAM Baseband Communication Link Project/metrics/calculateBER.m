function ber = calculateBER(txBits, rxBits)
% calculateBER - Calculate Bit Error Rate
%
% INPUTS:
%   txBits - Transmitted bits (row or column vector)
%   rxBits - Received bits (same length as txBits)
%
% OUTPUT:
%   ber    - Bit error rate (scalar, range [0, 1])

assert(~isempty(txBits), 'calculateBER: txBits is empty');
assert(length(txBits) == length(rxBits), ...
    'calculateBER: length mismatch: txBits=%d, rxBits=%d', ...
    length(txBits), length(rxBits));

numErrors = sum(txBits(:) ~= rxBits(:));
ber = numErrors / length(txBits(:));

end
