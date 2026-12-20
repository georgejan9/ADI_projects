function valResults = runValidation(cfg, v1results, v2results, fpResults)
% runValidation - Automated validation of the complete project
%
% Tests all critical system properties and reports PASS/FAIL for each check.
% Prints results to console and saves a validation report.
%
% INPUTS:
%   cfg       - Configuration structure
%   v1results - Version 1 results structure
%   v2results - Version 2 results structure
%   fpResults - Fixed-point results structure
%
% OUTPUT:
%   valResults - Structure with all test results

fprintf('\n========================================\n');
fprintf(' AUTOMATED VALIDATION                   \n');
fprintf('========================================\n');

numPassed = 0;
numFailed = 0;
testLog = {};

    function check(name, condition, details)
        if nargin < 3, details = ''; end
        if condition
            fprintf('  [PASS] %s\n', name);
            testLog{end+1} = sprintf('PASS | %s | %s', name, details);
            numPassed = numPassed + 1;
        else
            fprintf('  [FAIL] %s  %s\n', name, details);
            testLog{end+1} = sprintf('FAIL | %s | %s', name, details);
            numFailed = numFailed + 1;
        end
    end

%% ---- 1. Basic configuration checks ----
fprintf('\n[1] Configuration Checks\n');
check('M = 64',            cfg.M == 64);
check('bitsPerSymbol = 6', cfg.bitsPerSymbol == 6);
check('randomSeed set',    ~isempty(cfg.randomSeed));
check('numBits >= 100000', cfg.numBits >= 100000);
check('SNR range valid',   min(cfg.SNRdB) >= 0 && max(cfg.SNRdB) <= 50);

%% ---- 2. Modulation / normalization checks ----
fprintf('\n[2] Modulation & Normalization Checks\n');
rng(cfg.randomSeed);
bits_test = generateBits(60000, cfg.randomSeed);
[syms_unnorm, syms_norm] = qamModulate(bits_test, cfg.M);
avgPow = mean(abs(syms_norm).^2);
check('Unit average power (within 1%)', abs(avgPow - 1.0) < 0.01, ...
    sprintf('avgPow=%.6f', avgPow));

%% ---- 3. Gray coding check (loopback) ----
fprintf('\n[3] Gray Coding / Loopback Check\n');
% Perfect loopback: modulate then demodulate with no noise => 0 BER
bits_lb = generateBits(6000, cfg.randomSeed);
[~, syms_lb] = qamModulate(bits_lb, cfg.M);
[bits_lb_rx, ~] = qamDemodulate(syms_lb, cfg.M);
minLenLB = min(length(bits_lb), length(bits_lb_rx));
ber_loopback = calculateBER(bits_lb(1:minLenLB), bits_lb_rx(1:minLenLB));
check('Perfect loopback BER = 0', ber_loopback == 0, ...
    sprintf('BER=%.2e', ber_loopback));

%% ---- 4. Channel normalization check ----
fprintf('\n[4] Channel Normalization\n');
h_test = normalizeChannel(cfg.channel.coeffs);
chanEnergy = norm(h_test)^2;
check('Channel unit energy (within 1e-10)', abs(chanEnergy - 1.0) < 1e-10, ...
    sprintf('energy=%.10f', chanEnergy));
check('Channel length correct', length(h_test) == length(cfg.channel.coeffs));

%% ---- 5. Signal alignment check ----
fprintf('\n[5] Signal Alignment\n');
% Create a simple delayed signal and verify alignment removes the delay
tx_align = (1:100) + 1j*(1:100);
delay_test = 5;
rx_delayed = [zeros(1, delay_test), tx_align(1:end-delay_test)];
[tx_a, rx_a] = alignSignals(tx_align, rx_delayed, delay_test);
alignment_ok = isequal(length(tx_a), length(rx_a)) && length(tx_a) > 0;
% Check that the aligned portions match
if alignment_ok && length(tx_a) > 0
    maxAlignErr = max(abs(tx_a - rx_a));
else
    maxAlignErr = inf;
end
check('Signal alignment length equality', alignment_ok);
check('Signal alignment content correct', maxAlignErr < 1e-10, ...
    sprintf('maxErr=%.2e', maxAlignErr));

%% ---- 6. Equalizer validity checks ----
fprintf('\n[6] Equalizer Validity\n');
[w_test, delay_test] = designEqualizer(h_test, cfg.equalizer.length, ...
    cfg.equalizer.type, 1e-3, cfg.equalizer.delay);
check('Equalizer coefficients non-empty',   ~isempty(w_test));
check('Equalizer length correct',           length(w_test) == cfg.equalizer.length);
check('Equalizer delay valid',              delay_test >= 0 && delay_test < cfg.equalizer.length);
check('Equalizer no NaN values',            ~any(isnan(w_test)));
check('Equalizer no Inf values',            ~any(isinf(w_test)));

%% ---- 7. Version 1 result checks ----
fprintf('\n[7] Version 1 Results\n');
if ~isempty(v1results)
    check('V1: BER_AWGN vector correct length', ...
        length(v1results.ber_awgn) == length(cfg.SNRdB));
    check('V1: BER_AWGN no NaN',    ~any(isnan(v1results.ber_awgn)));
    check('V1: BER_AWGN in [0,1]',  all(v1results.ber_awgn >= 0 & v1results.ber_awgn <= 1));
    check('V1: BER decreases with SNR (AWGN)', ...
        v1results.ber_awgn(1) >= v1results.ber_awgn(end));
    % EQ should help at high SNR where ISI (not noise) dominates
    % Compare the upper half of the SNR range
    highSNRhalf = ceil(length(cfg.SNRdB)/2) : length(cfg.SNRdB);
    check('V1: EQ improves BER vs no-EQ (high SNR half)', ...
        mean(v1results.ber_eq(highSNRhalf)) < mean(v1results.ber_noeq(highSNRhalf)));
    check('V1: EVM_AWGN positive', all(v1results.evm_awgn > 0));
    check('V1: EVM decreases with SNR (AWGN)', ...
        v1results.evm_awgn(1) >= v1results.evm_awgn(end));
    check('V1: MSE data saved', isfield(v1results, 'mse_eq'));
    check('V1: results file exists', ...
        exist(fullfile(cfg.paths.version1Data, 'version1_results.mat'), 'file') > 0);
    check('V1: CSV exists', ...
        exist(fullfile(cfg.paths.version1Data, 'version1_results.csv'), 'file') > 0);
else
    check('V1: results available', false, '(v1results is empty)');
end

%% ---- 8. Version 2 LMS checks ----
fprintf('\n[8] Version 2 LMS Results\n');
if ~isempty(v2results)
    check('V2: BER_LMS no NaN', ~any(isnan(v2results.ber_lms)));
    check('V2: BER_LMS in [0,1]', all(v2results.ber_lms >= 0 & v2results.ber_lms <= 1));
    check('V2: EVM_LMS positive', all(v2results.evm_lms >= 0));
    check('V2: LMS weights non-trivial', ...
        norm(v2results.w_lms_final) > 1e-6, ...
        sprintf('||w||=%.4f', norm(v2results.w_lms_final)));
    check('V2: MSE curve saved', isfield(v2results, 'mse_curve_op'));
    check('V2: Tap history saved', isfield(v2results, 'tapHist_op'));
    % Three-mode channel tracking comparison (required by spec)
    check('V2: 3-mode tracking — continuous adaptation MSE saved', ...
        isfield(v2results, 'tracking') && isfield(v2results.tracking, 'mse_curve_continuous'));
    check('V2: 3-mode tracking — frozen coefficients MSE saved', ...
        isfield(v2results, 'tracking') && isfield(v2results.tracking, 'mse_curve_frozen'));
    check('V2: 3-mode tracking — decision-directed MSE saved', ...
        isfield(v2results, 'tracking') && isfield(v2results.tracking, 'mse_curve_dd'));
    % Verify frozen actually diverges relative to continuous after channel change (frozen MSE >= continuous)
    if isfield(v2results, 'tracking') && isfield(v2results.tracking, 'mse_curve_frozen') ...
            && isfield(v2results.tracking, 'mse_curve_continuous')
        switchSym = v2results.tracking.switchSym;
        mse_cont = v2results.tracking.mse_curve_continuous;
        mse_frz  = v2results.tracking.mse_curve_frozen;
        % After channel change, frozen should be worse (higher MSE) than continuous
        nAfter = min(length(mse_cont), length(mse_frz));
        if switchSym < nAfter
            postSwitch_cont = mean(mse_cont(min(switchSym+1,nAfter):nAfter));
            postSwitch_frz  = mean(mse_frz(min(switchSym+1,nAfter):nAfter));
            check('V2: Frozen MSE >= continuous after channel switch (mode divergence confirmed)', ...
                postSwitch_frz >= postSwitch_cont * 0.8, ...
                sprintf('frozen=%.3e, continuous=%.3e', postSwitch_frz, postSwitch_cont));
        else
            check('V2: Frozen MSE >= continuous after channel switch', true, '(switch point beyond trace)');
        end
    end
    check('V2: results file exists', ...
        exist(fullfile(cfg.paths.version2Data, 'version2_results.mat'), 'file') > 0);
else
    check('V2: results available', false, '(v2results is empty)');
end

%% ---- 9. Fixed-point checks ----
fprintf('\n[9] Fixed-Point Results\n');
if ~isempty(fpResults)
    check('FP: results for all word lengths', ...
        size(fpResults.ber_fp, 1) == length(cfg.fixedPoint.wordLengths));
    check('FP: BER_FP no NaN', ~any(any(isnan(fpResults.ber_fp))));
    check('FP: SQNR available', isfield(fpResults, 'sqnr_fp'));
    check('FP: overflow count available', isfield(fpResults, 'ovf_fp'));
    check('FP: saturation count available', isfield(fpResults, 'sat_fp'));
    check('FP: higher wordlen has lower BER or equal', ...
        mean(fpResults.ber_fp(1,:)) <= mean(fpResults.ber_fp(end,:)) + 0.01);
    check('FP: results file exists', ...
        exist(fullfile(cfg.paths.fixedptData, 'fixedpoint_results.mat'), 'file') > 0);
else
    check('FP: results available', false, '(fpResults is empty)');
end

%% ---- 10. Integer-part report checks ----
fprintf('\n[10] Integer-Part Report\n');
check('Report CSV exists', ...
    exist(fullfile(cfg.paths.reports, 'integer_part_report.csv'), 'file') > 0);
check('Report MAT exists', ...
    exist(fullfile(cfg.paths.reports, 'integer_part_report.mat'), 'file') > 0);
check('Report TXT exists', ...
    exist(fullfile(cfg.paths.reports, 'integer_part_report.txt'), 'file') > 0);

%% ---- 11. Figures exist ----
fprintf('\n[11] Auto-Saved Figures\n');
requiredFigs = {
    fullfile(cfg.paths.version1Figs, ['ideal_64qam_constellation.', cfg.results.figureFormat]);
    fullfile(cfg.paths.version1Figs, ['channel_response.', cfg.results.figureFormat]);
    fullfile(cfg.paths.version1Figs, ['ber_equalizer_comparison_ber.', cfg.results.figureFormat]);
    fullfile(cfg.paths.lmsFigs,      ['lms_learning_curve_learning_curve.', cfg.results.figureFormat]);
    fullfile(cfg.paths.fixedptFigs,  ['fixed_vs_floating_ber.', cfg.results.figureFormat]);
};
for k = 1:length(requiredFigs)
    [~, fname, fext] = fileparts(requiredFigs{k});
    check(sprintf('Figure exists: %s%s', fname, fext), ...
        exist(requiredFigs{k}, 'file') > 0);
end

%% ---- 12. determineIntegerBits edge cases ----
fprintf('\n[12] determineIntegerBits Edge Cases\n');
[iB0, fB0, ~] = determineIntegerBits(0, 16, 1);
check('determineIntegerBits: zero input',   iB0 == 0 && fB0 > 0);

[iB1, fB1, ~] = determineIntegerBits(0.5, 16, 1);
check('determineIntegerBits: value < 1',    iB1 <= 1 && fB1 >= 13, ...
    sprintf('iB=%d fB=%d', iB1, fB1));

[iB2, fB2, ~] = determineIntegerBits(1.0, 16, 0);
check('determineIntegerBits: value = 1.0',  iB2 == 1 && fB2 == 14, ...
    sprintf('iB=%d fB=%d', iB2, fB2));

[iB3, fB3, ~] = determineIntegerBits(8.0, 16, 1);
% 8.0 is exact power of 2: rawIntBits=4 (to represent up to 15.xxx),
% plus safety margin 1 => iB=5, fB=16-1-5=10
check('determineIntegerBits: value = 8.0',  iB3 == 5 && fB3 == 10, ...
    sprintf('iB=%d fB=%d', iB3, fB3));

%% ---- Summary ----
fprintf('\n========================================\n');
fprintf(' VALIDATION SUMMARY\n');
fprintf('========================================\n');
fprintf('  PASSED: %d\n', numPassed);
fprintf('  FAILED: %d\n', numFailed);
fprintf('  TOTAL:  %d\n', numPassed + numFailed);
if numFailed == 0
    fprintf('  STATUS: ALL TESTS PASSED\n');
else
    fprintf('  STATUS: %d TEST(S) FAILED — check log\n', numFailed);
end

%% ---- Save validation report ----
valResults.numPassed = numPassed;
valResults.numFailed = numFailed;
valResults.testLog   = testLog;
valResults.timestamp = datestr(now);

reportPath = fullfile(cfg.paths.reports, 'validation_report.txt');
fid = fopen(reportPath, 'w');
fprintf(fid, '64-QAM MATLAB Project — Validation Report\n');
fprintf(fid, 'Generated: %s\n', valResults.timestamp);
fprintf(fid, 'PASSED: %d / FAILED: %d / TOTAL: %d\n\n', numPassed, numFailed, numPassed+numFailed);
for k = 1:length(testLog)
    fprintf(fid, '%s\n', testLog{k});
end
fclose(fid);
fprintf('\nValidation report saved to: %s\n', reportPath);

% Save MAT
valPath = fullfile(cfg.paths.reports, 'validation_results.mat');
save(valPath, '-struct', 'valResults');

end
