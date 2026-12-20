function ranges = collectRanges(rxSignal, w_eq, lmsOutput, txSymbols, eqOutput, ...
                                  errorSignal, updateTerm)
% collectRanges - Collect min/max/maxAbs ranges of key signals for fixed-point analysis
%
% INPUTS:
%   rxSignal   - Received signal (channel output + noise)
%   w_eq       - Equalizer coefficients (at convergence)
%   lmsOutput  - LMS equalizer output symbols
%   txSymbols  - Transmitted symbols (reference)
%   eqOutput   - Equalized output (before decision)
%   errorSignal- LMS error signal
%   updateTerm - LMS update term (mu * x * conj(e))
%
% OUTPUT:
%   ranges - Structure with fields for each signal:
%            .signalName.min, .max, .maxAbs

ranges = struct();

function r = computeRange(x, name)
    x = x(:);
    % Handle complex: analyze real and imag separately, then combined magnitude
    re = real(x);
    im = imag(x);
    r.name    = name;
    r.minReal = min(re);
    r.maxReal = max(re);
    r.minImag = min(im);
    r.maxImag = max(im);
    r.minVal  = min(min(re), min(im));
    r.maxVal  = max(max(re), max(im));
    r.maxAbs  = max(abs(x));
    r.rmsVal  = sqrt(mean(abs(x).^2));
end

if ~isempty(rxSignal)
    ranges.input_signal = computeRange(rxSignal, 'input_signal');
end

% Equalizer state/input to first tap — same as rxSignal for symbol-spaced
if ~isempty(rxSignal)
    ranges.equalizer_state = computeRange(rxSignal, 'equalizer_state');
end

if ~isempty(w_eq)
    ranges.equalizer_coefficients = computeRange(w_eq, 'equalizer_coefficients');
end

if ~isempty(eqOutput)
    ranges.equalizer_output = computeRange(eqOutput, 'equalizer_output');
end

if ~isempty(txSymbols)
    ranges.desired_symbol = computeRange(txSymbols, 'desired_symbol');
end

if ~isempty(errorSignal)
    ranges.error_signal = computeRange(errorSignal, 'error_signal');
end

if ~isempty(updateTerm)
    ranges.lms_update_term = computeRange(updateTerm, 'lms_update_term');
end

% Accumulator: output of FIR filter accumulation
% For N-tap filter: accumulator range ~ N * max(input) * max(weight)
if ~isempty(rxSignal) && ~isempty(w_eq)
    maxIn  = max(abs(rxSignal(:)));
    maxW   = max(abs(w_eq(:)));
    numTaps = length(w_eq);
    accumMax = numTaps * maxIn * maxW;
    r.name    = 'accumulator';
    r.minReal = -accumMax;
    r.maxReal = accumMax;
    r.minImag = -accumMax;
    r.maxImag = accumMax;
    r.minVal  = -accumMax;
    r.maxVal  = accumMax;
    r.maxAbs  = accumMax;
    r.rmsVal  = accumMax / sqrt(numTaps);  % Approximate
    ranges.accumulator = r;
end

end
