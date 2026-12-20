function plotLMSCurves(mse_curve, tapHistory, trainLen, mu, titleStr, savePath, cfg)
% plotLMSCurves - Plot LMS learning curve and tap trajectories
%
% INPUTS:
%   mse_curve   - MSE vs iteration vector
%   tapHistory  - Tap trajectories (numTaps x numIter)
%   trainLen    - Length of training phase (iterations)
%   mu          - LMS step size (for title)
%   titleStr    - Base title string
%   savePath    - Full path (without extension)
%   cfg         - Configuration structure

if nargin < 7, cfg = []; end

numIter = length(mse_curve);
iterAxis = 1:numIter;

%% Learning curve (MSE vs iteration)
fig1 = figure('Visible', 'off');
semilogy(iterAxis, mse_curve, 'b-', 'LineWidth', 1.5);
hold on;
if trainLen > 0 && trainLen < numIter
    xline(trainLen, 'r--', 'LineWidth', 1.5, 'Label', 'Training → DD', ...
          'LabelVerticalAlignment', 'middle', 'FontSize', 10);
end
grid on; box on;
xlabel('Symbol Index', 'FontSize', 11);
ylabel('MSE (running average)', 'FontSize', 11);
title(sprintf('%s — LMS Learning Curve (\\mu=%.4f)', titleStr, mu), ...
      'FontSize', 12, 'FontWeight', 'bold');
legend('MSE', 'Location', 'northeast');
xlim([1, numIter]);
hold off;

if ~isempty(savePath)
    saveFigureAuto(fig1, [savePath, '_learning_curve'], cfg);
else
    close(fig1);
end

%% Tap trajectories (select up to 4 taps to plot)
if ~isempty(tapHistory) && size(tapHistory, 1) > 0
    numTaps = size(tapHistory, 1);
    tapsToPlot = unique(round(linspace(1, numTaps, min(4, numTaps))));
    
    fig2 = figure('Visible', 'off');
    colors = lines(length(tapsToPlot));
    hold on;
    for k = 1:length(tapsToPlot)
        tap_idx = tapsToPlot(k);
        plot(iterAxis, real(tapHistory(tap_idx, :)), '-', 'Color', colors(k,:), ...
            'LineWidth', 1.2, 'DisplayName', sprintf('Tap %d (Real)', tap_idx));
    end
    if trainLen > 0 && trainLen < numIter
        xline(trainLen, 'k--', 'LineWidth', 1.5, 'Label', 'Training → DD', ...
              'FontSize', 10);
    end
    grid on; box on;
    xlabel('Symbol Index', 'FontSize', 11);
    ylabel('Tap Coefficient (Real Part)', 'FontSize', 11);
    title(sprintf('%s — LMS Tap Trajectories (\\mu=%.4f)', titleStr, mu), ...
          'FontSize', 12, 'FontWeight', 'bold');
    legend('Location', 'northeast', 'FontSize', 9);
    xlim([1, numIter]);
    hold off;
    
    if ~isempty(savePath)
        saveFigureAuto(fig2, [savePath, '_tap_trajectories'], cfg);
    else
        close(fig2);
    end
end

end
