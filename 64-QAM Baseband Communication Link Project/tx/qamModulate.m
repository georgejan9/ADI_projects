function [symbols, symbolsNorm] = qamModulate(bits, M)
% qamModulate - Gray-coded M-QAM modulation with unit average power normalization
%
% INPUTS:
%   bits          - Binary bit stream (row vector), length must be multiple of log2(M)
%   M             - Modulation order (e.g., 64)
%
% OUTPUTS:
%   symbols       - Complex QAM symbols before normalization (unnormalized)
%   symbolsNorm   - Complex QAM symbols normalized to unit average power
%
% The function uses MATLAB's qammod with Gray coding and then normalizes
% so that E[|s|^2] = 1.

bitsPerSym = log2(M);
assert(mod(length(bits), bitsPerSym) == 0, ...
    'qamModulate: bit length must be a multiple of log2(M)=%d', bitsPerSym);
assert(mod(log2(M), 1) == 0 && M >= 4, 'qamModulate: M must be a power of 2 >= 4');

numSymbols = length(bits) / bitsPerSym;

% Reshape bits into bitsPerSym-row matrix, each column is one symbol
bitMatrix = reshape(bits, bitsPerSym, numSymbols);

% Convert bit groups to integer indices (MSB first)
symIndices = bi2de(bitMatrix.', 'left-msb');

% Use MATLAB qammod with Gray coding and input in integer form
% 'UnitAveragePower' = false so we get the standard grid, then normalize manually
% This gives control over normalization factor for verification
symbols = qammod(symIndices, M, 'Gray', 'InputType', 'integer', ...
                 'UnitAveragePower', false);

% Compute and apply normalization factor to achieve unit average power
% E[|s|^2] should equal 1
avgPow = mean(abs(symbols).^2);
normFactor = sqrt(avgPow);
symbolsNorm = symbols / normFactor;

% Verification (soft check - warn if significantly off)
actualPow = mean(abs(symbolsNorm).^2);
if abs(actualPow - 1.0) > 0.01
    warning('qamModulate: normalized power=%.4f (expected 1.0)', actualPow);
end

end
