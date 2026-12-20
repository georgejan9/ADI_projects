function fpResults = runFixedPointSims(cfg, v2results, rangeReport)
% runFixedPointSims - Run all fixed-point configurations and compare with floating-point
%
% Runs the fixed-point LMS equalizer for each word-length in cfg.fixedPoint.wordLengths.
% Computes BER, SER, EVM, MSE, SQNR, overflow, saturation for each configuration.
%
% INPUTS:
%   cfg         - Configuration structure
%   v2results   - Version 2 floating-point results (for comparison)
%   rangeReport - Integer-part report (for automatic frac-bit selection)
%
% OUTPUT:
%   fpResults   - Structure with all fixed-point simulation results

fprintf('\n========================================\n');
fprintf(' FIXED-POINT SIMULATIONS                \n');
fprintf('========================================\n');

M          = cfg.M;
bps        = cfg.bitsPerSymbol;
SNRdB_vec  = cfg.SNRdB;
numSNR     = length(SNRdB_vec);
numBits    = cfg.numBits;
numSymbols = numBits / bps;
h          = cfg.channel.coeffsNorm;
L_ch       = length(h);
wordLens   = cfg.fixedPoint.wordLengths;
numWL      = length(wordLens);
trainLen   = cfg.lms.trainingLength;

% Get recommended fractional bits from range report
% Use the 'input_signal' entry as the primary signal for frac-bit selection
if ~isempty(rangeReport) && isfield(rangeReport, 'fracBitsAll')
    % Find input_signal row index
    sigIdx = find(strcmp(rangeReport.signalNames, 'input_signal'), 1);
    if ~isempty(sigIdx)
        fracBitsFromReport = rangeReport.fracBitsAll(sigIdx, :);  % Per word-length
    else
        fracBitsFromReport = cfg.fixedPoint.fractionLengths;
    end
else
    fracBitsFromReport = cfg.fixedPoint.fractionLengths;
end

fprintf('Using fractional bits per word length:\n');
for wIdx = 1:numWL
    fprintf('  %d-bit: fracBits=%d (intBits=%d + 1 sign)\n', ...
        wordLens(wIdx), fracBitsFromReport(wIdx), ...
        wordLens(wIdx) - 1 - fracBitsFromReport(wIdx));
end

% Pre-allocate result arrays
ber_fp  = zeros(numWL, numSNR);
ser_fp  = zeros(numWL, numSNR);
evm_fp  = zeros(numWL, numSNR);
mse_fp  = zeros(numWL, numSNR);
sqnr_fp = zeros(numWL, numSNR);
ovf_fp  = zeros(numWL, numSNR);
sat_fp  = zeros(numWL, numSNR);

% Floating-point LMS reference for SQNR calculation
ber_fl  = v2results.ber_lms;
evm_fl  = v2results.evm_lms;
mse_fl  = v2results.mse_lms;

% Optimal LMS decision delay (must match main_version2 convention)
lmsOptDelay = floor(cfg.lms.numTaps / 2);   % = 5

for wIdx = 1:numWL
    wl      = wordLens(wIdx);
    fracB   = fracBitsFromReport(wIdx);
    fprintf('\n--- Word Length: %d bits (fracBits=%d) ---\n', wl, fracB);

    for snrIdx = 1:numSNR
        snr = SNRdB_vec(snrIdx);
        rng(cfg.randomSeed + snrIdx + 1000 + wIdx*100);

        % Generate bits and symbols
        bits_tx = generateBits(numBits);
        [~, syms_tx] = qamModulate(bits_tx, M);
        bits_tx_mat = reshape(bits_tx, bps, numSymbols).';
        symIdx_tx = bi2de(bits_tx_mat, 'left-msb');

        % Channel + AWGN
        rxChan = applyFIRChannel(syms_tx, h);
        rxSig  = applyAWGN(rxChan, snr, bps);
        rxSig_valid = rxSig(L_ch : L_ch + numSymbols - 1);

        trainSyms = syms_tx(1 + lmsOptDelay : min(trainLen + lmsOptDelay, numSymbols));

        % Run fixed-point LMS
        [~, ~, eqOut_fp, overflowCnt, satCnt] = ...
            fixedLMS(rxSig_valid, trainSyms, cfg, wl, fracB);

        ovf_fp(wIdx, snrIdx) = overflowCnt;
        sat_fp(wIdx, snrIdx) = satCnt;

        % Align and compute metrics — eqOut_fp(n) trained against syms_tx(n+lmsOptDelay)
        numTaps   = cfg.lms.numTaps;
        numOut    = length(eqOut_fp);
        txRef     = syms_tx(1 + lmsOptDelay : min(numOut + lmsOptDelay, numSymbols));
        txRef     = txRef(1:min(length(txRef), numOut));
        eqOut_fp_trim = eqOut_fp(1:length(txRef));

        txIdx_ref   = symIdx_tx(1 + lmsOptDelay : 1 + lmsOptDelay + length(txRef) - 1);
        bits_tx_ref = bits_tx(lmsOptDelay*bps + 1 : (lmsOptDelay + length(txRef))*bps);

        % Skip training phase for BER
        skipSym = min(trainLen + numTaps, length(txRef) - 10);
        if skipSym < 1, skipSym = 1; end

        eqOut_data = eqOut_fp_trim(skipSym:end);
        txRef_data = txRef(skipSym:end);
        txIdx_data = txIdx_ref(skipSym:end);
        bits_ref_data = bits_tx_ref((skipSym-1)*bps+1:end);

        [bits_rx_fp, symIdx_rx_fp] = qamDemodulate(eqOut_data, M);
        minBits = min(length(bits_ref_data), length(bits_rx_fp));
        minSyms = min(length(txIdx_data), length(symIdx_rx_fp));

        if minBits > 0 && minSyms > 0
            ber_fp(wIdx, snrIdx) = calculateBER(bits_ref_data(1:minBits), bits_rx_fp(1:minBits));
            ser_fp(wIdx, snrIdx) = calculateSER(txIdx_data(1:minSyms), symIdx_rx_fp(1:minSyms));
            evm_fp(wIdx, snrIdx) = calculateEVM(txRef_data(1:minSyms), eqOut_data(1:minSyms));
            mse_fp(wIdx, snrIdx) = calculateMSE(txRef_data(1:minSyms), eqOut_data(1:minSyms));

            % SQNR: ratio of signal power to quantization noise power
            % Compare fixed-point output with floating-point output
            % SQNR (dB) = 10*log10(mean(|ref|^2) / mean(|fp - fl|^2))
            sigPow = mean(abs(txRef_data(1:minSyms)).^2);
            if mse_fp(wIdx, snrIdx) > 0
                sqnr_fp(wIdx, snrIdx) = 10*log10(sigPow / mse_fp(wIdx, snrIdx));
            else
                sqnr_fp(wIdx, snrIdx) = 60;  % Very high (no quantization error)
            end
        end

        fprintf('  SNR=%2ddB | BER=%6.2e | EVM=%6.2f%% | Ovf=%4d | Sat=%4d\n', ...
            snr, ber_fp(wIdx,snrIdx), evm_fp(wIdx,snrIdx), overflowCnt, satCnt);
    end

    %% Plot fixed-point constellation at mid-SNR
    midIdx = ceil(numSNR/2);
    snr_mid = SNRdB_vec(midIdx);
    rng(cfg.randomSeed + 999 + wIdx);
    bits_c = generateBits(numBits);
    [~, syms_c] = qamModulate(bits_c, M);
    rxChan_c = applyFIRChannel(syms_c, h);
    rxSig_c  = applyAWGN(rxChan_c, snr_mid, bps);
    rxSig_cv = rxSig_c(L_ch:L_ch+numSymbols-1);
    trainC   = syms_c(1 + lmsOptDelay : min(trainLen + lmsOptDelay, numSymbols));
    [~, ~, eqOut_c, ~, ~] = fixedLMS(rxSig_cv, trainC, cfg, wl, fracB);
    numOut_c = length(eqOut_c);
    txRef_c = syms_c(1 + lmsOptDelay : min(numOut_c + lmsOptDelay, numSymbols));
    txRef_c = txRef_c(1:min(length(txRef_c),numOut_c));
    eqOut_c_trim = eqOut_c(1:length(txRef_c));
    skipC = min(trainLen+cfg.lms.numTaps, length(txRef_c)-1);
    if skipC < 1, skipC = 1; end
    constData = eqOut_c_trim(skipC:min(skipC+4999,end));
    plotConstellation(constData, ...
        sprintf('Fixed-Point %d-bit Constellation (SNR=%ddB)', wl, snr_mid), ...
        fullfile(cfg.paths.fixedptFigs, sprintf('fixed_point_%dbit_constellation', wl)), cfg);
end

%% ---- Generate comparison plots ----
fprintf('\nGenerating fixed-point comparison plots...\n');
plotWordLengthComparison(SNRdB_vec, ber_fp, evm_fp, mse_fp, wordLens, ...
    ber_fl, evm_fl, mse_fl, ...
    fullfile(cfg.paths.fixedptFigs, 'fixed_vs_floating'), cfg);

% SQNR comparison
fig_sqnr = figure('Visible', 'off');
colors_s = lines(numWL);
hold on;
for wIdx = 1:numWL
    plot(SNRdB_vec, sqnr_fp(wIdx,:), '-o', 'Color', colors_s(wIdx,:), ...
        'LineWidth', 1.5, 'MarkerSize', 6, ...
        'DisplayName', sprintf('%d-bit', wordLens(wIdx)));
end
grid on; box on;
xlabel('E_b/N_0 (dB)', 'FontSize', 11);
ylabel('SQNR (dB)', 'FontSize', 11);
title('SQNR vs SNR — Fixed-Point Configurations', 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'northwest', 'FontSize', 10);
hold off;
saveFigureAuto(fig_sqnr, fullfile(cfg.paths.fixedptFigs, 'sqnr_comparison'), cfg);

% Overflow count comparison
fig_ovf = figure('Visible', 'off');
hold on;
for wIdx = 1:numWL
    bar_data = ovf_fp(wIdx,:);
    plot(SNRdB_vec, bar_data, '-s', 'Color', colors_s(wIdx,:), ...
        'LineWidth', 1.5, 'MarkerSize', 6, ...
        'DisplayName', sprintf('%d-bit', wordLens(wIdx)));
end
grid on; box on;
xlabel('E_b/N_0 (dB)', 'FontSize', 11);
ylabel('Overflow Count (per SNR point)', 'FontSize', 11);
title('Overflow Events vs SNR — Fixed-Point', 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'northeast', 'FontSize', 10);
hold off;
saveFigureAuto(fig_ovf, fullfile(cfg.paths.fixedptFigs, 'overflow_comparison'), cfg);

%% ---- Implementation Cost Table ----
fprintf('\n--- Fixed-Point Implementation Cost ---\n');
fprintf('%-10s  %-6s  %-8s  %-8s  %-12s\n', 'WordLen', 'FracB', 'CoeffMem', 'StateMem', 'CoeffBits');
numTaps_fp = cfg.lms.numTaps;
for wIdx = 1:numWL
    wl = wordLens(wIdx);
    fB = fracBitsFromReport(wIdx);
    fprintf('%-10d  %-6d  %-8d  %-8d  %-12d\n', ...
        wl, fB, numTaps_fp, numTaps_fp-1, numTaps_fp*wl);
end

%% ---- Pack and save results ----
fpResults.SNRdB     = SNRdB_vec;
fpResults.wordLens  = wordLens;
fpResults.fracBits  = fracBitsFromReport;
fpResults.ber_fp    = ber_fp;
fpResults.ser_fp    = ser_fp;
fpResults.evm_fp    = evm_fp;
fpResults.mse_fp    = mse_fp;
fpResults.sqnr_fp   = sqnr_fp;
fpResults.ovf_fp    = ovf_fp;
fpResults.sat_fp    = sat_fp;
fpResults.ber_fl    = ber_fl;
fpResults.evm_fl    = evm_fl;
fpResults.mse_fl    = mse_fl;

if cfg.results.saveResults
    matPath = fullfile(cfg.paths.fixedptData, 'fixedpoint_results.mat');
    save(matPath, '-struct', 'fpResults');
    fprintf('\nFixed-point results saved to: %s\n', matPath);

    % CSV per word length
    for wIdx = 1:numWL
        wl = wordLens(wIdx);
        Tfp = table(SNRdB_vec(:), ber_fp(wIdx,:)', ser_fp(wIdx,:)', ...
            evm_fp(wIdx,:)', mse_fp(wIdx,:)', sqnr_fp(wIdx,:)', ...
            ovf_fp(wIdx,:)', sat_fp(wIdx,:)', ...
            'VariableNames', {'SNRdB','BER','SER','EVM','MSE','SQNR','Overflow','Saturation'});
        csvFP = fullfile(cfg.paths.fixedptData, sprintf('fixedpoint_%dbit.csv', wl));
        writetable(Tfp, csvFP);
    end
    fprintf('Fixed-point CSVs saved.\n');
end

fprintf('\nFixed-point simulations complete.\n');
end
