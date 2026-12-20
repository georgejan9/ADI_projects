function [H_freq, f_norm, impulse] = channelResponse(h, Nfft)
% channelResponse - Compute channel impulse and frequency response
%
% INPUTS:
%   h     - Channel impulse response coefficients (row or column vector)
%   Nfft  - Number of FFT points for frequency response (default: 512)
%
% OUTPUTS:
%   H_freq   - Complex channel frequency response, length Nfft
%   f_norm   - Normalized frequency axis [-0.5, 0.5)
%   impulse  - Channel impulse response (column vector, same as h)

if nargin < 2 || isempty(Nfft)
    Nfft = 512;
end

assert(~isempty(h), 'channelResponse: channel h is empty');

h = h(:);                                    % Ensure column
impulse = h;

% Frequency response via FFT
H_raw   = fft(h, Nfft);
H_freq  = fftshift(H_raw);                   % Centered at DC

% Frequency axis: normalized [-0.5, 0.5)
f_norm = (-Nfft/2 : Nfft/2-1) / Nfft;

end
