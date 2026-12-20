function cfg = config()
% config.m - Central configuration for 64-QAM MATLAB Communication Link Project
% All parameters in one place. Do NOT scatter magic numbers in other files.

%% ---- Modulation ----
cfg.M            = 64;                    % Modulation order
cfg.bitsPerSymbol = log2(cfg.M);          % = 6
cfg.randomSeed   = 42;                    % Fixed seed for reproducibility

%% ---- Data length ----
% Must be multiple of bitsPerSymbol for clean symbol count
% At least 100,000 bits per BER point
cfg.numBits      = 120000;               % Information bits per simulation run

%% ---- SNR settings ----
cfg.SNRdB        = 10:2:30;              % SNR sweep (dB), 10 to 30 dB per PDF

%% ---- Channel settings ----
% Static dispersive FIR channel from PDF: h = [1, 0.45, 0.2] normalized to unit energy
cfg.channel.coeffs = [1, 0.45, 0.2];    % Channel taps (before normalization)
cfg.channelNormalization = true;          % Normalize to unit energy

%% ---- Fixed linear equalizer (Version 1) ----
cfg.equalizer.type   = 'LS';            % 'ZF', 'LS', or 'MMSE'
cfg.equalizer.length = 11;              % Number of equalizer taps
cfg.equalizer.delay  = 3;              % Decision delay (samples)
cfg.equalizer.mmseNoisePower = [];      % Auto: 1/SNR at current SNR point

%% ---- LMS adaptive equalizer (Version 2) ----
cfg.lms.mu            = 0.01;           % Step size (nominal)
cfg.lms.numTaps       = 11;             % Number of LMS taps
cfg.lms.trainingLength = 2000;          % Training sequence length (symbols)
cfg.lms.mode          = 'training';     % 'training' or 'decision_directed'

% Step size sweep values for parameter study
cfg.lms.muSweep        = [0.001, 0.005, 0.01, 0.02, 0.05];
% Tap length sweep values
cfg.lms.tapSweep       = [5, 7, 11, 15, 21];

% Channel variation parameters (Version 2)
cfg.lms.varChannelCoeffs = [1, -0.3, 0.1, 0.2];  % Changed channel after convergence
cfg.lms.varSwitchSymbol  = 5000;        % Symbol index at which channel changes

%% ---- Fixed-point settings ----
cfg.fixedPoint.wordLengths     = [16, 12, 8];     % Word length configurations
% Fraction lengths will be determined automatically from range analysis
% These are starting/fallback values; auto-calculation overrides if range data available
cfg.fixedPoint.fractionLengths = [11, 8, 5];      % Default fraction bits
cfg.fixedPoint.rounding        = 'round';          % 'floor', 'ceil', 'round', 'convergent'
cfg.fixedPoint.overflowMode    = 'saturate';       % 'saturate' or 'wrap'

%% ---- Results / output ----
cfg.results.saveResults   = true;
cfg.results.saveFigures   = true;
cfg.results.figureFormat  = 'png';       % 'png', 'eps', 'pdf'
cfg.results.saveFIG       = false;       % Also save .fig files

%% ---- Derived / computed fields ----
% Channel after normalization
h_raw = cfg.channel.coeffs;
h_norm = h_raw / norm(h_raw);
cfg.channel.coeffsNorm = h_norm;        % Unit-energy channel
cfg.channel.length     = length(h_norm);

%% ---- Paths ----
cfg.paths.version1Figs  = fullfile('results','figures','version1');
cfg.paths.version2Figs  = fullfile('results','figures','version2');
cfg.paths.fixedptFigs   = fullfile('results','figures','fixedpoint');
cfg.paths.lmsFigs       = fullfile('results','figures','lms');
cfg.paths.version1Data  = fullfile('results','data','version1');
cfg.paths.version2Data  = fullfile('results','data','version2');
cfg.paths.fixedptData   = fullfile('results','data','fixedpoint');
cfg.paths.reports       = fullfile('results','reports');

end
