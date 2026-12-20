function results = main_version1(cfg)
% main_version1.m - Version 1: Complete floating-point 64-QAM communication link
%
% System chain:
%   Random Bits -> Gray 64-QAM -> FIR Channel -> AWGN -> Fixed Equalizer -> Demod -> BER/SER/EVM
%
% Runs three scenarios:
%   1. AWGN-only baseline
%   2. FIR channel without equalizer
%   3. FIR channel with fixed linear equalizer (ZF/LS or MMSE)
%
% INPUT:
%   cfg - Configuration structure from config.m
%
% OUTPUT:
%   results - Structure with all simulation results and data

fprintf('\n========================================\n');
fprintf(' VERSION 1: Floating-Point 64-QAM Link \n');
fprintf('========================================\n');

%% ---- Setup ----
rng(cfg.randomSeed);  % Fixed seed for reproducibility
M          = cfg.M;
bps        = cfg.bitsPerSymbol;
SNRdB_vec  = cfg.SNRdB;
numSNR     = length(SNRdB_vec);
numBits    = cfg.numBits;
numSymbols = numBits / bps;
h          = cfg.channel.coeffsNorm;   % Normalized channel
L_ch       = length(h);

% Pre-allocate result arrays
ber_awgn    = zeros(1, numSNR);
ser_awgn    = zeros(1, numSNR);
evm_awgn    = zeros(1, numSNR);

ber_noeq    = zeros(1, numSNR);
ser_noeq    = zeros(1, numSNR);
evm_noeq    = zeros(1, numSNR);
mse_noeq    = zeros(1, numSNR);

ber_eq      = zeros(1, numSNR);
ser_eq      = zeros(1, numSNR);
evm_eq      = zeros(1, numSNR);
mse_eq      = zeros(1, numSNR);

%% ---- Generate baseline: ideal constellation ----
rng(cfg.randomSeed);
bits_ideal = generateBits(numBits, cfg.randomSeed);
[~, syms_ideal] = qamModulate(bits_ideal, M);

% Verify unit average power
actualPow = mean(abs(syms_ideal).^2);
fprintf('Average symbol power (should be ~1.0): %.6f\n', actualPow);

% Plot ideal constellation
plotConstellation(syms_ideal, '64-QAM Ideal Constellation (Gray-coded, Unit Power)', ...
    fullfile(cfg.paths.version1Figs, 'ideal_64qam_constellation'), cfg);

%% ---- Channel impulse/frequency response ----
plotChannelResponse(h, 'FIR Multipath Channel', ...
    fullfile(cfg.paths.version1Figs, 'channel_response'), cfg);

fprintf('Channel h = [%s] (normalized)\n', num2str(h, '%.4f '));
fprintf('Channel energy = %.6f (should be 1.0)\n', norm(h)^2);

%% ---- Design fixed linear equalizer ----
% Use median SNR for MMSE regularization
medianSNR = SNRdB_vec(ceil(numSNR/2));
noiseVarMed = 1 / (2 * 10^(medianSNR/10) * bps);

[w_eq, eqDelay] = designEqualizer(h, cfg.equalizer.length, cfg.equalizer.type, ...
                                   noiseVarMed, cfg.equalizer.delay);

fprintf('Equalizer: type=%s, taps=%d, delay=%d\n', ...
    cfg.equalizer.type, cfg.equalizer.length, eqDelay);
fprintf('Equalizer max coeff magnitude: %.4f\n', max(abs(w_eq)));

% Total combined delay for BER alignment
% After channel (L-1 samples of transient) + after equalizer (eqDelay)
% The full convolution output requires: take samples starting at eqDelay+1
% Total samples to skip = eqDelay (decision delay) from the equalized output
totalDelay_eq = eqDelay;

%% ---- SNR Loop ----
fprintf('\nRunning SNR sweep (%d to %d dB)...\n', SNRdB_vec(1), SNRdB_vec(end));

% Save one constellation at mid SNR for inspection
midSNRidx = ceil(numSNR / 2);
saved_noEQ_const = false;
saved_EQ_const   = false;

for snrIdx = 1:numSNR
    snr = SNRdB_vec(snrIdx);
    rng(cfg.randomSeed + snrIdx);  % Different seed per SNR point but reproducible
    
    %% Generate fresh bits for this SNR point
    bits_tx = generateBits(numBits);
    [~, syms_tx] = qamModulate(bits_tx, M);
    
    %% ---- Scenario 1: AWGN only ----
    syms_awgn = applyAWGN(syms_tx, snr, bps);
    [bits_awgn, symIdx_awgn] = qamDemodulate(syms_awgn, M);
    
    % Get tx symbol indices for SER
    bits_tx_reshaped = reshape(bits_tx, bps, numSymbols).';
    symIdx_tx = bi2de(bits_tx_reshaped, 'left-msb');
    
    ber_awgn(snrIdx) = calculateBER(bits_tx, bits_awgn);
    ser_awgn(snrIdx) = calculateSER(symIdx_tx, symIdx_awgn);
    evm_awgn(snrIdx) = calculateEVM(syms_tx, syms_awgn);
    
    %% ---- Scenario 2: FIR Channel + AWGN, No Equalizer ----
    % Apply channel (full convolution)
    rxChan = applyFIRChannel(syms_tx, h);
    % Apply AWGN to channel output
    rxChanAWGN = applyAWGN(rxChan, snr, bps);
    
    % For no-equalizer case: no delay offset needed beyond channel transient
    % Trim: discard first (L_ch-1) samples (channel transient), align with tx
    chanTransient = L_ch - 1;
    % rxChanAWGN has length numSymbols + (L_ch-1) due to full conv
    % Valid portion starts at index (L_ch) and has length numSymbols
    rx_noeq_valid = rxChanAWGN(L_ch : L_ch + numSymbols - 1);
    
    % Align (no additional delay for no-equalizer)
    [syms_tx_aligned, rx_noeq_aligned] = alignSignals(syms_tx, rx_noeq_valid, 0);
    
    [bits_noeq, symIdx_noeq] = qamDemodulate(rx_noeq_aligned, M);
    bits_tx_aligned = bits_tx(1:length(syms_tx_aligned)*bps);
    symIdx_tx_aligned = symIdx_tx(1:length(syms_tx_aligned));
    
    ber_noeq(snrIdx) = calculateBER(bits_tx_aligned, bits_noeq);
    ser_noeq(snrIdx) = calculateSER(symIdx_tx_aligned, symIdx_noeq);
    evm_noeq(snrIdx) = calculateEVM(syms_tx_aligned, rx_noeq_aligned);
    mse_noeq(snrIdx) = calculateMSE(syms_tx_aligned, rx_noeq_aligned);
    
    %% ---- Scenario 3: FIR Channel + AWGN + Fixed Equalizer ----
    % Apply equalizer to channel+noise output
    rxChanAWGN_col = rxChanAWGN(:);
    eqFull = applyEqualizer(rxChanAWGN_col, w_eq);
    
    % The designEqualizer Toeplitz method designs w_eq so that the COMBINED
    % impulse response g = conv(h, w_eq) peaks at index eqDelay (0-based).
    % Therefore: eqFull = conv(conv(tx,h), w_eq) = conv(tx, g)
    % and eqFull(n) ≈ tx(n - eqDelay), so eqFull(eqDelay+1) ≈ tx(1).
    % Correct 1-indexed start: eqDelay + 1  (NOT L_ch + eqDelay).
    startIdx = eqDelay + 1;   % 1-indexed: combined peak already at eqDelay
    endIdx   = startIdx + numSymbols - 1;
    
    if endIdx > length(eqFull)
        endIdx = length(eqFull);
    end
    
    rx_eq_valid = eqFull(startIdx:endIdx);
    validLen = length(rx_eq_valid);
    
    % Align with corresponding tx symbols
    syms_tx_eq = syms_tx(1:validLen);
    symIdx_tx_eq = symIdx_tx(1:validLen);
    bits_tx_eq = bits_tx(1:validLen*bps);
    
    [bits_eq, symIdx_eq] = qamDemodulate(rx_eq_valid, M);
    
    ber_eq(snrIdx) = calculateBER(bits_tx_eq, bits_eq);
    ser_eq(snrIdx) = calculateSER(symIdx_tx_eq, symIdx_eq);
    evm_eq(snrIdx) = calculateEVM(syms_tx_eq, rx_eq_valid);
    mse_eq(snrIdx) = calculateMSE(syms_tx_eq, rx_eq_valid);
    
    %% Save constellations at mid-SNR
    if snrIdx == midSNRidx
        % Constellation before equalization
        plotConstellation(rx_noeq_valid(1:min(5000,end)), ...
            sprintf('Before Equalization (SNR=%ddB)', snr), ...
            fullfile(cfg.paths.version1Figs, 'constellation_before_equalization'), cfg);
        % Constellation after equalization
        plotConstellation(rx_eq_valid(1:min(5000,end)), ...
            sprintf('After Equalization (%s, SNR=%ddB)', cfg.equalizer.type, snr), ...
            fullfile(cfg.paths.version1Figs, 'constellation_after_equalization'), cfg);
        % AWGN constellation
        plotConstellation(syms_awgn(1:min(5000,end)), ...
            sprintf('AWGN-Only Constellation (SNR=%ddB)', snr), ...
            fullfile(cfg.paths.version1Figs, sprintf('awgn_constellation_snr_%ddB', snr)), cfg);
    end
    
    fprintf('  SNR=%2ddB | BER(AWGN)=%.2e | BER(noEQ)=%.2e | BER(EQ)=%.2e\n', ...
        snr, ber_awgn(snrIdx), ber_noeq(snrIdx), ber_eq(snrIdx));
end

%% ---- Theoretical BER for 64-QAM over AWGN ----
% Approximate: BER ≈ (5/3) * Q(sqrt(4*Eb/N0 / 21)) for 64-QAM Gray coded
% More accurate: use berawgn from Communications Toolbox if available
try
    ber_theory = berawgn(SNRdB_vec, 'qam', M);
catch
    % Fallback approximation
    EbN0_lin = 10.^(SNRdB_vec/10);
    ber_theory = (5/18) * erfc(sqrt((2/21) * bps * EbN0_lin));
end

%% ---- Generate Result Plots ----
fprintf('\nGenerating Version 1 plots...\n');

% BER/SER comparison
berMat = [ber_awgn; ber_noeq; ber_eq];
serMat = [ser_awgn; ser_noeq; ser_eq];
labels = {'AWGN Only', 'Channel (No EQ)', sprintf('Channel + %s EQ', cfg.equalizer.type)};

plotBERSER(SNRdB_vec, berMat, serMat, labels, '64-QAM Version 1', ...
    fullfile(cfg.paths.version1Figs, 'ber_equalizer_comparison'), cfg, ber_theory);

% EVM comparison
evmMat = [evm_awgn; evm_noeq; evm_eq];
plotEVM(SNRdB_vec, evmMat, labels, '64-QAM Version 1', ...
    fullfile(cfg.paths.version1Figs, 'evm_equalizer_comparison'), cfg);

% MSE comparison (only channel scenarios)
fig_mse = figure('Visible', 'off');
semilogy(SNRdB_vec, mse_noeq, '-o', 'LineWidth', 1.5, 'DisplayName', 'No Equalizer');
hold on;
semilogy(SNRdB_vec, mse_eq, '-s', 'LineWidth', 1.5, 'DisplayName', 'With Equalizer');
grid on; box on;
xlabel('E_b/N_0 (dB)', 'FontSize', 11);
ylabel('MSE', 'FontSize', 11);
title('64-QAM Version 1 — MSE vs SNR', 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'southwest', 'FontSize', 10);
hold off;
saveFigureAuto(fig_mse, fullfile(cfg.paths.version1Figs, 'mse_comparison'), cfg);

%% ---- Complexity analysis ----
fprintf('\n--- Complexity Analysis ---\n');
L_eq = cfg.equalizer.length;
% Fixed linear equalizer: FIR filter = L_eq complex multiplies + L_eq-1 adds per symbol
mults_per_sym_eq = L_eq;      % Complex multiplications
adds_per_sym_eq  = L_eq - 1;  % Complex additions
coeff_mem_eq     = L_eq;      % Complex coefficients stored
state_mem_eq     = L_eq - 1;  % Tap delay line states

fprintf('Fixed Equalizer (%d taps):\n', L_eq);
fprintf('  Multiplications/symbol: %d (complex)\n', mults_per_sym_eq);
fprintf('  Additions/symbol:       %d (complex)\n', adds_per_sym_eq);
fprintf('  Coefficient memory:     %d complex values\n', coeff_mem_eq);
fprintf('  State memory:           %d complex values\n', state_mem_eq);

%% ---- Pack results ----
results.SNRdB      = SNRdB_vec;
results.ber_awgn   = ber_awgn;
results.ser_awgn   = ser_awgn;
results.evm_awgn   = evm_awgn;
results.ber_noeq   = ber_noeq;
results.ser_noeq   = ser_noeq;
results.evm_noeq   = evm_noeq;
results.mse_noeq   = mse_noeq;
results.ber_eq     = ber_eq;
results.ser_eq     = ser_eq;
results.evm_eq     = evm_eq;
results.mse_eq     = mse_eq;
results.ber_theory = ber_theory;
results.w_eq       = w_eq;
results.eqDelay    = eqDelay;
results.h          = h;
results.complexity.mults_per_sym = mults_per_sym_eq;
results.complexity.adds_per_sym  = adds_per_sym_eq;
results.complexity.coeff_mem     = coeff_mem_eq;
results.complexity.state_mem     = state_mem_eq;

%% ---- Save data ----
if cfg.results.saveResults
    dataPath = fullfile(cfg.paths.version1Data, 'version1_results.mat');
    save(dataPath, '-struct', 'results');
    fprintf('Version 1 results saved to: %s\n', dataPath);
    
    % Save CSV of BER/SER/EVM
    T = table(SNRdB_vec(:), ber_awgn(:), ser_awgn(:), evm_awgn(:), ...
              ber_noeq(:), ser_noeq(:), evm_noeq(:), mse_noeq(:), ...
              ber_eq(:), ser_eq(:), evm_eq(:), mse_eq(:), ber_theory(:), ...
              'VariableNames', {'SNRdB','BER_AWGN','SER_AWGN','EVM_AWGN', ...
              'BER_NoEQ','SER_NoEQ','EVM_NoEQ','MSE_NoEQ', ...
              'BER_EQ','SER_EQ','EVM_EQ','MSE_EQ','BER_Theory'});
    csvPath = fullfile(cfg.paths.version1Data, 'version1_results.csv');
    writetable(T, csvPath);
    fprintf('Version 1 CSV saved to: %s\n', csvPath);
end

fprintf('\nVersion 1 complete.\n');

end
