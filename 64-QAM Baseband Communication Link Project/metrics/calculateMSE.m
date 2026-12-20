function mse = calculateMSE(txSymbols, rxSymbols)
% calculateMSE - Calculate Mean Square Error between transmitted and received symbols
%
% MSE = mean(|rxSymbols - txSymbols|^2)
%
% INPUTS:
%   txSymbols - Transmitted ideal symbols (complex vector)
%   rxSymbols - Received symbols (complex vector, same length)
%
% OUTPUT:
%   mse       - Mean square error (scalar, linear, not in dB)

assert(~isempty(txSymbols), 'calculateMSE: txSymbols is empty');
assert(length(txSymbols) == length(rxSymbols), ...
    'calculateMSE: length mismatch: tx=%d, rx=%d', ...
    length(txSymbols), length(rxSymbols));

txSymbols = txSymbols(:);
rxSymbols = rxSymbols(:);

mse = mean(abs(rxSymbols - txSymbols).^2);

end
