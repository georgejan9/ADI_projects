function [w_final, mse_curve, eqOutput, tapHistory] = lmsEqualizer(rxSignal, txSymbols, cfg)
% lmsEqualizer - Complex LMS adaptive FIR equalizer
%
% Implements symbol-spaced complex LMS equalization.
%
% LMS update convention (standard complex gradient descent):
%   y[n]   = w^H[n] * x[n]           (FIR filter output, complex inner product)
%   e[n]   = d[n] - y[n]             (error: desired minus actual)
%   w[n+1] = w[n] + mu * x[n] * conj(e[n])   (coefficient update)
%
% where x[n] is the input state vector (tap delay line).
%
% INPUTS:
%   rxSignal  - Received complex signal column vector
%   txSymbols - Known transmitted symbols (complex, for training mode)
%               In decision-directed mode, this can be empty ([] or leave unused)
%   cfg       - Configuration structure with fields:
%     .lms.mu              - LMS step size
%     .lms.numTaps         - Number of equalizer taps
%     .lms.trainingLength  - Number of training symbols (0 = full DD)
%     .lms.mode            - Operating mode string:
%                            'training'          - Supervised training only; w not updated after trainLen
%                            'decision_directed' - Pure DD from start (no known pilot symbols used)
%                            'combined'          - Training for first trainLen symbols, then DD updates continue
%                            'frozen'            - Training for first trainLen symbols, then w FROZEN (no more updates)
%     .M                   - Modulation order (for DD decisions)
%
% OUTPUTS:
%   w_final    - Final equalizer weights (numTaps x 1 complex vector)
%   mse_curve  - MSE vs iteration (length = number of output samples)
%   eqOutput   - Equalized output symbols (full length)
%   tapHistory - Selected tap coefficient trajectories (numTaps x numSymbols)

mu        = cfg.lms.mu;
numTaps   = cfg.lms.numTaps;
trainLen  = cfg.lms.trainingLength;
mode      = cfg.lms.mode;
M         = cfg.M;

rxSignal  = rxSignal(:);   % Ensure column
N         = length(rxSignal);

assert(numTaps > 0, 'lmsEqualizer: numTaps must be positive');
assert(mu > 0, 'lmsEqualizer: mu must be positive');
assert(N >= numTaps, 'lmsEqualizer: rxSignal too short for numTaps=%d', numTaps);

if ~isempty(txSymbols)
    txSymbols = txSymbols(:);
end

% Initialize
w         = zeros(numTaps, 1);          % Equalizer weights
numOut    = N - numTaps + 1;            % Number of valid output samples
eqOutput  = zeros(numOut, 1);
mse_curve = zeros(numOut, 1);
tapHistory = zeros(numTaps, numOut);

% Running MSE estimate (exponential average)
alpha = 0.01;       % Smoothing factor for MSE estimate
mse_est = 1.0;

for n = 1:numOut
    % Extract input state vector (tap delay line, newest sample first)
    x = rxSignal(n + numTaps - 1 : -1 : n);   % numTaps x 1, newest first
    
    % FIR filter output: y = w^H * x = conj(w)' * x
    y = w' * x;
    eqOutput(n) = y;
    
    % Determine desired symbol d[n]
    symIdx = n;   % Reference transmitted symbol index (training must be aligned)
    
    if strcmp(mode, 'training') || strcmp(mode, 'combined') || strcmp(mode, 'frozen')
        if symIdx <= trainLen && ~isempty(txSymbols) && symIdx <= length(txSymbols)
            % Training mode: use known symbol
            d = txSymbols(symIdx);
        else
            % Decision-directed mode after training (or DD input for frozen desired signal)
            dIdx = qamdemod(y, M, 'Gray', 'OutputType', 'integer', 'UnitAveragePower', true);
            d = qammod(dIdx, M, 'Gray', 'InputType', 'integer', 'UnitAveragePower', true);
        end
    else
        % Pure decision-directed
        dIdx = qamdemod(y, M, 'Gray', 'OutputType', 'integer', 'UnitAveragePower', true);
        d = qammod(dIdx, M, 'Gray', 'InputType', 'integer', 'UnitAveragePower', true);
    end
    
    % Error
    e = d - y;
    
    % MSE estimate (running exponential average)
    mse_est = (1 - alpha) * mse_est + alpha * abs(e)^2;
    mse_curve(n) = mse_est;
    
    % LMS coefficient update: w[n+1] = w[n] + mu * x[n] * conj(e[n])
    % FROZEN mode: do NOT update w after training phase completes
    if strcmp(mode, 'frozen') && symIdx > trainLen
        % Weights are locked — no update applied
    else
        w = w + mu * x * conj(e);
    end
    
    % Store tap trajectories
    tapHistory(:, n) = w;
end

w_final = w;

end
