function plotConstellation(symbols, titleStr, savePath, cfg)
% plotConstellation - Plot QAM constellation diagram
%
% INPUTS:
%   symbols   - Complex symbol vector to plot
%   titleStr  - Plot title string
%   savePath  - Full path (without extension) to save the figure
%   cfg       - Configuration structure (for saveFigureAuto)

if nargin < 4, cfg = []; end

fig = figure('Visible', 'off');
plot(real(symbols), imag(symbols), '.', 'MarkerSize', 3, 'Color', [0.2 0.4 0.8]);
axis equal;
grid on;
xlabel('In-Phase (I)', 'FontSize', 11);
ylabel('Quadrature (Q)', 'FontSize', 11);
title(titleStr, 'FontSize', 12, 'FontWeight', 'bold');

% Add crosshair at origin
hold on;
ax = axis;
plot([ax(1) ax(2)], [0 0], 'k-', 'LineWidth', 0.5);
plot([0 0], [ax(3) ax(4)], 'k-', 'LineWidth', 0.5);
hold off;

if ~isempty(savePath)
    saveFigureAuto(fig, savePath, cfg);
else
    close(fig);
end

end
