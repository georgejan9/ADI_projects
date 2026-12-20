function [intBits, fracBits, totalBits] = determineIntegerBits(maxAbsValue, totalWordLen, safetyMargin)
% determineIntegerBits - Automatically calculate required integer bits for fixed-point
%
% For a signed fixed-point number with totalWordLen total bits:
%   1 sign bit + intBits integer magnitude bits + fracBits fractional bits
%   intBits = ceil(log2(maxAbsValue + epsilon)) with safety margin
%
% INPUTS:
%   maxAbsValue  - Maximum absolute value observed in simulation
%   totalWordLen - Total word length (sign + integer + fraction bits)
%   safetyMargin - Additional integer bits for safety (default: 1)
%
% OUTPUTS:
%   intBits   - Number of integer magnitude bits required (excluding sign)
%   fracBits  - Number of remaining fractional bits
%   totalBits - Total word length used

if nargin < 3 || isempty(safetyMargin)
    safetyMargin = 1;  % 1 extra bit for safety
end

assert(maxAbsValue >= 0, 'determineIntegerBits: maxAbsValue must be non-negative');
assert(totalWordLen > 2, 'determineIntegerBits: totalWordLen must be > 2');
assert(safetyMargin >= 0, 'determineIntegerBits: safetyMargin must be >= 0');

% Edge cases
if maxAbsValue == 0
    % Signal is always zero — allocate minimum
    intBits  = 0;
    fracBits = totalWordLen - 1;  % 1 sign bit
    totalBits = totalWordLen;
    return;
end

% Number of integer magnitude bits needed to represent maxAbsValue
% For signed representation: must represent values up to maxAbsValue
% Min integer bits = ceil(log2(maxAbsValue + eps)) with edge case handling
if maxAbsValue < 1.0
    % Value is less than 1 — needs 0 integer bits (all fractional)
    rawIntBits = 0;
elseif maxAbsValue == 1.0
    % Exactly 1.0: need 1 integer bit
    rawIntBits = 1;
else
    % General case
    rawIntBits = ceil(log2(maxAbsValue + eps));
    % Handle exact powers of 2 (e.g., maxAbsValue=2.0 -> log2=1, ceil=1 -> needs 2)
    if 2^rawIntBits <= maxAbsValue
        rawIntBits = rawIntBits + 1;
    end
end

% Apply safety margin
intBits = rawIntBits + safetyMargin;

% 1 sign bit is always present; intBits + 1 (sign) must not exceed totalWordLen
intBits = min(intBits, totalWordLen - 1);  % Leave at least 1 bit for fraction
intBits = max(intBits, 0);

% Fractional bits = remaining bits after sign and integer
fracBits  = totalWordLen - 1 - intBits;  % 1 sign bit
fracBits  = max(fracBits, 0);
totalBits = totalWordLen;

end
