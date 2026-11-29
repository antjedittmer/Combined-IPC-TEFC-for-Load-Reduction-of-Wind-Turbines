function S = runAALC_OptimizeNewSeeds(windSpeeds, extra, outTag)
%RUNAALC_OPTIMIZENEWSEEDS AALC optimization (IPC K_P, K_I and TEF K_P) on the new optimization set
%   S = runAALC_OptimizeNewSeeds optimizes the AALC gains [K_P,IPC, K_I,IPC,
%   K_P,TEF] (Vars "IPC_TEF_KP", TEF K_I = K_D = 0, pitch rate limit
%   8 deg/s, fade-in of the model) separately on the 18 m/s and the 25 m/s
%   wind field of NewSeeds_Optim_A:
%   0. all grids of runAALC_GridSearch (Post_processing/AALCgrid_<ws>mps_KP*)
%      are collected in Post_processing/AALCgrid_All.csv; start point of a
%      wind speed: grid point with the lowest blade root DEL sum (m = 10)
%   1. fminsearch (cost: worst blade root DEL, Woehler exponent 8)
%   2. if the tower base DEL (m = 4) of the fminsearch result is above
%      TowerMaxRelDEL (default -0.5 %) or C_Act > ActMax (default 5): fmincon
%      from the fminsearch result with the same cost and the constraints
%      tower base DEL (m = 4) <= TowerMaxRelDEL and C_Act <= ActMax
%   All windows start at 60 s (cost window 60 s as well). Results in
%   Post_processing/AALCopt_<ws>mps_<optimizer><outTag> and
%   Post_processing/AALCopt_Summary<outTag>.csv.
%
%   windSpeeds: default [18 25]; extra: further options of
%   optimizeIPC_PI_RateLimits (e.g. TMax, MaxFunEvals for a test); outTag:
%   suffix of the result folders. Start from the Main folder.

if nargin < 1 || isempty(windSpeeds), windSpeeds = [18 25]; end
if nargin < 2, extra = struct(); end
if nargin < 3, outTag = ''; end
pp = fullfile(pwd, 'Post_processing');

% 0. All grids in one file
A = table();
d = dir(fullfile(pp, 'AALCgrid_*mps_KP*'));
for k = 1:numel(d)
    f = fullfile(pp, d(k).name, 'Grid.csv');
    if ~isfile(f), continue; end
    G = readtable(f);
    G = addvars(G, repmat(sscanf(d(k).name, 'AALCgrid_%dmps'), height(G), 1), 'Before', 1, ...
        'NewVariableNames', 'WindSpeed_mps');
    A = [A; G]; %#ok<AGROW>
end
A = sortrows(A, {'WindSpeed_mps', 'K_P', 'K_I', 'TEF_K_P'});
writetable(A, fullfile(pp, 'AALCgrid_All.csv'));
fprintf('Saved %d grid points in %s\n', height(A), fullfile(pp, 'AALCgrid_All.csv'));

common = struct('RateLimits', 8, 'Vars', "IPC_TEF_KP", 'TStartLog', 60, 'EvalDEL', true, 'TStartEval', 60, ...
    'TowerWeight', 0, 'TowerMaxRelDEL', -0.005, 'TowerConstraintExp', 4, 'ActMax', 5, ...
    'ConstraintTol', 1e-4, 'lb', [0 0 0], 'ub', [2 2 3], 'InitialStep', [0.15 0.15 0.15], 'MaxFunEvals', 80);
fe = fieldnames(extra);
for k = 1:numel(fe), common.(fe{k}) = extra.(fe{k}); end
S = struct([]);
for c = 1:numel(windSpeeds)
    ws = windSpeeds(c);
    Gw = A(A.WindSpeed_mps == ws, :);
    [~, iBest] = min(Gw.Blades_sum_m10_pct);
    x0 = [Gw.K_P(iBest), Gw.K_I(iBest), Gw.TEF_K_P(iBest)];
    fprintf('\n%d m/s: start point (lowest blade sum %.2f %%): K_P %.2f, K_I %.2f, TEF K_P %.2f\n', ...
        ws, Gw.Blades_sum_m10_pct(iBest), x0);
    o = common;
    o.WindFile = fullfile("WindData", "Eigene_Wind_Dateien", "NewSeeds_Optim_A", sprintf("%dmps.bts", ws));
    base = fullfile(pp, sprintf('AALCopt_%dmps', ws));

    % 1. fminsearch from the best grid point
    o.Optimizer = "fminsearch";
    o.x0 = x0;
    o.ResultsFolder = [base '_fminsearch' outTag];
    o.WorkFolder = fullfile(o.ResultsFolder, 'work');
    R = optimizeIPC_PI_RateLimits(o);
    S(c).ws = ws;
    S(c).x0 = x0;
    S(c).fminsearch = summarize(R);
    rel = R(1).RelChange;
    needCon = rel.Eval.TwrBsMyt > o.TowerMaxRelDEL || rel.Eval.CAct > o.ActMax;
    fprintf('\n%d m/s fminsearch: K_P %.4f, K_I %.4f, TEF K_P %.4f, tower base %+.2f %%, C_Act %.2f -> fmincon: %d\n', ...
        ws, R(1).K_P, R(1).K_I, R(1).TEF_K_P, 100*rel.Eval.TwrBsMyt, rel.Eval.CAct, needCon);

    % 2. fmincon with the tower base and actuator constraints
    S(c).fmincon = [];
    if needCon
        o.Optimizer = "fmincon";
        o.x0 = min(max([R(1).K_P, R(1).K_I, R(1).TEF_K_P], o.lb), o.ub);
        o.ResultsFolder = [base '_fmincon' outTag];
        o.WorkFolder = fullfile(o.ResultsFolder, 'work');
        R = optimizeIPC_PI_RateLimits(o);
        S(c).fmincon = summarize(R);
    end
end
T = struct2table(arrayfun(@flatten, S));
disp(T);
writetable(T, fullfile(pp, ['AALCopt_Summary' outTag '.csv']));
save(fullfile(pp, ['AALCopt_Summary' outTag '.mat']), 'S', 'T');
end

function s = summarize(R)
% Gains and DEL changes (%) of an optimization result
r = R(1).RelChange;
s = struct('K_P', R(1).K_P, 'K_I', R(1).K_I, 'TEF_K_P', R(1).TEF_K_P, 'Cost_WorstBlade_m8', 100*R(1).Cost, ...
    'Blades_sum_m10', 100*r.Eval.RootMycSum, 'TowerBase_m4', 100*r.Eval.TwrBsMyt, ...
    'TowerTop_m4', 100*r.Eval.YawBrMyp, 'C_Act', r.Eval.CAct, 'Power', 100*r.Power, ...
    'ExitFlag', R(1).ExitFlag, 'Evaluations', R(1).Output.funcCount);
end

function f = flatten(s)
% One row per wind speed: start point, fminsearch and (if run) fmincon results
f.WindSpeed_mps = s.ws;
f.x0_K_P = s.x0(1);
f.x0_K_I = s.x0(2);
f.x0_TEF_K_P = s.x0(3);
fn = fieldnames(s.fminsearch);
for k = 1:numel(fn)
    f.(['fminsearch_' fn{k}]) = s.fminsearch.(fn{k});
    if isempty(s.fmincon), f.(['fmincon_' fn{k}]) = NaN; else, f.(['fmincon_' fn{k}]) = s.fmincon.(fn{k}); end
end
end
