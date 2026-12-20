% run_all.m - Master script: runs the complete 64-QAM MATLAB project
%
% Executes (in order):
%   1. Load configuration
%   2. Create output directories
%   3. Run Version 1 (floating-point link + fixed equalizer)
%   4. Run Version 2 (LMS adaptive equalizer + studies)
%   5. Generate integer-part / range analysis report
%   6. Run fixed-point simulations (16/12/8-bit)
%   7. Run automated validation
%   8. Print final summary
%
% Usage (from MATLAB command window):
%   >> cd('<project_root>')
%   >> run_all
%
% All results, figures, and reports are saved automatically.
% No manual saving or calculation required.

clear; clc; close all;

fprintf('============================================================\n');
fprintf('  64-QAM MATLAB COMMUNICATION LINK PROJECT\n');
fprintf('  ADI System/Digital Intern Project\n');
fprintf('  Run started: %s\n', datestr(now));
fprintf('============================================================\n\n');

%% ---- Add project paths ----
projectRoot = fileparts(mfilename('fullpath'));
addpath(genpath(projectRoot));

%% ---- Phase 1: Load configuration ----
fprintf('[Phase 1] Loading configuration...\n');
cfg = config();
rng(cfg.randomSeed);    % Set global random seed
fprintf('  M = %d, bitsPerSymbol = %d, randomSeed = %d\n', ...
    cfg.M, cfg.bitsPerSymbol, cfg.randomSeed);
fprintf('  Channel: h_raw = [%s]\n', num2str(cfg.channel.coeffs, '%.2f '));
fprintf('  Channel: h_norm = [%s] (energy=%.6f)\n', ...
    num2str(cfg.channel.coeffsNorm, '%.4f '), norm(cfg.channel.coeffsNorm)^2);
fprintf('  SNR range: %d to %d dB\n', cfg.SNRdB(1), cfg.SNRdB(end));

%% ---- Phase 2: Create output directories ----
fprintf('\n[Phase 2] Creating output directories...\n');
dirs = {
    cfg.paths.version1Figs
    cfg.paths.version2Figs
    cfg.paths.fixedptFigs
    cfg.paths.lmsFigs
    cfg.paths.version1Data
    cfg.paths.version2Data
    cfg.paths.fixedptData
    cfg.paths.reports
};
for k = 1:length(dirs)
    if ~exist(dirs{k}, 'dir')
        mkdir(dirs{k});
        fprintf('  Created: %s\n', dirs{k});
    end
end
fprintf('  All output directories ready.\n');

%% ---- Phase 3: Run Version 1 ----
fprintf('\n[Phase 3] Running Version 1...\n');
tic;
v1results = main_version1(cfg);
t1 = toc;
fprintf('[Phase 3] Version 1 complete in %.1f seconds.\n', t1);

%% ---- Phase 4: Run Version 2 ----
fprintf('\n[Phase 4] Running Version 2...\n');
tic;
v2results = main_version2(cfg, v1results);
t2 = toc;
fprintf('[Phase 4] Version 2 complete in %.1f seconds.\n', t2);

%% ---- Phase 5: Integer-part / range analysis report ----
fprintf('\n[Phase 5] Generating integer-part range analysis report...\n');
tic;
rangeReport = generateIntegerPartReport(v2results, cfg);
t5 = toc;
fprintf('[Phase 5] Report complete in %.1f seconds.\n', t5);

%% ---- Phase 6: Fixed-point simulations ----
fprintf('\n[Phase 6] Running fixed-point simulations (%s)...\n', ...
    num2str(cfg.fixedPoint.wordLengths, '%d-bit '));
tic;
fpResults = runFixedPointSims(cfg, v2results, rangeReport);
t6 = toc;
fprintf('[Phase 6] Fixed-point sims complete in %.1f seconds.\n', t6);

%% ---- Phase 7: Automated validation ----
fprintf('\n[Phase 7] Running automated validation...\n');
tic;
valResults = runValidation(cfg, v1results, v2results, fpResults);
t7 = toc;
fprintf('[Phase 7] Validation complete in %.1f seconds.\n', t7);

%% ---- Phase 8: Final summary ----
fprintf('\n============================================================\n');
fprintf('  FINAL SUMMARY\n');
fprintf('============================================================\n');
fprintf('  Run completed: %s\n', datestr(now));
fprintf('  Total runtime: %.1f seconds\n', t1+t2+t5+t6+t7);
fprintf('\n  Version 1 Results (at SNR=20dB):\n');
snr20idx = find(cfg.SNRdB == 20, 1);
if ~isempty(snr20idx)
    fprintf('    BER (AWGN only):         %.2e\n', v1results.ber_awgn(snr20idx));
    fprintf('    BER (no equalizer):      %.2e\n', v1results.ber_noeq(snr20idx));
    fprintf('    BER (with %s EQ):    %.2e\n', cfg.equalizer.type, v1results.ber_eq(snr20idx));
    fprintf('    EVM (with EQ):           %.2f%%\n', v1results.evm_eq(snr20idx));
    fprintf('\n  Version 2 Results (LMS, SNR=20dB):\n');
    fprintf('    BER (LMS adaptive):      %.2e\n', v2results.ber_lms(snr20idx));
    fprintf('    EVM (LMS adaptive):      %.2f%%\n', v2results.evm_lms(snr20idx));
    fprintf('\n  Fixed-Point Results (SNR=20dB):\n');
    for wIdx = 1:length(cfg.fixedPoint.wordLengths)
        fprintf('    BER (%d-bit):            %.2e  (Ovf=%d, Sat=%d)\n', ...
            cfg.fixedPoint.wordLengths(wIdx), ...
            fpResults.ber_fp(wIdx, snr20idx), ...
            fpResults.ovf_fp(wIdx, snr20idx), ...
            fpResults.sat_fp(wIdx, snr20idx));
    end
end
fprintf('\n  Validation: %d PASSED / %d FAILED\n', ...
    valResults.numPassed, valResults.numFailed);
fprintf('\n  Output files:\n');
fprintf('    Figures (V1):     %s\n', cfg.paths.version1Figs);
fprintf('    Figures (V2):     %s\n', cfg.paths.version2Figs);
fprintf('    Figures (FP):     %s\n', cfg.paths.fixedptFigs);
fprintf('    Figures (LMS):    %s\n', cfg.paths.lmsFigs);
fprintf('    Data (V1):        %s\n', cfg.paths.version1Data);
fprintf('    Data (V2):        %s\n', cfg.paths.version2Data);
fprintf('    Data (FP):        %s\n', cfg.paths.fixedptData);
fprintf('    Reports:          %s\n', cfg.paths.reports);
fprintf('\n  Key report files:\n');
fprintf('    integer_part_report.csv\n');
fprintf('    integer_part_report.mat\n');
fprintf('    integer_part_report.txt\n');
fprintf('    validation_report.txt\n');
fprintf('============================================================\n');
