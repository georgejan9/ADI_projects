function plotChannelResponse(h, titleStr, savePath, cfg)
% plotChannelResponse - Plot FIR channel impulse response and frequency response
%
% INPUTS:
%   h         - Channel impulse response (row or column vector)
%   titleStr  - Base title string
%   savePath  - Full path (without extension) to save the figure
%   cfg       - Configuration structure

if nargin < 4, cfg = []; end

[H_freq, f_norm, impulse] = channelResponse(h, 1024);

fig = figure('Visible', 'off');

%% Impulse response
subplot(2, 1, 1);
stem(0:length(impulse)-1, abs(impulse), 'filled', 'LineWidth', 1.5, 'Color', [0.2 0.4 0.8]);
grid on;
xlabel('Sample Index', 'FontSize', 11);
ylabel('Magnitude', 'FontSize', 11);
title([titleStr, ' — Impulse Response'], 'FontSize', 12, 'FontWeight', 'bold');

%% Frequency response (magnitude in dB)
subplot(2, 1, 2);
plot(f_norm, 20*log10(abs(H_freq) + eps), 'LineWidth', 1.5, 'Color', [0.8 0.2 0.2]);
grid on;
xlabel('Normalized Frequency (cycles/sample)', 'FontSize', 11);
ylabel('Magnitude (dB)', 'FontSize', 11);
title([titleStr, ' — Frequency Response'], 'FontSize', 12, 'FontWeight', 'bold');
xlim([-0.5, 0.5]);

set(fig, 'Position', [100, 100, 700, 500]);

if ~isempty(savePath)
    saveFigureAuto(fig, savePath, cfg);
else
    close(fig);
end

end
