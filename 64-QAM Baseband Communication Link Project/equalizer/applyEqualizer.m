function eqOutput = applyEqualizer(rxSignal, w_eq)
% applyEqualizer - Apply FIR equalizer coefficients to received signal
%
% Performs FIR filtering: eqOutput = conv(rxSignal, w_eq)
% The output is the FULL linear convolution. The caller must apply
% alignment/delay to extract the correctly delayed samples.
%
% INPUTS:
%   rxSignal - Received complex signal (column or row vector)
%   w_eq     - Equalizer coefficients (column or row vector)
%
% OUTPUT:
%   eqOutput - Equalized signal (full convolution, length = len(rx)+len(w)-1)

assert(~isempty(rxSignal), 'applyEqualizer: rxSignal is empty');
assert(~isempty(w_eq), 'applyEqualizer: w_eq is empty');

isRow = isrow(rxSignal);
rxSignal = rxSignal(:);   % Force column
w_eq     = w_eq(:);

% FIR filtering via convolution
eqOutput = conv(rxSignal, w_eq);

if isRow
    eqOutput = eqOutput.';
end

end
