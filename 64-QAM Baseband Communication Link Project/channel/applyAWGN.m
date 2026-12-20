function [rxSignal, noisePower] = applyAWGN(txSignal, SNRdB, bitsPerSymbol)
% applyAWGN - Add complex AWGN to a normalized (unit average power) QAM signal
%
% INPUTS:
%   txSignal      - Complex transmitted signal vector (unit average power assumed)
%   SNRdB         - Signal-to-Noise Ratio in dB (Eb/N0 in dB)
%   bitsPerSymbol - Bits per symbol (log2(M)), used to convert Eb/N0 to Es/N0
%
% OUTPUTS:
%   rxSignal      - Complex received signal with AWGN
%   noisePower    - Actual noise variance per complex dimension (sigma^2 per dimension)
%
% Note: SNR here is Eb/N0. Es/N0 = Eb/N0 * bitsPerSymbol.
%       For unit-power symbols: noise variance per complex sample = Es / (2 * Es/N0)
%       = 1 / (2 * SNR_linear * bitsPerSymbol)

assert(~isempty(txSignal), 'applyAWGN: txSignal must not be empty');
assert(isscalar(SNRdB), 'applyAWGN: SNRdB must be a scalar');

% Compute per-sample noise variance
% Es/N0 (linear) = 10^(SNRdB/10) * bitsPerSymbol  (converting Eb/N0 to Es/N0)
EsN0_lin = 10^(SNRdB/10) * bitsPerSymbol;

% Noise variance per complex dimension: sigma^2 = Es / (2 * EsN0)
% For unit-average-power symbols: Es = 1
signalPower = mean(abs(txSignal).^2);  % Should be ~1.0
noisePower = signalPower / (2 * EsN0_lin);  % Per-dimension variance

% Generate complex AWGN: real and imag each ~ N(0, noisePower)
noise = sqrt(noisePower) * (randn(size(txSignal)) + 1j*randn(size(txSignal)));

rxSignal = txSignal + noise;

end
