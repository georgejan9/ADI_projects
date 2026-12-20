function results = main_version2(cfg, v1results)
% main_version2.m - Version 2: LMS Adaptive Equalizer + Fixed-Point Extension
%
% Extends Version 1 with:
%   1. Complex LMS adaptive equalizer (training + decision-directed)
%   2. LMS learning curve and tap trajectories
%   3. Step-size parameter study
%   4. Equalizer-length parameter study
%   5. Channel variation / tracking study
%   6. Comparison: LMS vs fixed linear equalizer
%
% INPUTS:
%   cfg       - Configuration structure from config.m
%   v1results - Results from main_version1 (for comparison plots)

fprintf('\n========================================\n');
fprintf(' VERSION 2: LMS Adaptive Equalizer     \n');
fprintf('========================================\n');

%% ---- Setup ----
rng(cfg.randomSeed);
M           = cfg.M;
bps         = cfg.bitsPerSymbol;
SNRdB_vec   = cfg.SNRdB;
numSNR      = length(SNRdB_vec);
numBits     = cfg.numBits;
numSymbols  = numBits / bps;
h           = cfg.channel.coeffsNorm;
L_ch        = length(h);
trainLen    = cfg.lms.trainingLength;

% Operating SNR for parameter studies (use a mid-range value)
opSNR = 20;   % dB
opSNRidx = find(SNRdB_vec == opSNR, 1);
if isempty(opSNRidx), opSNRidx = ceil(numSNR/2); end

% Pre-allocate BER/SER/EVM/MSE for full SNR sweep
ber_lms  = zeros(1, numSNR);
ser_lms  = zeros(1, numSNR);
evm_lms  = zeros(1, numSNR);
mse_lms  = zeros(1, numSNR);

fprintf('\n--- Full SNR Sweep with LMS ---\n');

% Optimal LMS decision delay for this tap-line arrangement:
%   Tap line at step n covers rxSig_op_v(n:n+numTaps-1), which covers
%   tx(n:n+numTaps+L_ch-2). The center of the window is ~tx(n+lmsOptDelay).
%   Both training symbols and BER reference must use the same offset.
lmsOptDelay = floor(cfg.lms.numTaps / 2);   % = 5

for snrIdx = 1:numSNR
    snr = SNRdB_vec(snrIdx);
    rng(cfg.randomSeed + snrIdx + 100);

    % Generate bits and symbols
    bits_tx = generateBits(numBits);
    [~, syms_tx] = qamModulate(bits_tx, M);
    bits_tx_reshaped = reshape(bits_tx, bps, numSymbols).';
    symIdx_tx = bi2de(bits_tx_reshaped, 'left-msb');

    % Apply channel + AWGN
    rxChan = applyFIRChannel(syms_tx, h);
    rxSignal = applyAWGN(rxChan, snr, bps);

    % Trim channel transient: first valid output starts at index L_ch
    rxSignal_valid = rxSignal(L_ch : L_ch + numSymbols - 1);

    numTaps   = cfg.lms.numTaps;
    numLMSout = numSymbols - numTaps + 1;

    % Training symbols shifted by lmsOptDelay:
    %   txSymbols(n) = syms_tx(n + lmsOptDelay)  so LMS learns eqOut(n)→tx(n+lmsOptDelay)
    tStart = 1 + lmsOptDelay;
    tEnd   = min(trainLen + lmsOptDelay, numSymbols);
    trainSyms = syms_tx(tStart : tEnd);

    % Run LMS
    cfg_lms = cfg;
    cfg_lms.lms.mode = 'combined';
    [w_lms, mse_curve, eqOut, ~] = lmsEqualizer(rxSignal_valid, trainSyms, cfg_lms);

    % BER reference also shifted by lmsOptDelay (consistent with training)
    refStart = 1 + lmsOptDelay;
    refEnd   = min(numLMSout + lmsOptDelay, numSymbols);
    txRef = syms_tx(refStart : refEnd);
    txRef = txRef(1 : min(length(txRef), length(eqOut)));
    eqOut = eqOut(1 : length(txRef));

    txSymIdx_ref = symIdx_tx(refStart : refStart + length(txRef) - 1);
    bits_tx_ref  = bits_tx(lmsOptDelay*bps + 1 : (lmsOptDelay + length(txRef))*bps);

    % Skip training portion for BER (use only data after convergence)
    skipSym = min(trainLen + numTaps, length(txRef) - 10);
    if skipSym < 1, skipSym = 1; end

    txRef_data    = txRef(skipSym:end);
    eqOut_data    = eqOut(skipSym:end);
    txIdx_data    = txSymIdx_ref(skipSym:end);
    bits_tx_data  = bits_tx_ref((skipSym-1)*bps + 1 : end);

    [bits_lms, symIdx_lms] = qamDemodulate(eqOut_data, M);
    minLen = min(length(bits_tx_data), length(bits_lms));
    bits_lms = bits_lms(1:minLen);
    bits_tx_data = bits_tx_data(1:minLen);
    minSymLen = min(length(txIdx_data), length(symIdx_lms));

    ber_lms(snrIdx) = calculateBER(bits_tx_data, bits_lms);
    ser_lms(snrIdx) = calculateSER(txIdx_data(1:minSymLen), symIdx_lms(1:minSymLen));
    evm_lms(snrIdx) = calculateEVM(txRef_data(1:minSymLen), eqOut_data(1:minSymLen));
    mse_lms(snrIdx) = calculateMSE(txRef_data(1:minSymLen), eqOut_data(1:minSymLen));

    fprintf('  SNR=%2ddB | BER(LMS)=%.2e | EVM(LMS)=%.2f%%\n', ...
        snr, ber_lms(snrIdx), evm_lms(snrIdx));
end

%% ---- Detailed run at operating SNR for plots ----
fprintf('\n--- Detailed LMS run at SNR=%ddB for plots ---\n', SNRdB_vec(opSNRidx));
rng(cfg.randomSeed + 200);
snr_op = SNRdB_vec(opSNRidx);
bits_op = generateBits(numBits);
[~, syms_op] = qamModulate(bits_op, M);

rxChan_op   = applyFIRChannel(syms_op, h);
rxSig_op    = applyAWGN(rxChan_op, snr_op, bps);
rxSig_op_v  = rxSig_op(L_ch : L_ch + numSymbols - 1);

numTaps = cfg.lms.numTaps;
% Use same lmsOptDelay as SNR loop for consistent results
trainSyms_op = syms_op(1 + lmsOptDelay : min(trainLen + lmsOptDelay, numSymbols));
cfg_op = cfg; cfg_op.lms.mode = 'combined';
[w_lms_op, mse_op, eqOut_op, tapHist_op] = lmsEqualizer(rxSig_op_v, trainSyms_op, cfg_op);

% Save learning curve + tap trajectories
plotLMSCurves(mse_op, tapHist_op, trainLen, cfg.lms.mu, ...
    sprintf('LMS (\\mu=%.4f, %d taps, SNR=%ddB)', cfg.lms.mu, numTaps, snr_op), ...
    fullfile(cfg.paths.lmsFigs, 'lms_learning_curve'), cfg);

% Align reference with lmsOptDelay offset (same as training)
numLMSout_op = length(eqOut_op);
txRef_op = syms_op(1 + lmsOptDelay : min(numLMSout_op + lmsOptDelay, numSymbols));
txRef_op = txRef_op(1:min(length(txRef_op), length(eqOut_op)));
eqOut_op_trim = eqOut_op(1:length(txRef_op));

plotConstellation(eqOut_op_trim(min(trainLen+1,end):min(trainLen+3000,end)), ...
    sprintf('LMS Equalized Constellation (SNR=%ddB)', snr_op), ...
    fullfile(cfg.paths.version2Figs, 'lms_equalized_constellation'), cfg);

%% ---- Store floating-point LMS state for range analysis ----
% Error signal
eqErr_op = txRef_op(1:length(eqOut_op_trim)) - eqOut_op_trim;
% LMS update term (approximate using last weights and first sample)
updateTerm_approx = cfg.lms.mu * rxSig_op_v(end) * conj(eqErr_op(end));

results.fp_ranges.rxSignal     = rxSig_op_v;
results.fp_ranges.w_eq         = w_lms_op;
results.fp_ranges.eqOutput     = eqOut_op_trim;
results.fp_ranges.txSymbols    = txRef_op(1:length(eqOut_op_trim));
results.fp_ranges.errorSignal  = eqErr_op;
results.fp_ranges.updateTerm   = updateTerm_approx * ones(size(eqErr_op));

%% ---- Parameter Study 1: Step-size sweep ----
fprintf('\n--- LMS Step-Size Parameter Study ---\n');
muSweep = cfg.lms.muSweep;
numMu   = length(muSweep);
mse_mu_final = zeros(1, numMu);
ber_mu        = zeros(1, numMu);
mse_mu_curves = cell(1, numMu);

for k = 1:numMu
    rng(cfg.randomSeed + 300 + k);
    cfg_mu = cfg; cfg_mu.lms.mu = muSweep(k); cfg_mu.lms.mode = 'combined';
    [~, mse_k, eqOut_k, ~] = lmsEqualizer(rxSig_op_v, trainSyms_op, cfg_mu);
    mse_mu_curves{k} = mse_k;
    mse_mu_final(k)  = mean(mse_k(max(end-500,1):end));

    % BER after training — reference uses same lmsOptDelay as training symbols
    numOut_k = length(eqOut_k);
    txRef_k = syms_op(1 + lmsOptDelay : min(numOut_k + lmsOptDelay, numSymbols));
    txRef_k = txRef_k(1:min(length(txRef_k), numOut_k));
    eqOut_k_trim = eqOut_k(1:length(txRef_k));
    skipK = min(trainLen+numTaps, length(txRef_k)-10);
    if skipK < 1, skipK = 1; end
    bits_op_reshaped = reshape(bits_op, bps, numSymbols).';
    symIdx_op = bi2de(bits_op_reshaped, 'left-msb');
    txRef_bits = bits_op(lmsOptDelay*bps + 1 : (lmsOptDelay + length(txRef_k))*bps);
    [bits_mu, ~] = qamDemodulate(eqOut_k_trim(skipK:end), M);
    minLen_mu = min(length(txRef_bits((skipK-1)*bps+1:end)), length(bits_mu));
    if minLen_mu > 0
        ber_mu(k) = calculateBER(txRef_bits((skipK-1)*bps+1:(skipK-1)*bps+minLen_mu), bits_mu(1:minLen_mu));
    end
    fprintf('  mu=%.4f | Steady-state MSE=%.4e | BER=%.2e\n', muSweep(k), mse_mu_final(k), ber_mu(k));
end

% Plot step-size comparison
fig_mu = figure('Visible', 'off');
colors_mu = lines(numMu);
hold on;
for k = 1:numMu
    semilogy(1:length(mse_mu_curves{k}), mse_mu_curves{k}, '-', 'Color', colors_mu(k,:), ...
        'LineWidth', 1.2, 'DisplayName', sprintf('\\mu=%.4f', muSweep(k)));
end
grid on; box on;
xlabel('Symbol Index', 'FontSize', 11);
ylabel('MSE (running average)', 'FontSize', 11);
title(sprintf('LMS Step-Size Study (SNR=%ddB, %d taps)', snr_op, numTaps), ...
    'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'northeast', 'FontSize', 9);
hold off;
saveFigureAuto(fig_mu, fullfile(cfg.paths.lmsFigs, 'lms_step_size_comparison'), cfg);

%% ---- Parameter Study 2: Equalizer-length sweep ----
fprintf('\n--- LMS Equalizer-Length Parameter Study ---\n');
tapSweep = cfg.lms.tapSweep;
numTapSw = length(tapSweep);
mse_tap_final = zeros(1, numTapSw);
ber_tap       = zeros(1, numTapSw);
mse_tap_curves = cell(1, numTapSw);

for k = 1:numTapSw
    rng(cfg.randomSeed + 400 + k);
    cfg_tap = cfg;
    cfg_tap.lms.numTaps = tapSweep(k);
    cfg_tap.lms.mode = 'combined';
    % Each tap count has its own optimal delay
    lmsOptDelay_k2 = floor(tapSweep(k) / 2);
    % Re-run with tap-specific training symbols
    trainSyms_k2 = syms_op(1 + lmsOptDelay_k2 : min(trainLen + lmsOptDelay_k2, numSymbols));
    [~, mse_k2, eqOut_k2, ~] = lmsEqualizer(rxSig_op_v, trainSyms_k2, cfg_tap);
    mse_tap_curves{k} = mse_k2;
    mse_tap_final(k)  = mean(mse_k2(max(end-200,1):end));

    numOut_k2 = length(eqOut_k2);
    txRef_k2 = syms_op(1 + lmsOptDelay_k2 : min(numOut_k2 + lmsOptDelay_k2, numSymbols));
    txRef_k2 = txRef_k2(1:min(length(txRef_k2), numOut_k2));
    eqOut_k2_trim = eqOut_k2(1:length(txRef_k2));
    skipK2 = min(trainLen+tapSweep(k), length(txRef_k2)-10);
    if skipK2 < 1, skipK2 = 1; end
    txRef_bits2 = bits_op(lmsOptDelay_k2*bps + 1 : (lmsOptDelay_k2 + length(txRef_k2))*bps);
    [bits_tap, ~] = qamDemodulate(eqOut_k2_trim(skipK2:end), M);
    minLen_tap = min(length(txRef_bits2((skipK2-1)*bps+1:end)), length(bits_tap));
    if minLen_tap > 0
        ber_tap(k) = calculateBER(txRef_bits2((skipK2-1)*bps+1:(skipK2-1)*bps+minLen_tap), bits_tap(1:minLen_tap));
    end
    fprintf('  numTaps=%2d | Steady-state MSE=%.4e | BER=%.2e\n', tapSweep(k), mse_tap_final(k), ber_tap(k));
end

fig_tap = figure('Visible', 'off');
colors_tap = lines(numTapSw);
hold on;
for k = 1:numTapSw
    semilogy(1:length(mse_tap_curves{k}), mse_tap_curves{k}, '-', 'Color', colors_tap(k,:), ...
        'LineWidth', 1.2, 'DisplayName', sprintf('%d taps', tapSweep(k)));
end
grid on; box on;
xlabel('Symbol Index', 'FontSize', 11);
ylabel('MSE (running average)', 'FontSize', 11);
title(sprintf('LMS Equalizer-Length Study (\\mu=%.4f, SNR=%ddB)', cfg.lms.mu, snr_op), ...
    'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'northeast', 'FontSize', 9);
hold off;
saveFigureAuto(fig_tap, fullfile(cfg.paths.lmsFigs, 'lms_equalizer_length_comparison'), cfg);

%% ---- Parameter Study 3: Channel Variation / Tracking — 3-Mode Comparison ----
% Compares three LMS operating modes across an abrupt channel change:
%   Mode 1 — Continuous Adaptation ('combined')  : training then DD, adapts after channel switch
%   Mode 2 — Frozen Coefficients   ('frozen')    : weights locked after training, cannot re-adapt
%   Mode 3 — Decision-Directed     ('decision_directed'): pure DD from start, adapts throughout
fprintf('\n--- LMS Channel Variation / Tracking Study (3-Mode Comparison) ---\n');
h2 = normalizeChannel(cfg.lms.varChannelCoeffs);  % Changed channel
switchSym = cfg.lms.varSwitchSymbol;
totalSymTracking = switchSym * 2;

rng(cfg.randomSeed + 500);
bits_track = generateBits(totalSymTracking * bps);
[~, syms_track] = qamModulate(bits_track, M);

% Channel 1 portion (original h)
rxCh1 = applyFIRChannel(syms_track(1:switchSym), h);
rxNoise1 = applyAWGN(rxCh1, snr_op, bps);
rxTrim1 = rxNoise1(L_ch:end);

% Channel 2 portion (changed h2)
rxCh2 = applyFIRChannel(syms_track(switchSym+1:end), h2);
rxNoise2 = applyAWGN(rxCh2, snr_op, bps);
rxTrim2 = rxNoise2(length(h2):end);

% Concatenate into one continuous stream for the tracking experiment
rxTracking = [rxTrim1(:); rxTrim2(:)];
numTrack = length(rxTracking);
trainSyms_track = syms_track(1:min(trainLen, numTrack));

% --- Mode 1: Continuous Adaptation (training -> DD, adapts after switch) ---
cfg_continuous = cfg; cfg_continuous.lms.mode = 'combined';
[~, mse_continuous, ~, ~] = lmsEqualizer(rxTracking, trainSyms_track, cfg_continuous);

% --- Mode 2: Frozen Coefficients (training then weights locked) ---
cfg_frozen = cfg; cfg_frozen.lms.mode = 'frozen';
[~, mse_frozen, ~, ~] = lmsEqualizer(rxTracking, trainSyms_track, cfg_frozen);

% --- Mode 3: Decision-Directed (pure DD from start — no known training pilots) ---
cfg_dd = cfg; cfg_dd.lms.mode = 'decision_directed';
[~, mse_dd, ~, ~] = lmsEqualizer(rxTracking, [], cfg_dd);

fprintf('  Continuous adaptation: final MSE=%.4e\n', mean(mse_continuous(max(end-200,1):end)));
fprintf('  Frozen coefficients:   final MSE=%.4e\n', mean(mse_frozen(max(end-200,1):end)));
fprintf('  Decision-directed:     final MSE=%.4e\n', mean(mse_dd(max(end-200,1):end)));

% Plot all three MSE curves on the same axes
fig_track = figure('Visible', 'off');
semilogy(1:length(mse_continuous), mse_continuous, 'b-', 'LineWidth', 1.5, ...
    'DisplayName', 'Continuous Adaptation (DD after training)');
hold on;
semilogy(1:length(mse_frozen), mse_frozen, 'r-', 'LineWidth', 1.5, ...
    'DisplayName', 'Frozen Coefficients (locked after training)');
semilogy(1:length(mse_dd), mse_dd, 'g-', 'LineWidth', 1.5, ...
    'DisplayName', 'Pure Decision-Directed (no training)');
xline(switchSym, 'k--', 'LineWidth', 2, 'Label', 'Channel Switch', ...
    'LabelVerticalAlignment', 'middle', 'FontSize', 9);
if trainLen > 0 && trainLen < length(mse_continuous)
    xline(trainLen, 'm--', 'LineWidth', 1.5, 'Label', 'Training End', ...
        'LabelVerticalAlignment', 'middle', 'FontSize', 9);
end
grid on; box on;
xlabel('Symbol Index', 'FontSize', 11);
ylabel('MSE (running exponential average)', 'FontSize', 11);
title(sprintf('LMS Channel Tracking — 3-Mode Comparison (SNR=%ddB, \\mu=%.4f)', snr_op, cfg.lms.mu), ...
    'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'northeast', 'FontSize', 9);
hold off;
saveFigureAuto(fig_track, fullfile(cfg.paths.lmsFigs, 'lms_channel_tracking'), cfg);

%% ---- Compare LMS vs Fixed Linear Equalizer ----
fprintf('\n--- LMS vs Fixed Linear Equalizer Comparison ---\n');
if ~isempty(v1results)
    berMat_cmp = [v1results.ber_awgn; v1results.ber_eq; ber_lms];
    serMat_cmp = [v1results.ser_awgn; v1results.ser_eq; ser_lms];
    labels_cmp = {'AWGN Baseline', sprintf('Fixed %s EQ', cfg.equalizer.type), 'LMS Adaptive EQ'};
    plotBERSER(SNRdB_vec, berMat_cmp, serMat_cmp, labels_cmp, ...
        '64-QAM: LMS vs Fixed EQ', ...
        fullfile(cfg.paths.version2Figs, 'lms_vs_fixed_eq_ber'), cfg, v1results.ber_theory);

    evmMat_cmp = [v1results.evm_awgn; v1results.evm_eq; evm_lms];
    plotEVM(SNRdB_vec, evmMat_cmp, labels_cmp, '64-QAM: LMS vs Fixed EQ', ...
        fullfile(cfg.paths.version2Figs, 'lms_vs_fixed_eq_evm'), cfg);
end

%% ---- Complexity Analysis ----
fprintf('\n--- LMS Complexity ---\n');
L_lms = cfg.lms.numTaps;
% Per symbol: FIR filter (L mults + L-1 adds) + error (1 sub) + update (L mults + L adds)
lms_mults = 2 * L_lms;     % Filter + update
lms_adds  = 2 * L_lms - 1; % Filter + update
coeff_mem_lms = L_lms;
state_mem_lms = L_lms - 1;
fprintf('LMS Equalizer (%d taps):\n', L_lms);
fprintf('  Multiplications/symbol: %d (complex)\n', lms_mults);
fprintf('  Additions/symbol:       %d (complex)\n', lms_adds);
fprintf('  Coefficient memory:     %d complex values\n', coeff_mem_lms);
fprintf('  State memory:           %d complex values\n', state_mem_lms);

%% ---- Pack results ----
results.SNRdB     = SNRdB_vec;
results.ber_lms   = ber_lms;
results.ser_lms   = ser_lms;
results.evm_lms   = evm_lms;
results.mse_lms   = mse_lms;
results.w_lms_final = w_lms_op;
results.mse_curve_op = mse_op;
results.tapHist_op   = tapHist_op;
results.mu_sweep.muSweep     = muSweep;
results.mu_sweep.mse_final   = mse_mu_final;
results.mu_sweep.ber          = ber_mu;
results.tap_sweep.tapSweep   = tapSweep;
results.tap_sweep.mse_final  = mse_tap_final;
results.tap_sweep.ber         = ber_tap;
results.tracking.mse_curve_continuous = mse_continuous;
results.tracking.mse_curve_frozen     = mse_frozen;
results.tracking.mse_curve_dd         = mse_dd;
results.tracking.switchSym   = switchSym;
results.complexity.mults_per_sym = lms_mults;
results.complexity.adds_per_sym  = lms_adds;
results.complexity.coeff_mem     = coeff_mem_lms;
results.complexity.state_mem     = state_mem_lms;

%% ---- Save data ----
if cfg.results.saveResults
    dataPath = fullfile(cfg.paths.version2Data, 'version2_results.mat');
    save(dataPath, '-struct', 'results');
    fprintf('Version 2 results saved to: %s\n', dataPath);

    T2 = table(SNRdB_vec(:), ber_lms(:), ser_lms(:), evm_lms(:), mse_lms(:), ...
        'VariableNames', {'SNRdB','BER_LMS','SER_LMS','EVM_LMS','MSE_LMS'});
    csvPath2 = fullfile(cfg.paths.version2Data, 'version2_results.csv');
    writetable(T2, csvPath2);
    fprintf('Version 2 CSV saved to: %s\n', csvPath2);
end

fprintf('\nVersion 2 complete.\n');
end
