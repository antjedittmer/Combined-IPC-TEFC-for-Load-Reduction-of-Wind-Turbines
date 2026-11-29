function plotWindDatasets(ws, tZoom, figDir, version)
%PLOTWINDDATASETS Longitudinal wind speed 10 m in front of the turbine for the three wind datasets
%   plotWindDatasets plots the longitudinal wind speed u at the hub height
%   centre point 10 m upstream of the rotor for the optimization set (NTM
%   class A, TurbKlasseA), verification set 1 (NTM class A, new seed,
%   TurbKlasseAnewSeed) and verification set 2 (NTM class B, the files in
%   Eigene_Wind_Dateien), one tile per dataset, for the wind speeds ws
%   (default 4, 12, 18, 25 m/s): figure windDatasets (0-660 s) and
%   windDatasetsZoom (time window tZoom, default 60-160 s, the start of the
%   evaluation window).
%
%   Time alignment as in FAST InflowWind (frozen turbulence, Taylor): the
%   TurbSim box moves with its mean wind speed Ubar (header of the .bts
%   file) and starts with half its width past the rotor, so a point x m in
%   front of the rotor sees at the time t the grid column of the file time
%   t + (W/2 + x)/Ubar (W: grid width). Checked with the FAST output
%   Wind1VelX at the rotor (x = 0): correlation 0.997 at 18 m/s.
%
%   plotWindDatasets(ws, tZoom, figDir) saves the .eps/.png in figDir
%   (default plotFunktionen/figWindDatasets).
%   plotWindDatasets(ws, tZoom, figDir, "new") plots the datasets of
%   generateWindDatasets with one seed per wind field (NewSeeds_Optim_A,
%   NewSeeds_Verif1_A, NewSeeds_Verif2_B; figures windDatasetsNew*).
%   The old verification set 2 is labelled NTM class B, but its hub
%   standard deviation equals the class A target (TurbSim ScaleIEC), see
%   the title.

if nargin < 4 || isempty(version), version = "old"; end
plotDir = fileparts(mfilename('fullpath'));
if nargin < 1 || isempty(ws), ws = [4 12 18 25]; end
if nargin < 2 || isempty(tZoom), tZoom = [60 160]; end
if nargin < 3 || isempty(figDir), figDir = fullfile(plotDir, 'figWindDatasets'); end
if ~isfolder(figDir), mkdir(figDir); end
addpath(fullfile(fileparts(plotDir), 'funktionen')); % readfile_BTS

windDir = fullfile(fileparts(fileparts(plotDir)), 'FAST_Sim_TEF', '5MW-Turbine-Inputfiles', ...
    'Sub-Inputfiles', 'WindData', 'Eigene_Wind_Dateien');
if version == "new"
    sets = struct('dir', {'NewSeeds_Optim_A', 'NewSeeds_Verif1_A', 'NewSeeds_Verif2_B'}, ...
        'title', {'Optimization set (NTM class A, seed = v)', 'Verification set 1 (NTM class A, seed = 10v)', ...
                  'Verification set 2 (NTM class B, seed = 100v)'});
    figName = 'windDatasetsNew';
else
    sets = struct('dir', {'TurbKlasseA', 'TurbKlasseAnewSeed', ''}, ...
        'title', {'Optimization set (NTM class A)', 'Verification set 1 (NTM class A, new seed)', ...
                  'Verification set 2 (labelled NTM class B, \sigma_u of class A)'});
    figName = 'windDatasets';
end
xUp = 10;      % distance in front of the rotor (m)
tSim = 660;    % simulation time (s)
tEval = 60;    % start of the evaluation window (s)
t = (0:0.05:tSim)';

% Wind speed u at the hub centre point xUp m upstream for all sets and wind speeds
U = nan(numel(t), numel(ws), numel(sets));
for s = 1:numel(sets)
    for k = 1:numel(ws)
        f = fullfile(windDir, sets(s).dir, sprintf('%dmps.bts', ws(k)));
        [~, v, y, z, zHub, dt, uBar] = readBts(f);
        [~, iy] = min(abs(y));
        [~, iz] = min(abs(z - zHub));
        tFile = (0:size(v, 1) - 1)'*dt;
        shift = ((y(end) - y(1))/2 + xUp)/uBar;
        U(:, k, s) = interp1(tFile, v(:, 1, iy, iz), t + shift);
    end
end

col = lines(numel(ws));
leg = compose('%d m/s', ws);
for zoom = [false, true]
    h = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 16 18]);
    tl = tiledlayout(h, numel(sets), 1, 'TileSpacing', 'compact', 'Padding', 'compact');
    for s = 1:numel(sets)
        ax = nexttile(tl);
        hold(ax, 'on');
        for k = 1:numel(ws)
            plot(ax, t, U(:, k, s), 'Color', col(k, :), 'LineWidth', 0.6);
        end
        if ~zoom
            xline(ax, tEval, 'k--', 'HandleVisibility', 'off');
            xlim(ax, [0 tSim]);
        else
            xlim(ax, tZoom);
        end
        grid(ax, 'on');
        box(ax, 'on');
        ylim(ax, [0, 1.05*max(U(:), [], 'omitnan')]);
        title(ax, sets(s).title, 'FontWeight', 'normal');
        ylabel(ax, 'u (m/s)');
        set(ax, 'FontSize', 11);
        if s < numel(sets), ax.XTickLabel = []; end
    end
    xlabel(ax, 'Time (s)');
    lgd = legend(ax, leg, 'Orientation', 'horizontal', 'FontSize', 10, 'Box', 'off');
    lgd.Layout.Tile = 'north';
    name = figName;
    if zoom, name = [name 'Zoom']; end %#ok<AGROW>
    saveFig(h, fullfile(figDir, name), [16 18]);
end
end

function [nt, v, y, z, zHub, dt, uBar] = readBts(f) %#ok<INUSD> f is used in evalc
% TurbSim .bts file (readfile_BTS without the console output)
[~, v, ~, y, z, ~, ~, ~, ~, ~, dt, zHub, ~, uBar] = evalc('readfile_BTS(f)');
nt = size(v, 1);
end

function saveFig(h, fName, sizeCm)
% .eps and 300 dpi .png with the fixed size sizeCm (cm), independent of the screen
set(h, 'PaperUnits', 'centimeters', 'PaperPositionMode', 'manual', ...
    'PaperSize', sizeCm, 'PaperPosition', [0 0 sizeCm]);
print(h, fName, '-depsc', '-painters', '-loose');
print(h, fName, '-dpng', '-r300');
fprintf('Saved %s.eps/.png\n', fName);
end
