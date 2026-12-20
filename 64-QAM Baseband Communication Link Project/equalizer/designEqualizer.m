function [w_eq, delay] = designEqualizer(h, eqLen, eqType, noiseVar, delay)
% designEqualizer - Design a fixed linear FIR equalizer (ZF/LS or MMSE)
%
% INPUTS:
%   h        - Normalized channel impulse response (column or row vector)
%   eqLen    - Number of equalizer taps (odd recommended for symmetric design)
%   eqType   - 'ZF', 'LS', or 'MMSE'
%   noiseVar - Noise variance per complex sample (scalar). Used only for MMSE.
%              Set to 0 or [] for ZF/LS.
%   delay    - Decision delay in samples (0 to eqLen-1).
%              Optimal delay is typically (eqLen-1)/2 or determined by channel.
%
% OUTPUT:
%   w_eq     - Equalizer coefficients (column vector, length eqLen)
%   delay    - Decision delay used (returned for bookkeeping)
%
% Method:
%   Build the channel convolution matrix H (Toeplitz), then:
%   LS/ZF:  w = pinv(H) * e_d   (least-squares pseudo-inverse)
%   MMSE:   w = (H*H' + sigma^2*I)^{-1} * H * e_d
%   where e_d is a unit impulse at the decision delay position.

assert(~isempty(h), 'designEqualizer: channel h is empty');
assert(eqLen > 0, 'designEqualizer: eqLen must be positive');

if nargin < 4 || isempty(noiseVar)
    noiseVar = 0;
end

h = h(:);                  % Column
L = length(h);             % Channel length
N = eqLen + L - 1;         % Length of convolution output (eq * channel)

% Validate delay
maxDelay = N - 1;
delay = min(max(delay, 0), maxDelay);

% Build channel convolution matrix H (N x eqLen)
% H_{i,j} = h(i - j + 1) for valid indices, else 0
% Rows index output sample, columns index equalizer tap
H = zeros(N, eqLen);
for col = 1:eqLen
    rows = col : col + L - 1;
    H(rows, col) = h;
end

% Desired response vector: impulse at decision delay
d = zeros(N, 1);
d(delay + 1) = 1;

% Design equalizer
switch upper(eqType)
    case {'ZF', 'LS'}
        % Least-squares: minimize ||H*w - d||^2
        w_eq = pinv(H) * d;
    case 'MMSE'
        % MMSE: minimize E[|e|^2] = (H'H + sigma^2*I)^{-1} H' d
        % (Wiener-Hopf solution for linear MMSE equalizer)
        assert(noiseVar > 0, 'designEqualizer: MMSE requires noiseVar > 0');
        HtH = H' * H;
        w_eq = (HtH + noiseVar * eye(eqLen)) \ (H' * d);
    otherwise
        error('designEqualizer: unknown eqType ''%s''. Use ZF, LS, or MMSE.', eqType);
end

w_eq = w_eq(:);            % Ensure column vector

end
