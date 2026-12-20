function plotEVM(SNRdB, evmMatrix, legendLabels, titleStr, savePath, cfg)
% plotEVM - Plot EVM vs SNR
%
% INPUTS:
%   SNRdB        - SNR axis vector (dB)
%   evmMatrix    - EVM matrix (percent RMS), each row = one curve (numCurves x numSNR)
%   legendLabels - Cell array of legend strings
%   titleStr     - Title string
%   savePath     - Full path (without extension)
%   cfg          - Configuration structure

if nargin < 6, cfg = []; end

numCurves = size(evmMatrix, 1);
colors = lines(numCurves);

fig = figure('Visible', 'off');
hold on;
for k = 1:numCurves
    semilogy(SNRdB, evmMatrix(k,:), '-^', 'Color', colors(k,:), ...
        'LineWidth', 1.5, 'MarkerSize', 6, 'DisplayName', legendLabels{k});
end
grid on; box on;
xlabel('E_b/N_0 (dB)', 'FontSize', 11);
ylabel('EVM RMS (%)', 'FontSize', 11);
title([titleStr, ' — EVM vs SNR'], 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'northeast', 'FontSize', 10);
xlim([SNRdB(1), SNRdB(end)]);
hold off;

if ~isempty(savePath)
    saveFigureAuto(fig, savePath, cfg);
else
    close(fig);
end

end
