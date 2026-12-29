function make_scheduling_basis
%MAKE_SCHEDULING_BASIS Figures and tables on the need for gain scheduling
%   Reads the CSV files in the subfolder data and writes figs/schedFixedGains.png,
%   figs/schedEffectIPC.png, tab_sched_fixed.tex and tab_sched_activity.tex.
%   No simulations are run. Data:
%   - orig_IPC.csv, orig_AALC.csv: fixed 18 m/s gains on the three original
%     datasets, tables returned by makeIPCAALC_WindSpeedTables(60)
%   - new_IPC_fixed.csv, new_IPC_sched.csv: WindSpeeds.csv of the runs
%     IPCeval_KP1.020_KI0.469_TS and IPCeval_IPC_GS on the new datasets
%   - pitch_activity.csv: collective pitch of the baseline runs on the new
%     datasets from 60 s (mean, share above beta_18, mean schedule weight)

here = fileparts(mfilename('fullpath'));
rd = @(f) readtable(fullfile(here, 'data', f), 'TextType', 'string');
oI = rd('orig_IPC.csv');
oA = rd('orig_AALC.csv');
nF = rd('new_IPC_fixed.csv');
nS = rd('new_IPC_sched.csv');
pa = rd('pitch_activity.csv');
ws = [12 13 14 16 18 20 22 24 25];
blue = [0 0.32 0.62];
orange = [0.85 0.37 0.01];

twoPanels(oI, oA, {'PI-IPC, fixed gains', 'AALC, fixed gains'}, ws, blue, orange, ...
    fullfile(here, 'figs', 'schedFixedGains.png'));
twoPanels(nF, nS, {'PI-IPC fixed', 'PI-IPC scheduled'}, ws, blue, orange, ...
    fullfile(here, 'figs', 'schedEffectIPC.png'));

% Table: fixed gains on the original datasets, mean [min, max] of the sets
fid = fopen(fullfile(here, 'tab_sched_fixed.tex'), 'w');
c1 = onCleanup(@() fclose(fid));
fprintf(fid, '%% Created by make_scheduling_basis.m\n');
fprintf(fid, '%s\n', ...
    '\begin{table}[H]', ...
    '  \centering', ...
    '  \footnotesize', ...
    '  \setlength{\tabcolsep}{4pt}', ...
    '  \caption{Fixed gains on the original datasets: change to the CPC only in \%, mean over the datasets and [min, max]. Gains optimized at 18\,m/s and used at all wind speeds.}', ...
    '  \label{tab:schedfixed}', ...
    '  \begin{tabular}{@{}rcccccc@{}}', ...
    '    \toprule', ...
    '    & \multicolumn{2}{c}{Tower base DEL} & \multicolumn{2}{c}{Blade DEL sum} & \multicolumn{2}{c}{$C_\text{Act}$} \\', ...
    '    \cmidrule(lr){2-3}\cmidrule(lr){4-5}\cmidrule(l){6-7}', ...
    '    $v$ (m/s) & PI-IPC & AALC & PI-IPC & AALC & PI-IPC & AALC \\', ...
    '    \midrule');
for k = 1:numel(ws)
    fprintf(fid, '    %d & %s & %s & %s & %s & %.2f & %.2f \\\\\n', ws(k), ...
        rng(oI, 'C_DEL_t', ws(k)), rng(oA, 'C_DEL_t', ws(k)), ...
        rng(oI, 'C_DEL_b', ws(k)), rng(oA, 'C_DEL_b', ws(k)), ...
        mean(oI.C_Act(oI.WindSpeed_mps == ws(k))), mean(oA.C_Act(oA.WindSpeed_mps == ws(k))));
end
fprintf(fid, '%s\n', '    \bottomrule', '  \end{tabular}', '\end{table}');

% Table: activity of the schedule and its effect on the PI-IPC (new datasets)
kI = [0.468515624999999 0.00336326266711349];
fid2 = fopen(fullfile(here, 'tab_sched_activity.tex'), 'w');
c2 = onCleanup(@() fclose(fid2));
fprintf(fid2, '%% Created by make_scheduling_basis.m\n');
fprintf(fid2, '%s\n', ...
    '\begin{table}[H]', ...
    '  \centering', ...
    '  \small', ...
    '  \caption{Activity of the schedule and its effect on the PI-IPC, means over the three new datasets: baseline collective pitch $\bar\beta$, share of time above $\beta_{18}$, time average of the $\KII$ that the schedule gives for the baseline pitch, and changes to the CPC only in \% with fixed and scheduled gains.}', ...
    '  \label{tab:schedactivity}', ...
    '  \begin{tabular}{@{}rccccccc@{}}', ...
    '    \toprule', ...
    '    & & & & \multicolumn{2}{c}{Tower base DEL} & \multicolumn{2}{c}{Blade DEL sum} \\', ...
    '    \cmidrule(lr){5-6}\cmidrule(l){7-8}', ...
    '    $v$ (m/s) & $\bar\beta$ (\textdegree) & $\beta > \beta_{18}$ (\%) & $\KII$ & fixed & sched. & fixed & sched. \\', ...
    '    \midrule');
for k = 1:numel(ws)
    p = pa(pa.WindSpeed_mps == ws(k), :);
    w = mean(p.MeanWeight);
    pct = @(T, f) 100*(mean(T.(f)(T.WindSpeed_mps == ws(k))) - 1);
    fprintf(fid2, '    %d & %.1f & %.0f & %.2f & %s & %s & %s & %s \\\\\n', ws(k), ...
        mean(p.MeanPitch_deg), mean(p.ShareAbove18_pct), kI(1) + w*(kI(2) - kI(1)), ...
        sg(pct(nF, 'C_DEL_t')), sg(pct(nS, 'C_DEL_t')), sg(pct(nF, 'C_DEL_b')), sg(pct(nS, 'C_DEL_b')));
end
fprintf(fid2, '%s\n', '    \bottomrule', '  \end{tabular}', '\end{table}');
end

function twoPanels(T1, T2, names, ws, col1, col2, fOut)
% Tower base and blade DEL change: line = mean of the datasets, markers = single datasets
f = figure('Visible', 'off', 'Units', 'centimeters', 'Position', [2 2 17 7.5], 'Color', 'w');
c = onCleanup(@() close(f));
tl = tiledlayout(f, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
var = {'C_DEL_t', 'C_DEL_b'};
lab = {'Change of tower base DEL (%)', 'Change of blade DEL sum (%)'};
for i = 1:2
    ax = nexttile(tl);
    hold(ax, 'on');
    xline(ax, 18, ':', 'Color', [0.45 0.45 0.45], 'LineWidth', 1);
    if i == 1, yline(ax, 0, '-', 'Color', [0.45 0.45 0.45]); end
    h1 = series(ax, T1, var{i}, ws, col1, 'o', -0.12);
    h2 = series(ax, T2, var{i}, ws, col2, '^', 0.12);
    grid(ax, 'on');
    box(ax, 'on');
    xlim(ax, [11.3 25.7]);
    xticks(ax, [12 14 16 18 20 22 24]);
    xlabel(ax, 'Mean wind speed (m/s)');
    ylabel(ax, lab{i});
    ax.FontSize = 9;
end
lg = legend([h1 h2], names, 'Orientation', 'horizontal', 'FontSize', 9);
lg.Layout.Tile = 'north';
exportgraphics(f, fOut, 'Resolution', 300);
end

function h = series(ax, T, v, ws, col, mk, dx)
m = arrayfun(@(w) mean(T.(v)(T.WindSpeed_mps == w)), ws);
use = ismember(T.WindSpeed_mps, ws);
scatter(ax, T.WindSpeed_mps(use) + dx, 100*(T.(v)(use) - 1), 16, col, mk, 'MarkerEdgeAlpha', 0.7);
h = plot(ax, ws + dx, 100*(m - 1), '-', 'Color', col, 'LineWidth', 1.6, 'Marker', mk, ...
    'MarkerFaceColor', col, 'MarkerSize', 5);
end

function s = rng(T, v, w)
x = 100*(T.(v)(T.WindSpeed_mps == w) - 1);
s = sprintf('%s\\,[%s, %s]', sg(mean(x)), sg(min(x)), sg(max(x)));
end

function s = sg(x)
% Signed number with one decimal in math mode, without a negative zero
x = round(x, 1);
if x == 0, s = '$0.0$'; else, s = sprintf('$%+.1f$', x); end
end
