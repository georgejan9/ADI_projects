function [eqOutput, overflowCount, saturationCount] = fixedEqualizer(rxSignal, w_eq, ...
                                                       wordLen, fracBits, roundMode, ovfMode)
% fixedEqualizer - Fixed-point FIR equalizer implementation
%
% Performs FIR filtering with fixed-point arithmetic:
%   1. Quantize input signal
%   2. Quantize coefficients
%   3. Perform multiply-accumulate in fixed precision
%   4. Handle overflow/saturation
%
% INPUTS:
%   rxSignal      - Received signal (complex column vector)
%   w_eq          - Equalizer coefficients (complex column vector)
%   wordLen       - Total word length (bits)
%   fracBits      - Fractional bits
%   roundMode     - 'round', 'floor', 'ceil', 'convergent'
%   ovfMode       - 'saturate' or 'wrap'
%
% OUTPUTS:
%   eqOutput      - Fixed-point equalized output (as double with quantization applied)
%   overflowCount - Number of overflow events detected
%   saturationCount - Number of saturation events

if nargin < 5, roundMode = 'round'; end
if nargin < 6, ovfMode   = 'saturate'; end

rxSignal = rxSignal(:);
w_eq     = w_eq(:);
numTaps  = length(w_eq);
N        = length(rxSignal);
numOut   = N - numTaps + 1;

% Quantization step size
step = 2^(-fracBits);

% Max representable magnitude for signed fixed-point:
%   intBits = wordLen - 1 - fracBits
%   max = 2^intBits - step
intBits  = wordLen - 1 - fracBits;
maxVal   = (2^intBits) - step;
minVal   = -2^intBits;

overflowCount   = 0;
saturationCount = 0;

% Quantization helper (inline for speed)
    function xq = quantize_fp(x)
        % Quantize real value x to fixed-point grid
        xq = round(x / step) * step;  % Default round
        switch lower(roundMode)
            case 'floor'
                xq = floor(x / step) * step;
            case 'ceil'
                xq = ceil(x / step) * step;
            case 'convergent'
                xq = round(x / step) * step;  % MATLAB round is convergent for .5
        end
    end

    function [xq, ovf, sat] = saturate_fp(x)
        ovf = 0; sat = 0;
        if x > maxVal
            ovf = 1;
            if strcmpi(ovfMode, 'saturate')
                xq = maxVal; sat = 1;
            else  % wrap
                range = maxVal - minVal + step;
                xq = minVal + mod(x - minVal, range);
            end
        elseif x < minVal
            ovf = 1;
            if strcmpi(ovfMode, 'saturate')
                xq = minVal; sat = 1;
            else  % wrap
                range = maxVal - minVal + step;
                xq = maxVal - mod(minVal - x, range);
            end
        else
            xq = x;
        end
    end

% Quantize coefficients
w_q_real = zeros(numTaps, 1);
w_q_imag = zeros(numTaps, 1);
for k = 1:numTaps
    w_q_real(k) = quantize_fp(real(w_eq(k)));
    w_q_imag(k) = quantize_fp(imag(w_eq(k)));
end

eqOutput = zeros(numOut, 1);

for n = 1:numOut
    % Extract input state (tap delay line, newest first)
    x = rxSignal(n + numTaps - 1 : -1 : n);
    
    % Quantize input
    x_q_real = arrayfun(@(v) quantize_fp(real(v)), x);
    x_q_imag = arrayfun(@(v) quantize_fp(imag(v)), x);
    
    % Complex FIR: y = w' * x = sum_k conj(w_k) * x_k
    % Re(y) = sum_k [Re(w)*Re(x) + Im(w)*Im(x)]
    % Im(y) = sum_k [Re(w)*Im(x) - Im(w)*Re(x)]
    acc_re = 0;
    acc_im = 0;
    for k = 1:numTaps
        prod_re = quantize_fp(w_q_real(k) * x_q_real(k)) + ...
                  quantize_fp(w_q_imag(k) * x_q_imag(k));
        prod_im = quantize_fp(w_q_real(k) * x_q_imag(k)) - ...
                  quantize_fp(w_q_imag(k) * x_q_real(k));
        acc_re = acc_re + prod_re;
        acc_im = acc_im + prod_im;
    end
    
    % Handle accumulator overflow
    [acc_re_sat, ovf_re, sat_re] = saturate_fp(acc_re);
    [acc_im_sat, ovf_im, sat_im] = saturate_fp(acc_im);
    
    overflowCount   = overflowCount   + ovf_re + ovf_im;
    saturationCount = saturationCount + sat_re + sat_im;
    
    eqOutput(n) = acc_re_sat + 1j * acc_im_sat;
end

end
