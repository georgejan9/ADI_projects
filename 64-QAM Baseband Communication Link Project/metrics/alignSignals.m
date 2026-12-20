function [txAligned, rxAligned] = alignSignals(txSignal, rxSignal, totalDelay)
% alignSignals - Align transmitted and received signals by removing delay and transients
%
% This function accounts for the combined delay introduced by:
%   - FIR channel (introduces ISI; first valid output at tap 0)
%   - Fixed equalizer decision delay
%   - Filter transient (channel length - 1 + equalizer length - 1 samples)
%
% After calling this function, txAligned(k) corresponds to rxAligned(k).
%
% INPUTS:
%   txSignal   - Transmitted symbols (column or row vector)
%   rxSignal   - Received/equalized symbols (column or row vector)
%   totalDelay - Total delay in samples to skip at start of rxSignal
%                and at end of txSignal. Typically:
%                  totalDelay = decisionDelay  (for equalized output)
%                For unequalized channel output, use 0 and trim manually.
%
% OUTPUTS:
%   txAligned  - Trimmed transmitted symbols (same orientation as input)
%   rxAligned  - Trimmed received symbols (same orientation as input)
%
% Example:
%   For channel h (L taps) and equalizer (E taps, delay D):
%   The total transient is (L-1) + (E-1) samples.
%   Decision delay D causes rxSignal to be delayed by D relative to tx.
%   => txAligned = txSignal(1 : end-totalDelay)
%   => rxAligned = rxSignal(totalDelay+1 : totalDelay+length(txAligned))

assert(~isempty(txSignal), 'alignSignals: txSignal is empty');
assert(~isempty(rxSignal), 'alignSignals: rxSignal is empty');
assert(totalDelay >= 0, 'alignSignals: totalDelay must be >= 0');

isRow = isrow(txSignal);
txSignal = txSignal(:);  % Force column
rxSignal = rxSignal(:);

N_tx = length(txSignal);
N_rx = length(rxSignal);

% After equalization:
%   rxSignal(totalDelay+1) corresponds to txSignal(1)
% So valid range:
%   rx indices: totalDelay+1 to min(N_rx, N_tx+totalDelay)
%   tx indices: 1 to min(N_tx, N_rx-totalDelay)

rxStart = totalDelay + 1;
rxEnd   = min(N_rx, N_tx + totalDelay);
txStart = 1;
txEnd   = rxEnd - totalDelay;

assert(rxStart <= N_rx, 'alignSignals: totalDelay (%d) >= length(rxSignal) (%d)', ...
    totalDelay, N_rx);
assert(txEnd >= 1, 'alignSignals: no valid samples after alignment');

txAligned = txSignal(txStart:txEnd);
rxAligned = rxSignal(rxStart:rxEnd);

% Ensure equal length
minLen = min(length(txAligned), length(rxAligned));
txAligned = txAligned(1:minLen);
rxAligned = rxAligned(1:minLen);

if isRow
    txAligned = txAligned.';
    rxAligned = rxAligned.';
end

assert(length(txAligned) == length(rxAligned), ...
    'alignSignals: output lengths differ (%d vs %d)', ...
    length(txAligned), length(rxAligned));

end
