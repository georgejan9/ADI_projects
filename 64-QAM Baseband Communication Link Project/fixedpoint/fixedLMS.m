function [w_final, mse_curve, eqOutput, overflowCount, saturationCount] = ...
    fixedLMS(rxSignal, txSymbols, cfg, wordLen, fracBits, fracBitsCoeff)
% fixedLMS - Fixed-point LMS adaptive equalizer
%
% Implements LMS with quantized signals and coefficients.
% The coefficient update is performed in fixed-point arithmetic.
%
% INPUTS:
%   rxSignal     - Received signal (complex column vector)
%   txSymbols    - Training symbols (complex column vector; can be longer than trainLen)
%   cfg          - Configuration structure (lms.mu, lms.numTaps, lms.trainingLength, cfg.M)
%   wordLen      - Total word length for signal quantization
%   fracBits     - Fractional bits for signal values
%   fracBitsCoeff- Fractional bits for coefficients (default: fracBits)
%
% OUTPUTS:
%   w_final      - Final fixed-point coefficients
%   mse_curve    - MSE vs iteration
%   eqOutput     - Equalized output
%   overflowCount    - Total overflow events
%   saturationCount  - Total saturation events

if nargin < 6 || isempty(fracBitsCoeff)
    fracBitsCoeff = fracBits;
end

mu        = cfg.lms.mu;
numTaps   = cfg.lms.numTaps;
trainLen  = cfg.lms.trainingLength;
M         = cfg.M;

rxSignal  = rxSignal(:);
N         = length(rxSignal);
numOut    = N - numTaps + 1;

% Fixed-point parameters
stepSig  = 2^(-fracBits);
stepCoef = 2^(-fracBitsCoeff);
intBitsSig  = wordLen - 1 - fracBits;
intBitsCoef = wordLen - 1 - fracBitsCoeff;
maxSig  = (2^intBitsSig)  - stepSig;
minSig  = -2^intBitsSig;
maxCoef = (2^intBitsCoef) - stepCoef;
minCoef = -2^intBitsCoef;

overflowCount   = 0;
saturationCount = 0;

    function xq = qSig(x)
        xq = round(x / stepSig) * stepSig;
    end

    function [xq, ovf] = satSig(x)
        if x > maxSig
            xq = maxSig; ovf = 1;
        elseif x < minSig
            xq = minSig; ovf = 1;
        else
            xq = x; ovf = 0;
        end
    end

    function xq = qCoef(x)
        xq = max(minCoef, min(maxCoef, round(x / stepCoef) * stepCoef));
    end

% Initialize weights (zero)
w = zeros(numTaps, 1);

eqOutput  = zeros(numOut, 1);
mse_curve = zeros(numOut, 1);
alpha = 0.01;
mse_est = 1.0;

for n = 1:numOut
    % Tap delay line
    x = rxSignal(n + numTaps - 1 : -1 : n);
    
    % Quantize input
    x_re = arrayfun(@(v) qSig(real(v)), x);
    x_im = arrayfun(@(v) qSig(imag(v)), x);
    x_q  = x_re + 1j * x_im;
    
    % FIR output: y = w^H * x
    acc_re = sum(real(w) .* x_re + imag(w) .* x_im);
    acc_im = sum(real(w) .* x_im - imag(w) .* x_re);
    [acc_re_s, ovfR] = satSig(acc_re);
    [acc_im_s, ovfI] = satSig(acc_im);
    overflowCount   = overflowCount + ovfR + ovfI;
    saturationCount = saturationCount + ovfR + ovfI;
    
    y = acc_re_s + 1j * acc_im_s;
    eqOutput(n) = y;
    
    % Desired symbol
    symIdx = n;
    if symIdx <= trainLen && ~isempty(txSymbols) && symIdx <= length(txSymbols)
        d = txSymbols(symIdx);
    else
        idx = qamdemod(y, M, 'Gray', 'OutputType', 'integer', 'UnitAveragePower', true);
        d   = qammod(idx, M, 'Gray', 'InputType', 'integer', 'UnitAveragePower', true);
    end
    
    % Error
    e = d - y;
    e_re = qSig(real(e)); e_im = qSig(imag(e));
    
    % MSE
    mse_est = (1 - alpha) * mse_est + alpha * (real(e)^2 + imag(e)^2);
    mse_curve(n) = mse_est;
    
    % LMS update: w += mu * x * conj(e)
    % conj(e) = e_re - j*e_im
    update_re = mu * (x_re * e_re + x_im * e_im);
    update_im = mu * (x_im * e_re - x_re * e_im);
    
    % Quantize update and add to weights
    w_new_re = arrayfun(@(wr, ur) qCoef(wr + qSig(ur)), real(w), update_re);
    w_new_im = arrayfun(@(wi, ui) qCoef(wi + qSig(ui)), imag(w), update_im);
    w = w_new_re + 1j * w_new_im;
end

w_final = w;

end
