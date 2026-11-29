function B = plotIPCSpectra(ws, cases, resDir, tStart)
%PLOTIPCSPECTRA Spectra of blade root, tower and pitch for several PI-IPC gain sets
%   B = plotIPCSpectra simulates the baseline (CPC only) and the PI-IPC gain
%   sets of cases (TEF off, pitch rate limit 8 deg/s) on the ws m/s wind
%   field of the optimization set NewSeeds_Optim_A (default 25 m/s) and plots
%   the power spectral densities (pwelch, t >= tStart, default 60 s) of
%   the blade root out-of-plane moment RootMyc1, the tower base fore-aft
%   moment TwrBsMyt, the tower top fore-aft moment YawBrMyp and the pitch
%   angle BldPitch1, with the 1P, 2P, 3P lines of the mean rotor speed and
%   the first tower fore-aft mode.
%   B: band power of the 1P, 2P, 3P and tower mode peaks (+-0.025 Hz) and the
%   band 0-0.05 Hz, relative to the baseline.
%
%   cases: struct array with fields name and gains ([K_P, K_I]), default
%   P (0.706, 0.0014), PI (0.827, 0.126) and PI with high K_I (0.260, 1.671).
%   Results (figure IPCspectra.png/.eps, Bands.csv, TimeSeries.mat) in
%   resDir (default Post_processing/IPCspectra_<ws>mps). Start from the Main
%   folder; existing TimeSeries.mat in resDir are reused.

if nargin < 1 || isempty(ws), ws = 25; end
if nargin < 2 || isempty(cases)
    cases = struct('name', {'P: K_P 0.706, K_I 0.0014', 'PI: K_P 0.827, K_I 0.126', 'PI: K_P 0.260, K_I 1.671'}, ...
        'gains', {[0.706094537554609 0.00137642557823763], [0.8269921875 0.12609375], [0.2596875 1.67109375]});
end
if nargin < 3 || isempty(resDir), resDir = fullfile(pwd, 'Post_processing', sprintf('IPCspectra_%dmps', ws)); end
if nargin < 4 || isempty(tStart), tStart = 60; end
if ~isfolder(resDir), mkdir(resDir); end

% Time series: baseline and all cases
fTS = fullfile(resDir, 'TimeSeries.mat');
if isfile(fTS)
    L = load(fTS, 'TS', 'names');
    TS = L.TS; names = L.names;
else
    wf = fullfile("WindData", "Eigene_Wind_Dateien", "NewSeeds_Optim_A", sprintf("%dmps.bts", ws));
    TS = {}; names = {'Baseline (CPC only)'};
    for c = 1:numel(cases)
        o = struct('RateLimits', 8, 'Vars', "IPC", 'TStartLog', tStart, 'EvalDEL', true, 'TStartEval', tStart, ...
            'Optimizer', "none", 'x0', cases(c).gains, 'WindFile', wf, 'SaveTimeSeries', true, ...
            'ResultsFolder', fullfile(resDir, sprintf('case%d', c)), 'WorkFolder', fullfile(resDir, 'work'));
        optimizeIPC_PI_RateLimits(o);
        S = load(fullfile(o.ResultsFolder, 'TimeSeries_RL08.mat'), 'TimeSeries');
        if c == 1, TS{1} = S.TimeSeries.Baseline; end
        TS{end+1} = S.TimeSeries.Optimum; %#ok<AGROW>
        names{end+1} = cases(c).name; %#ok<AGROW>
    end
    save(fTS, 'TS', 'names');
end

% Spectra
chans = {'RootMyc1', 'Blade root out-of-plane RootMyc1 (kNm)'; 'TwrBsMyt', 'Tower base fore-aft TwrBsMyt (kNm)'; ...
         'YawBrMyp', 'Tower top fore-aft YawBrMyp (kNm)'; 'BldPitch1', 'Pitch angle BldPitch1 (deg)'};
[t, ~] = channel(TS{1}, 'Time', tStart);
dt = median(diff(t));
fs = 1/dt;
[~, rs] = channel(TS{1}, 'RotSpeed', tStart);
rpm = mean(rs);
f1P = rpm/60;
fTwr = 0.32;                                                               % first tower fore-aft mode (NREL 5 MW, land), Hz
nw = round(120*fs);                                                        % 120 s windows -> 0.0083 Hz resolution
bands = struct('name', {'0-0.05 Hz', '1P', 'Tower mode', '2P', '3P'}, ...
    'f', {[0 0.05], f1P + [-1 1]*0.025, fTwr + [-1 1]*0.025, 2*f1P + [-1 1]*0.025, 3*f1P + [-1 1]*0.025});

col = [0 0 0; lines(numel(TS) - 1)];
h = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 18 20]);
tl = tiledlayout(h, size(chans, 1), 1, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf('PSD at %d m/s (NewSeeds\\_Optim\\_A), t \\geq %d s, 1P = %.3f Hz', ws, tStart, f1P), 'FontSize', 11);
rows = {};
for k = 1:size(chans, 1)
    ax = nexttile(tl);
    hold(ax, 'on');
    P0 = [];
    for c = 1:numel(TS)
        [~, y] = channel(TS{c}, chans{k, 1}, tStart);
        [P, f] = pwelch(y - mean(y), hann(nw), round(nw/2), [], fs);
        semilogy(ax, f, P, 'Color', col(c, :), 'LineWidth', 0.8);
        bp = arrayfun(@(b) trapz(f(f >= b.f(1) & f <= b.f(2)), P(f >= b.f(1) & f <= b.f(2))), bands);
        if c == 1, P0 = bp; end
        rows(end+1, :) = [{chans{k, 1}, names{c}}, num2cell(bp./P0)]; %#ok<AGROW>
    end
    for n = 1:3
        xline(ax, n*f1P, ':', sprintf('%dP', n), 'HandleVisibility', 'off', 'LabelVerticalAlignment', 'bottom');
    end
    xline(ax, fTwr, '--', 'Tower', 'HandleVisibility', 'off', 'LabelVerticalAlignment', 'bottom');
    set(ax, 'YScale', 'log', 'FontSize', 9);
    xlim(ax, [0 0.8]);
    grid(ax, 'on'); box(ax, 'on');
    title(ax, chans{k, 2}, 'FontWeight', 'normal');
    ylabel(ax, 'PSD');
    if k < size(chans, 1), ax.XTickLabel = []; end
end
xlabel(ax, 'Frequency (Hz)');
lgd = legend(ax, names, 'Orientation', 'horizontal', 'FontSize', 8, 'Box', 'off', 'NumColumns', 2);
lgd.Layout.Tile = 'north';
fFig = fullfile(resDir, 'IPCspectra');
set(h, 'PaperUnits', 'centimeters', 'PaperPositionMode', 'manual', 'PaperSize', [18 20], 'PaperPosition', [0 0 18 20]);
print(h, fFig, '-dpng', '-r300');
print(h, fFig, '-depsc', '-painters');

B = cell2table(rows, 'VariableNames', [{'Channel', 'Case'}, matlab.lang.makeValidName({bands.name})]);
writetable(B, fullfile(resDir, 'Bands.csv'));
disp(B);
fprintf('Mean rotor speed %.2f rpm, 1P = %.3f Hz. Saved %s.png/.eps\n', rpm, f1P, fFig);
end

function [t, y] = channel(ts, name, tStart)
% Time and channel name for t >= tStart
OutList = strtrim(string(ts.OutList));
tt = ts.OutData(:, OutList == "Time");
idx = tt >= tStart;
t = tt(idx);
y = ts.OutData(idx, OutList == name);
end
