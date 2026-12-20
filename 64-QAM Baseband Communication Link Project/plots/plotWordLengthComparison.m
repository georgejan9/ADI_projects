function plotWordLengthComparison(SNRdB, berFP, evmFP, mseFP, wordLens, ...
                                   berFL, evmFL, mseFL, savePath, cfg)
% plotWordLengthComparison - Compare fixed-point vs floating-point performance
%
% INPUTS:
%   SNRdB    - SNR axis (dB vector)
%   berFP    - BER matrix: each row = one fixed-point config (numWL x numSNR)
%   evmFP    - EVM matrix: each row = one fixed-point config
%   mseFP    - MSE matrix: each row = one fixed-point config
%   wordLens - Vector of word lengths (e.g., [16, 12, 8])
%   berFL    - Floating-point BER (1 x numSNR)
%   evmFL    - Floating-point EVM (1 x numSNR)
%   mseFL    - Floating-point MSE (1 x numSNR)
%   savePath - Full path (without extension)
%   cfg      - Configuration structure

if nargin < 10, cfg = []; end

numWL  = length(wordLens);
colors = lines(numWL + 1);

%% BER comparison
fig1 = figure('Visible', 'off');
hold on;
berFL_plot = berFL;
berFL_plot(berFL_plot == 0) = 1e-7;
semilogy(SNRdB, berFL_plot, 'k-o', 'LineWidth', 2, 'MarkerSize', 7, ...
    'DisplayName', 'Floating-Point');
for k = 1:numWL
    ber_k = berFP(k,:);
    ber_k(ber_k == 0) = 1e-7;
    semilogy(SNRdB, ber_k, '-s', 'Color', colors(k,:), 'LineWidth', 1.5, ...
        'MarkerSize', 6, 'DisplayName', sprintf('%d-bit Fixed', wordLens(k)));
end
grid on; box on;
xlabel('E_b/N_0 (dB)', 'FontSize', 11);
ylabel('BER', 'FontSize', 11);
title('Fixed-Point vs Floating-Point BER', 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'southwest', 'FontSize', 10);
ylim([1e-6, 1]);
hold off;
if ~isempty(savePath)
    saveFigureAuto(fig1, [savePath, '_ber'], cfg);
else
    close(fig1);
end

%% EVM comparison
fig2 = figure('Visible', 'off');
hold on;
semilogy(SNRdB, evmFL, 'k-o', 'LineWidth', 2, 'MarkerSize', 7, ...
    'DisplayName', 'Floating-Point');
for k = 1:numWL
    semilogy(SNRdB, evmFP(k,:), '-s', 'Color', colors(k,:), 'LineWidth', 1.5, ...
        'MarkerSize', 6, 'DisplayName', sprintf('%d-bit Fixed', wordLens(k)));
end
grid on; box on;
xlabel('E_b/N_0 (dB)', 'FontSize', 11);
ylabel('EVM RMS (%)', 'FontSize', 11);
title('Fixed-Point vs Floating-Point EVM', 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'northeast', 'FontSize', 10);
hold off;
if ~isempty(savePath)
    saveFigureAuto(fig2, [savePath, '_evm'], cfg);
else
    close(fig2);
end

%% MSE comparison
fig3 = figure('Visible', 'off');
hold on;
semilogy(SNRdB, mseFL, 'k-o', 'LineWidth', 2, 'MarkerSize', 7, ...
    'DisplayName', 'Floating-Point');
for k = 1:numWL
    semilogy(SNRdB, mseFP(k,:), '-s', 'Color', colors(k,:), 'LineWidth', 1.5, ...
        'MarkerSize', 6, 'DisplayName', sprintf('%d-bit Fixed', wordLens(k)));
end
grid on; box on;
xlabel('E_b/N_0 (dB)', 'FontSize', 11);
ylabel('MSE', 'FontSize', 11);
title('Fixed-Point vs Floating-Point MSE', 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'northeast', 'FontSize', 10);
hold off;
if ~isempty(savePath)
    saveFigureAuto(fig3, [savePath, '_mse'], cfg);
else
    close(fig3);
end

end
