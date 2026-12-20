function plotBERSER(SNRdB, berMatrix, serMatrix, legendLabels, titleStr, savePath, cfg, berTheory)
% plotBERSER - Plot BER and SER vs SNR curves
%
% INPUTS:
%   SNRdB        - SNR axis vector (dB)
%   berMatrix    - BER matrix, each row is one curve (numCurves x numSNR)
%   serMatrix    - SER matrix, each row is one curve (numCurves x numSNR)
%                  Set to [] to skip SER plot
%   legendLabels - Cell array of legend labels for each row
%   titleStr     - Base title string
%   savePath     - Full path (without extension) to save the figure
%   cfg          - Configuration structure
%   berTheory    - Theoretical BER curve (optional; same size as SNRdB)

if nargin < 7, cfg = []; end
if nargin < 8, berTheory = []; end

numCurves = size(berMatrix, 1);
colors = lines(numCurves + 1);

%% --- BER Plot ---
fig1 = figure('Visible', 'off');
hold on;
for k = 1:numCurves
    ber_k = berMatrix(k,:);
    % Replace zero BER with small value for log plot
    ber_k(ber_k == 0) = 1e-7;
    semilogy(SNRdB, ber_k, '-o', 'Color', colors(k,:), ...
        'LineWidth', 1.5, 'MarkerSize', 6, 'DisplayName', legendLabels{k});
end
if ~isempty(berTheory)
    berTheory(berTheory == 0) = 1e-7;
    semilogy(SNRdB, berTheory, 'k--', 'LineWidth', 1.5, 'DisplayName', 'Theoretical');
end
grid on; box on;
xlabel('E_b/N_0 (dB)', 'FontSize', 11);
ylabel('Bit Error Rate (BER)', 'FontSize', 11);
title([titleStr, ' — BER vs SNR'], 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'southwest', 'FontSize', 10);
ylim([1e-6, 1]);
xlim([SNRdB(1), SNRdB(end)]);
hold off;

if ~isempty(savePath)
    saveFigureAuto(fig1, [savePath, '_ber'], cfg);
else
    close(fig1);
end

%% --- SER Plot ---
if ~isempty(serMatrix)
    fig2 = figure('Visible', 'off');
    hold on;
    for k = 1:size(serMatrix, 1)
        ser_k = serMatrix(k,:);
        ser_k(ser_k == 0) = 1e-7;
        semilogy(SNRdB, ser_k, '-s', 'Color', colors(k,:), ...
            'LineWidth', 1.5, 'MarkerSize', 6, 'DisplayName', legendLabels{k});
    end
    grid on; box on;
    xlabel('E_b/N_0 (dB)', 'FontSize', 11);
    ylabel('Symbol Error Rate (SER)', 'FontSize', 11);
    title([titleStr, ' — SER vs SNR'], 'FontSize', 12, 'FontWeight', 'bold');
    legend('Location', 'southwest', 'FontSize', 10);
    ylim([1e-6, 1]);
    xlim([SNRdB(1), SNRdB(end)]);
    hold off;
    
    if ~isempty(savePath)
        saveFigureAuto(fig2, [savePath, '_ser'], cfg);
    else
        close(fig2);
    end
end

end
