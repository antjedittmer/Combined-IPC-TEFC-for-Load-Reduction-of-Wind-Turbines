function S = runIPC_OptimizeNewSeeds(cases, extra, outTag)
%RUNIPC_OPTIMIZENEWSEEDS PI-IPC gain optimization on the new optimization set, per wind speed
%   S = runIPC_OptimizeNewSeeds optimizes K_P and K_I of the PI-IPC (TEF
%   off, pitch rate limit 8 deg/s, fade-in of the model) separately on the
%   18 m/s and the 25 m/s wind field of the new optimization set
%   NewSeeds_Optim_A (generateWindDatasets), starting from the best grid
%   point of runIPC_GridSearch for that wind speed (cost: worst blade
%   root DEL, Woehler exponent 8):
%   - 18 m/s: K_P = 0.9, K_I = 0.6
%   - 25 m/s: K_P = 0.3, K_I = 1.5
%   1. fminsearch (cost: max. relative change of the blade root DELs
%      RootMyc1..3, Woehler exponent 8)
%   2. if a tower DEL of the fminsearch result is higher than with CPC only
%      (tower base TwrBsMyt or tower top YawBrMyp, Woehler exponent 3 or 4):
%      fmincon from the fminsearch result with the constraint that the
%      tower base DEL (exponent 3) does not increase (TowerMaxRelDEL = 0)
%   All windows start at 60 s (cost, constraint and the evaluation DELs
%   with the Woehler exponents 10/4 of the thesis). The simulations run on a
%   private copy of FAST_Sim_TEF. Results in
%   Post_processing/IPCopt_NSOptA_<ws>mps_<optimizer> (short: the wind file
%   path in the work copy must stay below the Windows limit of 260 characters).
%
%   cases: struct array with fields ws (m/s) and x0 ([K_P, K_I]) to run
%   other cases; extra: further options of optimizeIPC_PI_RateLimits (e.g.
%   TMax, MaxFunEvals for a test); outTag: suffix of the result folders.
%   Start from the Main folder.

if nargin < 1 || isempty(cases)
    cases = struct('ws', {18, 25}, 'x0', {[0.9 0.6], [0.3 1.5]});
end
if nargin < 2, extra = struct(); end
if nargin < 3, outTag = ''; end
common = struct('RateLimits', 8, 'Vars', "IPC", 'TStartLog', 60, 'EvalDEL', true, 'TStartEval', 60, ...
    'TowerMaxRelDEL', 0);
fe = fieldnames(extra);
for k = 1:numel(fe), common.(fe{k}) = extra.(fe{k}); end
S = struct([]);
for c = 1:numel(cases)
    ws = cases(c).ws;
    o = common;
    o.WindFile = fullfile("WindData", "Eigene_Wind_Dateien", "NewSeeds_Optim_A", sprintf("%dmps.bts", ws));
    base = fullfile(pwd, 'Post_processing', sprintf('IPCopt_NSOptA_%dmps%s', ws, outTag));

    % 1. fminsearch from the grid optimum
    o.Optimizer = "fminsearch";
    o.x0 = cases(c).x0;
    o.ResultsFolder = [base '_fminsearch'];
    o.WorkFolder = fullfile(o.ResultsFolder, 'work');
    R = optimizeIPC_PI_RateLimits(o);
    S(c).ws = ws;
    S(c).fminsearch = summarize(R);
    rel = R(1).RelChange;
    towerUp = max([rel.TwrBsMyt, rel.YawBrMyp, rel.Eval.TwrBsMyt, rel.Eval.YawBrMyp]) > 0;
    fprintf('\n%g m/s fminsearch: K_P = %.4f, K_I = %.4f, tower DEL increase: %d\n', ws, R(1).K_P, R(1).K_I, towerUp);

    % 2. fmincon with the tower base constraint if a tower DEL increases
    S(c).fmincon = [];
    if towerUp
        o.Optimizer = "fmincon";
        o.x0 = [R(1).K_P, R(1).K_I];
        o.ResultsFolder = [base '_fmincon'];
        o.WorkFolder = fullfile(o.ResultsFolder, 'work');
        R = optimizeIPC_PI_RateLimits(o);
        S(c).fmincon = summarize(R);
    end
end
T = struct2table(arrayfun(@flatten, S));
disp(T);
writetable(T, fullfile(pwd, 'Post_processing', ['IPCopt_NewSeeds_Optim_A_Summary' outTag '.csv']));
save(fullfile(pwd, 'Post_processing', ['IPCopt_NewSeeds_Optim_A_Summary' outTag '.mat']), 'S', 'T');
end

function s = summarize(R)
% Gains and DEL changes (%) of an optimization result
r = R(1).RelChange;
s = struct('K_P', R(1).K_P, 'K_I', R(1).K_I, 'Cost_WorstBlade_m8', 100*R(1).Cost, ...
    'TowerBase_m3', 100*r.TwrBsMyt, 'TowerTop_m3', 100*r.YawBrMyp, ...
    'Blades_sum_m10', 100*r.Eval.RootMycSum, 'TowerBase_m4', 100*r.Eval.TwrBsMyt, ...
    'TowerTop_m4', 100*r.Eval.YawBrMyp, 'ADC', 100*r.ADC, 'Power', 100*r.Power, ...
    'Evaluations', R(1).Output.funcCount);
end

function f = flatten(s)
% One row per wind speed: fminsearch and (if run) fmincon results
f.WindSpeed_mps = s.ws;
fn = fieldnames(s.fminsearch);
for k = 1:numel(fn)
    f.(['fminsearch_' fn{k}]) = s.fminsearch.(fn{k});
    if isempty(s.fmincon), f.(['fmincon_' fn{k}]) = NaN; else, f.(['fmincon_' fn{k}]) = s.fmincon.(fn{k}); end
end
end
