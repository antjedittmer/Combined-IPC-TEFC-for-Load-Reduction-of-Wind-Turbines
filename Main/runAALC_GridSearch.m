function G = runAALC_GridSearch(opts)
%RUNAALC_GRIDSEARCH Grid of IPC K_I and TEF K_P (AALC) at a fixed IPC K_P
%   G = runAALC_GridSearch simulates the AALC (PI-IPC and P-TEF together,
%   Vars "IPC_TEF_KP", TEF K_I = K_D = 0) for all combinations of the IPC
%   K_I in opts.KI (default 0:0.3:1.5) and the TEF K_P in opts.TEF_KP
%   (default 0:0.3:1.8) at the fixed IPC K_P opts.KP (default 0) on one
%   wind field (default 18 m/s of NewSeeds_Optim_A), pitch rate limit
%   8 deg/s, with the IPC/TEF fade-in of the model, and compares each run
%   with the baseline (CPC only, IPC and TEF off) on the same wind field.
%   It uses optimizeIPC_PI_RateLimits with Optimizer "none".
%
%   Changes relative to the baseline (G and Grid.csv, in %, from 60 s):
%   blade root sum (Woehler exponent 10), tower base TwrBsMyt and tower top
%   YawBrMyp (4), worst blade root (8, cost window from 66 s), tower base
%   (3), and the actuator power ratio C_Act of the thesis (pitch only).
%   Heat maps (GridAALC.png/.eps): blade sum, tower base, tower top and
%   C_Act; the black line is the 0 % contour of the tower base DEL.
%
%   Options (struct opts, all optional): KP, KI, TEF_KP, WindFile
%   (relative to Sub-Inputfiles), RateLimit (deg/s), TMax (s),
%   ResultsFolder (default Post_processing/AALCgrid_<file>_KP<KP>),
%   PlotOnly (true: only table and figure from an existing run).
%   The simulations run on a private copy of FAST_Sim_TEF in
%   <ResultsFolder>/work. Start from the Main folder.

if nargin < 1, opts = struct(); end
def.KP = 0;
def.KI = 0:0.3:1.5;
def.TEF_KP = 0:0.3:1.8;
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
    opts.ResultsFolder = fullfile(pwd, 'Post_processing', sprintf('AALCgrid_%s_KP%.1f', windName, opts.KP));
end

[KI, KT] = ndgrid(opts.KI, opts.TEF_KP);
if ~opts.PlotOnly
    optOpts = struct('RateLimits', opts.RateLimit, 'WindFile', opts.WindFile, 'TMax', opts.TMax, ...
        'Optimizer', "none", 'x0', [opts.KP*ones(numel(KI), 1), KI(:), KT(:)], 'Vars', "IPC_TEF_KP", ...
        'TStartLog', 60, 'TStartCost', 66, 'EvalDEL', true, 'TStartEval', 60, ...
        'ResultsFolder', opts.ResultsFolder, 'WorkFolder', fullfile(opts.ResultsFolder, 'work'));
    optimizeIPC_PI_RateLimits(optOpts);
end
R = load(fullfile(opts.ResultsFolder, 'Results.mat'), 'Results');
H = R.Results(1).History;

% Table in % (one row per grid point)
G = table(H.K_P, H.K_I, H.TEF_K_P, 100*H.RelDELeval_RootMycSum, 100*H.RelDELeval_TwrBsMyt, ...
    100*H.RelDELeval_YawBrMyp, 100*H.Cost, 100*H.RelDEL_TwrBsMyt, H.CAct, 100*H.RelPower, ...
    'VariableNames', {'K_P', 'K_I', 'TEF_K_P', 'Blades_sum_m10_pct', 'TowerBase_m4_pct', ...
    'TowerTop_m4_pct', 'WorstBlade_m8_pct', 'TowerBase_m3_pct', 'C_Act', 'Power_pct'});
G = sortrows(G, {'K_I', 'TEF_K_P'});
writetable(G, fullfile(opts.ResultsFolder, 'Grid.csv'));
disp(G);

% Heat maps: rows K_I, columns TEF K_P
crit = {'Blades_sum_m10_pct', 'Blade roots, sum (m = 10), %'; 'TowerBase_m4_pct', 'Tower base (m = 4), %'; ...
        'TowerTop_m4_pct', 'Tower top (m = 4), %'; 'C_Act', 'Pitch actuator power C_{Act} (-)'};
gi = opts.KI;
gt = opts.TEF_KP;
mat = @(v) gridMatrix(G, v, gi, gt);
Mtb = mat('TowerBase_m4_pct');
h = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 18 16]);
tl = tiledlayout(h, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf('AALC, change to CPC only, %s %s, K_{P,IPC} = %.2f, %g deg/s', ...
    strrep(setName, '_', '\_'), windName, opts.KP, opts.RateLimit), 'FontSize', 11);
for c = 1:size(crit, 1)
    ax = nexttile(tl);
    M = mat(crit{c, 1});
    imagesc(ax, gt, gi, M);
    hold(ax, 'on');
    set(ax, 'YDir', 'normal', 'XTick', gt, 'YTick', gi, 'FontSize', 9);
    if crit{c, 1} == "C_Act"
        clim(ax, [0 max(M(:), [], 'omitnan')]);
        x = linspace(0, 1, 256)';
        colormap(ax, [1 - 0.15*x, 1 - 0.55*x, 1 - 0.85*x]);                % white - orange
    else
        lim = max(abs(M(:)), [], 'omitnan');
        if isempty(lim) || lim == 0, lim = 1; end
        clim(ax, [-lim lim]);
        colormap(ax, blueWhiteRed(256));
    end
    colorbar(ax);
    if any(Mtb(:) > 0) && any(Mtb(:) < 0)
        contour(ax, gt, gi, Mtb, [0 0], 'k-', 'LineWidth', 1.5);
    end
    for i = 1:numel(gi)
        for j = 1:numel(gt)
            if ~isnan(M(i, j))
                text(ax, gt(j), gi(i), sprintf('%.1f', M(i, j)), 'HorizontalAlignment', 'center', 'FontSize', 7);
            end
        end
    end
    xlabel(ax, 'K_{P,TEF}');
    ylabel(ax, 'K_{I,IPC}');
    title(ax, crit{c, 2}, 'FontWeight', 'normal');
end
fFig = fullfile(opts.ResultsFolder, 'GridAALC');
set(h, 'PaperUnits', 'centimeters', 'PaperPositionMode', 'manual', 'PaperSize', [18 16], 'PaperPosition', [0 0 18 16]);
print(h, fFig, '-dpng', '-r300');
print(h, fFig, '-depsc', '-painters');
fprintf('Saved %s.png/.eps and Grid.csv in %s\n', fFig, opts.ResultsFolder);
end

function M = gridMatrix(G, v, gi, gt)
% Values of column v on the grid (rows: IPC K_I, columns: TEF K_P)
M = nan(numel(gi), numel(gt));
for k = 1:height(G)
    M(abs(gi - G.K_I(k)) < 1e-9, abs(gt - G.TEF_K_P(k)) < 1e-9) = G.(v)(k);
end
end

function c = blueWhiteRed(n)
% Diverging colormap: blue (reduction) - white (0) - red (increase)
x = linspace(-1, 1, n)';
c = [min(1, 1 + x), 1 - abs(x), min(1, 1 - x)];
c = 0.15 + 0.85*c;
end
