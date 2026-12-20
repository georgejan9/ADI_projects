function report = generateIntegerPartReport(v2results, cfg)
% generateIntegerPartReport - Automatically compute and save integer-part/range report
%
% Collects signal ranges from Version 2 floating-point simulation,
% computes required integer bits for each word-length configuration,
% and saves CSV + MAT reports automatically.
%
% INPUTS:
%   v2results - Results from main_version2 (contains fp_ranges field)
%   cfg       - Configuration structure
%
% OUTPUT:
%   report    - Structure containing the full range/integer-part analysis

fprintf('\n========================================\n');
fprintf(' RANGE ANALYSIS & INTEGER-PART REPORT  \n');
fprintf('========================================\n');

%% ---- Collect ranges from simulation data ----
fp = v2results.fp_ranges;

ranges = collectRanges( ...
    fp.rxSignal, ...
    fp.w_eq, ...
    fp.eqOutput, ...
    fp.txSymbols, ...
    fp.eqOutput, ...
    fp.errorSignal, ...
    fp.updateTerm );

%% ---- Also add combined channel output (before noise) for completeness ----
% Use the equalizer output as proxy for channel output info

%% ---- Build report table ----
signalNames = fieldnames(ranges);
numSignals  = length(signalNames);

% Word lengths to analyze
wordLens = cfg.fixedPoint.wordLengths;
safetyMargin = 1;

% Preallocate table columns
sigNameCol      = cell(numSignals, 1);
minValCol       = zeros(numSignals, 1);
maxValCol       = zeros(numSignals, 1);
maxAbsCol       = zeros(numSignals, 1);
rmsValCol       = zeros(numSignals, 1);
rawIntBitsCol   = zeros(numSignals, 1);
safetyCol       = zeros(numSignals, 1);
recIntBitsCol   = zeros(numSignals, 1);
ovfRiskCol      = cell(numSignals, 1);

% Per word-length columns
fracBitsAll = zeros(numSignals, length(wordLens));
totalBitsAll = zeros(numSignals, length(wordLens));

for i = 1:numSignals
    sname = signalNames{i};
    r = ranges.(sname);
    
    sigNameCol{i}  = sname;
    minValCol(i)   = r.minVal;
    maxValCol(i)   = r.maxVal;
    maxAbsCol(i)   = r.maxAbs;
    rmsValCol(i)   = r.rmsVal;
    
    % Raw integer bits (no safety margin)
    [rawInt, ~, ~] = determineIntegerBits(r.maxAbs, 16, 0);
    rawIntBitsCol(i) = rawInt;
    safetyCol(i)     = safetyMargin;
    
    % Recommended integer bits (with safety margin)
    [recInt, ~, ~] = determineIntegerBits(r.maxAbs, 16, safetyMargin);
    recIntBitsCol(i) = recInt;
    
    % Overflow risk assessment
    if r.maxAbs > 10
        ovfRiskCol{i} = 'HIGH';
    elseif r.maxAbs > 2
        ovfRiskCol{i} = 'MEDIUM';
    else
        ovfRiskCol{i} = 'LOW';
    end
    
    % Per word-length analysis
    for wIdx = 1:length(wordLens)
        wl = wordLens(wIdx);
        [iB, fB, tB] = determineIntegerBits(r.maxAbs, wl, safetyMargin);
        fracBitsAll(i, wIdx)  = fB;
        totalBitsAll(i, wIdx) = tB;
    end
    
    fprintf('  %-30s | maxAbs=%8.4f | intBits=%2d | fracBits(16b)=%2d\n', ...
        sname, r.maxAbs, recIntBitsCol(i), fracBitsAll(i,1));
end

%% ---- Build table for CSV export ----
varNames = {'Signal_Name', 'Minimum_Value', 'Maximum_Value', ...
            'Maximum_Absolute_Value', 'RMS_Value', ...
            'Integer_Bits_Required', 'Sign_Bit', 'Safety_Margin_Bits', ...
            'Recommended_Integer_Bits', 'Overflow_Risk'};

% Add per-word-length columns
for wIdx = 1:length(wordLens)
    wl = wordLens(wIdx);
    varNames{end+1} = sprintf('Candidate_WordLen_%dbit', wl);
    varNames{end+1} = sprintf('Recommended_FracBits_%dbit', wl);
end

% Build data columns
T = table(sigNameCol, minValCol, maxValCol, maxAbsCol, rmsValCol, ...
    rawIntBitsCol, ones(numSignals,1), safetyCol, recIntBitsCol, ovfRiskCol, ...
    'VariableNames', {'Signal_Name','Minimum_Value','Maximum_Value', ...
    'Maximum_Absolute_Value','RMS_Value','Integer_Bits_Required','Sign_Bit', ...
    'Safety_Margin_Bits','Recommended_Integer_Bits','Overflow_Risk'});

% Add word-length columns
for wIdx = 1:length(wordLens)
    wl = wordLens(wIdx);
    T.(sprintf('Candidate_WordLen_%dbit', wl)) = repmat(wl, numSignals, 1);
    T.(sprintf('Recommended_FracBits_%dbit', wl)) = fracBitsAll(:, wIdx);
end

%% ---- Save CSV ----
csvPath = fullfile(cfg.paths.reports, 'integer_part_report.csv');
if ~exist(cfg.paths.reports, 'dir'), mkdir(cfg.paths.reports); end
writetable(T, csvPath);
fprintf('\nInteger-part report (CSV) saved to: %s\n', csvPath);

%% ---- Save MAT ----
report.table       = T;
report.ranges      = ranges;
report.wordLens    = wordLens;
report.safetyMargin = safetyMargin;
report.fracBitsAll  = fracBitsAll;
report.signalNames  = signalNames;
report.recIntBits   = recIntBitsCol;
report.maxAbsVals   = maxAbsCol;

matPath = fullfile(cfg.paths.reports, 'integer_part_report.mat');
save(matPath, '-struct', 'report');
fprintf('Integer-part report (MAT) saved to: %s\n', matPath);

%% ---- Save TXT summary ----
txtPath = fullfile(cfg.paths.reports, 'integer_part_report.txt');
fid = fopen(txtPath, 'w');
fprintf(fid, '64-QAM MATLAB Project — Integer-Part / Range Analysis Report\n');
fprintf(fid, 'Generated: %s\n\n', datestr(now));
fprintf(fid, '%-32s %8s %8s %8s %8s %10s\n', ...
    'Signal', 'minVal', 'maxVal', 'maxAbs', 'intBits', 'OvfRisk');
fprintf(fid, '%s\n', repmat('-', 1, 80));
for i = 1:numSignals
    fprintf(fid, '%-32s %8.4f %8.4f %8.4f %8d %10s\n', ...
        sigNameCol{i}, minValCol(i), maxValCol(i), maxAbsCol(i), ...
        recIntBitsCol(i), ovfRiskCol{i});
end
fprintf(fid, '\nWord-Length Recommendations:\n');
for wIdx = 1:length(wordLens)
    fprintf(fid, '\n  %d-bit format:\n', wordLens(wIdx));
    for i = 1:numSignals
        fprintf(fid, '    %-30s  intBits=%d, fracBits=%d\n', ...
            sigNameCol{i}, recIntBitsCol(i), fracBitsAll(i,wIdx));
    end
end
fclose(fid);
fprintf('Integer-part report (TXT) saved to: %s\n', txtPath);

fprintf('\nRange analysis complete. %d signals analyzed.\n', numSignals);
end
