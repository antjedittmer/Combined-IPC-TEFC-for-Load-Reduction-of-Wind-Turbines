function G = runIPC_GridSearch(opts)
%RUNIPC_GRIDSEARCH Grid of PI-IPC gains (TEF off) as starting points for the optimization
%   G = runIPC_GridSearch simulates the PI-IPC (TEF off) for all
%   combinations of K_P and K_I in opts.Gains (default 0:0.3:1.5, i.e.
%   6 x 6 = 36 runs) on one wind field (default 18 m/s of the new
%   optimization set NewSeeds_Optim_A, generateWindDatasets), pitch rate
%   limit 8 deg/s, with the IPC/TEF fade-in of the model, and compares each
%   run with the baseline (CPC only, IPC off) on the same wind field. It
%   uses optimizeIPC_PI_RateLimits with Optimizer "none".
%
%   DEL changes relative to the baseline (G and Grid.csv, in %):
%   - evaluation criteria as in the thesis (Woehler exponent 10 for the
%     blades, 4 for the towers, from 60 s): sum of the three blade root
%     DELs RootMyc1..3 (C_DEL,b), tower base TwrBsMyt and tower top
%     fore-aft YawBrMyp
%   - optimization criteria (Woehler exponent 8/3, from 66 s): worst of the
%     three blades (cost of the IPC optimization), tower base (constraint)
%     and tower top
%   plus the change of the pitch activity ADC and of the mean power.
%
%   Options (struct opts, all optional): Gains (vector for K_P and K_I),
%   WindFile (relative to Sub-Inputfiles), RateLimit (deg/s), TMax (s),
%   ResultsFolder (default Post_processing/IPCgrid_<set>_<file>),
%   PlotOnly (true: only table and figure from an existing run).
%   The simulations run on a private copy of FAST_Sim_TEF in
%   <ResultsFolder>/work, so the FAST input files of the repository are not
%   changed. Start from the Main folder.

if nargin < 1, opts = struct(); end
def.Gains = 0:0.3:1.5;
def.WindFile = fullfile("WindData", "Eigene_Wind_Dateien", "NewSeeds_Optim_A", "18mps.bts");
def.RateLimit = 8;
def.TMax = 660;
def.ResultsFolder = '';
def.PlotOnly = false;
fn = fieldnames(def);
for k = 1:numel(fn)
    if ~isfield(opts, fn{k}), opts.(fn{k}) = def.(fn{k}); end
end
[windDir, windName] = fileparts(opts.WindFile);
[~, setName] = fileparts(windDir);
if isempty(opts.ResultsFolder)
    opts.ResultsFolder = fullfile(pwd, 'Post_processing', sprintf('IPCgrid_%s_%s', setName, windName));
end

[KP, KI] = ndgrid(opts.Gains, opts.Gains);
if ~opts.PlotOnly
    optOpts = struct('RateLimits', opts.RateLimit, 'WindFile', opts.WindFile, 'TMax', opts.TMax, ...
        'Optimizer', "none", 'x0', [KP(:), KI(:)], 'Vars', "IPC", ...
        'TStartLog', 60, 'TStartCost', 66, 'EvalDEL', true, 'TStartEval', 60, ...
        'ResultsFolder', opts.ResultsFolder, ...
        'WorkFolder', fullfile(opts.ResultsFolder, 'work'));              % private copy: the .fst/.dat in FAST_Sim_TEF stay unchanged
    optimizeIPC_PI_RateLimits(optOpts);
end
R = load(fullfile(opts.ResultsFolder, 'Results.mat'), 'Results');
H = R.Results(1).History;

% Table in % (one row per grid point)
G = table(H.K_P, H.K_I, 100*H.RelDELeval_RootMycSum, 100*H.RelDELeval_TwrBsMyt, 100*H.RelDELeval_YawBrMyp, ...
    100*H.Cost, 100*H.RelDEL_TwrBsMyt, 100*H.RelDEL_YawBrMyp, 100*H.RelADC, 100*H.RelPower, ...
    'VariableNames', {'K_P', 'K_I', 'Blades_sum_m10_pct', 'TowerBase_m4_pct', 'TowerTop_m4_pct', ...
    'WorstBlade_m8_pct', 'TowerBase_m3_pct', 'TowerTop_m3_pct', 'ADC_pct', 'Power_pct'});
G = sortrows(G, {'K_P', 'K_I'});
writetable(G, fullfile(opts.ResultsFolder, 'Grid.csv'));
disp(G);

% Heat maps of the evaluation criteria and the optimization cost
crit = {'Blades_sum_m10_pct', 'Blade roots, sum (m = 10)'; 'TowerBase_m4_pct', 'Tower base (m = 4)'; ...
        'TowerTop_m4_pct', 'Tower top (m = 4)'; 'WorstBlade_m8_pct', 'Worst blade root (m = 8, cost)'};
g = opts.Gains;
h = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 18 16]);
tl = tiledlayout(h, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf('DEL change to CPC only (%%), %s, %s, %g deg/s', strrep(setName, '_', '\_'), windName, opts.RateLimit));
for c = 1:size(crit, 1)
    ax = nexttile(tl);
    M = nan(numel(g));                                                     % rows: K_I, columns: K_P
    for k = 1:height(G)
        M(abs(g - G.K_I(k)) < 1e-9, abs(g - G.K_P(k)) < 1e-9) = G.(crit{c, 1})(k);
    end
    imagesc(ax, g, g, M);
    set(ax, 'YDir', 'normal', 'XTick', g, 'YTick', g, 'FontSize', 10);
    lim = max(abs(M(:)), [], 'omitnan');
    if isempty(lim) || lim == 0, lim = 1; end
    clim(ax, [-lim lim]);
    colormap(ax, blueWhiteRed(256));
    colorbar(ax);
    for i = 1:numel(g)
        for j = 1:numel(g)
            if ~isnan(M(i, j))
                text(ax, g(j), g(i), sprintf('%.1f', M(i, j)), 'HorizontalAlignment', 'center', 'FontSize', 8);
            end
        end
    end
    xlabel(ax, 'K_{P,IPC}');
    ylabel(ax, 'K_{I,IPC}');
    title(ax, crit{c, 2}, 'FontWeight', 'normal');
end
fFig = fullfile(opts.ResultsFolder, 'GridDELchange');
set(h, 'PaperUnits', 'centimeters', 'PaperPositionMode', 'manual', 'PaperSize', [18 16], 'PaperPosition', [0 0 18 16]);
print(h, fFig, '-dpng', '-r300');
print(h, fFig, '-depsc', '-painters');
fprintf('Saved %s.png/.eps and Grid.csv in %s\n', fFig, opts.ResultsFolder);
end

function c = blueWhiteRed(n)
% Diverging colormap: blue (reduction) - white (0) - red (increase)
x = linspace(-1, 1, n)';
c = [min(1, 1 + x), 1 - abs(x), min(1, 1 - x)];
c = 0.15 + 0.85*c;
end
