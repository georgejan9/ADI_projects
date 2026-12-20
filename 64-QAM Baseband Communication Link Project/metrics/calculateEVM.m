function evm_rms = calculateEVM(txSymbols, rxSymbols)
% calculateEVM - Calculate Error Vector Magnitude (EVM) in percent RMS
%
% EVM_RMS = sqrt( mean(|e|^2) / mean(|s_ref|^2) ) * 100%
%
% where e = rxSymbols - txSymbols (error vector)
%       s_ref = txSymbols (reference ideal symbol)
%
% INPUTS:
%   txSymbols - Transmitted ideal symbols (complex vector)
%   rxSymbols - Received symbols (complex vector, same length)
%
% OUTPUT:
%   evm_rms   - EVM in percent RMS (scalar)

assert(~isempty(txSymbols), 'calculateEVM: txSymbols is empty');
assert(length(txSymbols) == length(rxSymbols), ...
    'calculateEVM: length mismatch: tx=%d, rx=%d', ...
    length(txSymbols), length(rxSymbols));

txSymbols = txSymbols(:);
rxSymbols = rxSymbols(:);

errorVec   = rxSymbols - txSymbols;
errPow     = mean(abs(errorVec).^2);
refPow     = mean(abs(txSymbols).^2);

assert(refPow > 0, 'calculateEVM: reference power is zero');

evm_rms = 100 * sqrt(errPow / refPow);  % In percent

end
