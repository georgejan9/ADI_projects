function ser = calculateSER(txSymIndices, rxSymIndices)
% calculateSER - Calculate Symbol Error Rate
%
% INPUTS:
%   txSymIndices - Transmitted symbol indices (integer values, 0 to M-1)
%   rxSymIndices - Received symbol indices (same length as txSymIndices)
%
% OUTPUT:
%   ser          - Symbol error rate (scalar, range [0, 1])

assert(~isempty(txSymIndices), 'calculateSER: txSymIndices is empty');
assert(length(txSymIndices) == length(rxSymIndices), ...
    'calculateSER: length mismatch: tx=%d, rx=%d', ...
    length(txSymIndices), length(rxSymIndices));

numErrors = sum(txSymIndices(:) ~= rxSymIndices(:));
ser = numErrors / length(txSymIndices(:));

end
