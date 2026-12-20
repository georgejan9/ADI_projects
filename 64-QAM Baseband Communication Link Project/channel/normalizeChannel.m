function h_norm = normalizeChannel(h)
% normalizeChannel - Normalize FIR channel coefficients to unit energy
%
% INPUTS:
%   h      - Channel impulse response (vector of complex or real taps)
%
% OUTPUT:
%   h_norm - Channel taps normalized so that sum(|h|^2) = 1 (unit energy)

assert(~isempty(h), 'normalizeChannel: channel must not be empty');

h = h(:).';              % Ensure row vector
energy = norm(h)^2;      % sum(|h_k|^2)

assert(energy > 0, 'normalizeChannel: channel has zero energy');

h_norm = h / sqrt(energy);

% Verification
actualEnergy = norm(h_norm)^2;
assert(abs(actualEnergy - 1.0) < 1e-10, ...
    'normalizeChannel: normalization failed, energy=%.6f', actualEnergy);

end
