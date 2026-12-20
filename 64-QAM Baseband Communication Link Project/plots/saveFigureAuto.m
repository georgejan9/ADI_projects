function saveFigureAuto(figHandle, filePath, cfg)
% saveFigureAuto - Automatically save a figure to disk
%
% INPUTS:
%   figHandle - MATLAB figure handle (or [] to use current figure)
%   filePath  - Full file path WITHOUT extension (extension added from format)
%   cfg       - Configuration structure with fields:
%     .results.figureFormat - 'png', 'eps', 'pdf' (default 'png')
%     .results.saveFIG      - true/false to also save .fig file
%
% The function creates any missing directories automatically.

if isempty(figHandle)
    figHandle = gcf;
end

if nargin < 3 || isempty(cfg)
    fmt    = 'png';
    saveFig = false;
else
    fmt    = cfg.results.figureFormat;
    saveFig = cfg.results.saveFIG;
end

% Create parent directory if needed
parentDir = fileparts(filePath);
if ~isempty(parentDir) && ~exist(parentDir, 'dir')
    mkdir(parentDir);
end

% Save PNG (or specified format)
fullPath = [filePath, '.', fmt];
try
    exportgraphics(figHandle, fullPath, 'Resolution', 150);
catch
    % Fallback if exportgraphics not available
    saveas(figHandle, fullPath);
end

% Optionally save .fig file
if saveFig
    saveas(figHandle, [filePath, '.fig']);
end

close(figHandle);

end
