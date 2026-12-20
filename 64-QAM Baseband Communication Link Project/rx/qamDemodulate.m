function [bits_rx, symIndices_rx] = qamDemodulate(symbols, M)
% qamDemodulate - Gray-coded M-QAM demodulation
%
% INPUTS:
%   symbols      - Complex received symbols (possibly un-normalized)
%                  The function expects symbols in the SAME scale as qammod output.
%                  If input symbols were normalized (unit power), they are first
%                  de-normalized using the same factor as qamModulate.
%   M            - Modulation order (e.g., 64)
%
% OUTPUTS:
%   bits_rx      - Demodulated bit stream (row vector)
%   symIndices_rx- Demodulated symbol indices (integer, 0 to M-1)
%
% Note: qamdemod in MATLAB handles unit-average-power symbols when
%       'UnitAveragePower' = true. We set this consistently with qamModulate.

assert(~isempty(symbols), 'qamDemodulate: symbols must not be empty');
assert(mod(log2(M), 1) == 0 && M >= 4, 'qamDemodulate: M must be a power of 2 >= 4');

bitsPerSym = log2(M);

% Hard-decision demodulation with Gray mapping
% 'UnitAveragePower' = true matches the normalization in qamModulate
% where we normalized symbols to unit average power
symIndices_rx = qamdemod(symbols, M, 'Gray', 'OutputType', 'integer', ...
                          'UnitAveragePower', true);

% Convert symbol indices to bits (MSB first)
% bi2de uses little-endian by default; de2bi with 'left-msb' gives MSB first
bits_rx = de2bi(symIndices_rx, bitsPerSym, 'left-msb');
bits_rx = reshape(bits_rx.', 1, []);  % Serialize to row vector

end
