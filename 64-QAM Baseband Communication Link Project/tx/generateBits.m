function bits = generateBits(numBits, randomSeed)
% generateBits - Generate random binary information bits
%
% INPUTS:
%   numBits    - Number of bits to generate
%   randomSeed - Random seed (optional; if provided, resets rng)
%
% OUTPUT:
%   bits       - Row vector of random binary bits (0s and 1s), 1 x numBits

if nargin >= 2 && ~isempty(randomSeed)
    rng(randomSeed);
end

assert(numBits > 0, 'generateBits: numBits must be positive');

bits = randi([0, 1], 1, numBits);

end
