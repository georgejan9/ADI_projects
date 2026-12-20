%SDF_FFT16_TESTBENCH  Monte Carlo verification of sdf_fft16_core against MATLAB fft().
%
%   Runs the SDF FFT-16 pipeline model (Double, Single, and, if
%   Fixed-Point Designer is installed, Fixed-Point) against MATLAB's
%   built-in fft() over nSeeds independent random test vectors, and
%   reports/plots SQNR (dB) per seed for each data type — same Monte
%   Carlo pattern used for the FIR filter testbench (test_fir_trans.m).
%
%   Additionally, for each seed, the fixed-point input vector x and its
%   corresponding output vector yFixed are appended to a text file
%   (FXPT_IO_FILE below) via the local function export_fft_vectors_txt.

clear; clc; close all;

% DESIGN PARAMETERS
N       = 16;
nSeeds  = 100;

% OUTPUT FILE FOR FIXED-POINT I/O DUMP
FXPT_IO_FILE = 'sdf_fft16_fixed_io.txt';

% CHECK FIXED-POINT AVAILABILITY
haveFixedPoint = license('test', 'fixed_point_toolbox') && ~isempty(ver('fixedpoint'));

for seed = 1 : nSeeds
    rng(seed);

    % TEST INPUTS
    x = randn(1, N) + 1i * randn(1, N);

    % REFERENCE
    yExpected = fft(x, N);
    sigPower  = sum(abs(yExpected).^2);

    % MEX GENERATION (first iteration only, fixed-point path only) — the
    % per-signal fraction lengths in sdf_fft16_types.m were already
    % pinned from a prior showInstrumentationResults(...,'-proposeFL',
    % ...) run, so there's nothing left to instrument here. A plain
    % codegen MEX is enough, and it's the only slow (fi-based) path, so
    % it's the only one worth accelerating.
    if seed == 1 && haveFixedPoint
        codegen('sdf_fft16_core', '-args', {x, coder.Constant('fixed')}, ...
                '-o', 'sdf_fft16_core_fixed_mex');
    end

    % SDF FFT-16 ALGORITHM (Double)
    yDouble = sdf_fft16_core(x, 'double');

    % SDF FFT-16 ALGORITHM (Single)
    ySingle = sdf_fft16_core(x, 'single');

    % SDF FFT-16 ALGORITHM (Fixed-Point) — compiled MEX
    if haveFixedPoint
        yFixed = sdf_fft16_core_fixed_mex(x, 'fixed');

        % Dump this trial's input/output vectors to the text file
        export_fft_vectors_txt(FXPT_IO_FILE, seed, x, yFixed);
    end

    % VERIFY RESULTS
    errDouble = yDouble - yExpected;
    errSingle = ySingle - yExpected;
    SQNR_double(seed) = 10*log10(sigPower / sum(abs(errDouble).^2));
    SQNR_single(seed) = 10*log10(sigPower / sum(abs(errSingle).^2));
    if haveFixedPoint
        errFixed         = yFixed - yExpected;
        SQNR_fixed(seed) = 10*log10(sigPower / sum(abs(errFixed).^2));
    end
end

% REPORT
fprintf('--- SDF FFT-16 Monte Carlo (%d seeds) ---\n', nSeeds);
fprintf('Double : mean SQNR = %.2f dB, worst-case SQNR = %.2f dB\n', ...
        mean(SQNR_double), min(SQNR_double));
fprintf('Single : mean SQNR = %.2f dB, worst-case SQNR = %.2f dB\n', ...
        mean(SQNR_single), min(SQNR_single));
if haveFixedPoint
    fprintf('FxPt   : mean SQNR = %.2f dB, worst-case SQNR = %.2f dB\n', ...
            mean(SQNR_fixed), min(SQNR_fixed));
    fprintf('         input/output vectors written to %s\n', FXPT_IO_FILE);
    FXPT_SQNR_TARGET_DB = 50;
    if min(SQNR_fixed) >= FXPT_SQNR_TARGET_DB
        fprintf('         meets %d dB target (worst-case %.2f dB)\n', ...
                FXPT_SQNR_TARGET_DB, min(SQNR_fixed));
    else
        warning('Fixed-point worst-case SQNR %.2f dB is below the %d dB target.', ...
                min(SQNR_fixed), FXPT_SQNR_TARGET_DB);
    end
else
    warning('Fixed-Point Designer not detected — skipping fixed-point run.');
end

% PLOT
figure('Name', 'SDF FFT-16 Monte Carlo — SQNR per seed', 'Position', [100 100 1200 350]);
subplot(1, 3, 1); plot(1 : nSeeds, SQNR_double, 'LineWidth', 2); grid on;
xlabel('Seed', 'FontSize', 14); ylabel('SQNR (dB)', 'FontSize', 14); title('Double');
subplot(1, 3, 2); plot(1 : nSeeds, SQNR_single, 'LineWidth', 2); grid on;
xlabel('Seed', 'FontSize', 14); ylabel('SQNR (dB)', 'FontSize', 14); title('Single');
subplot(1, 3, 3);
if haveFixedPoint
    plot(1 : nSeeds, SQNR_fixed, 'LineWidth', 2); grid on;
    title('FxPt');
else
    text(0.5, 0.5, 'Fixed-Point Designer not available', 'HorizontalAlignment', 'center');
    axis off; title('FxPt (skipped)');
end
xlabel('Seed', 'FontSize', 14); ylabel('SQNR (dB)', 'FontSize', 14);


%% ------------------------------------------------------------------
function export_fft_vectors_txt(filename, seed, x, yFixed)
%EXPORT_FFT_VECTORS_TXT  Append one trial's input/output vectors to a text file.
%   export_fft_vectors_txt(FILENAME, SEED, X, YFIXED) writes, for each of
%   the N samples in this Monte Carlo trial, the sample index, the input
%   X(k) (real & imaginary parts), and the corresponding fixed-point FFT
%   output YFIXED(k) (real & imaginary parts). The file is created (with
%   a header) on the first call (SEED == 1) and appended to on every
%   subsequent call, so all seeds accumulate in a single file.

    N = numel(x);

    if numel(yFixed) ~= N
        error('export_fft_vectors_txt:sizeMismatch', ...
              'x and yFixed must have the same number of elements.');
    end

    if seed == 1
        fid = fopen(filename, 'w');   % fresh file for the first trial
    else
        fid = fopen(filename, 'a');   % append for subsequent trials
    end

    if fid == -1
        error('export_fft_vectors_txt:fopen', ...
              'Could not open "%s" for writing.', filename);
    end

    cleanupObj = onCleanup(@() fclose(fid)); %#ok<NASGU> % guarantees fclose even on error

    if seed == 1
        fprintf(fid, '%6s %6s %16s %16s %16s %16s\n', ...
                'seed', 'k', 'x_real', 'x_imag', 'yFixed_real', 'yFixed_imag');
    end

    for k = 1 : N
        fprintf(fid, '%6d %6d %16.8e %16.8e %16.8e %16.8e\n', ...
                seed, k - 1, real(x(k)), imag(x(k)), real(yFixed(k)), imag(yFixed(k)));
    end
end