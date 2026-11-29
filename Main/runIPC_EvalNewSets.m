function T = runIPC_EvalNewSets(gains, tag, sets, windSpeeds, extra)
%RUNIPC_EVALNEWSETS PI-IPC gains on all wind fields of the new optimization and verification sets
%   T = runIPC_EvalNewSets(gains) simulates the PI-IPC with gains = [K_P, K_I]
%   (TEF off, pitch rate limit 8 deg/s, fade-in of the model) and the
%   baseline (CPC only) on every wind field of the sets of
%   generateWindDatasets (NewSeeds_Optim_A, NewSeeds_Verif1_A,
%   NewSeeds_Verif2_B; 4 ... 25 m/s) and returns the DEL changes relative to
%   the baseline in %, one row per set and wind speed:
%   - evaluation criteria of the thesis (from 60 s): blade root sum
%     (Woehler exponent 10), tower base TwrBsMyt and tower top YawBrMyp (4)
%   - optimization criteria (from 60 s): worst blade root (8), tower base
%     and tower top (3)
%   plus the change of the pitch activity ADC and of the mean power.
%   It uses optimizeIPC_PI_RateLimits with Optimizer "none" on a private copy
%   of FAST_Sim_TEF, one call per set. Results in
%   Post_processing/IPCeval_<tag>/<set> and Post_processing/IPCeval_<tag>/AllSets.csv.
%
%   tag: name of the result folder (default 'KP<K_P>_KI<K_I>'); sets, windSpeeds:
%   subsets of the default sets and wind speeds; extra: further options of
%   optimizeIPC_PI_RateLimits (e.g. SaveTimeSeries = true for
%   makeIPC_SummaryNewSets). Start from the Main folder.

if nargin < 2 || isempty(tag), tag = sprintf('KP%.3f_KI%.4f', gains); end
if nargin < 3 || isempty(sets), sets = ["NewSeeds_Optim_A", "NewSeeds_Verif1_A", "NewSeeds_Verif2_B"]; end
if nargin < 4 || isempty(windSpeeds), windSpeeds = [4 6 8 10 11 12 13 14 16 18 20 22 24 25]; end
if nargin < 5, extra = struct(); end
outDir = fullfile(pwd, 'Post_processing', ['IPCeval_' tag]);
T = table();
for s = 1:numel(sets)
    wf = fullfile("WindData", "Eigene_Wind_Dateien", sets(s), compose("%dmps.bts", windSpeeds));
    rf = fullfile(outDir, char(sets(s)));
    o = struct('RateLimits', 8, 'Vars', "IPC", 'TStartLog', 60, 'EvalDEL', true, 'TStartEval', 60, ...
        'Optimizer', "none", 'x0', gains, 'WindFile', wf, 'ResultsFolder', rf, ...
        'WorkFolder', fullfile(fileparts(rf), 'work'));
    fe = fieldnames(extra);
    for k = 1:numel(fe), o.(fe{k}) = extra.(fe{k}); end
    R = optimizeIPC_PI_RateLimits(o);
    for k = 1:numel(windSpeeds)
        r = R(1).RelChangeSeeds{k};
        row = table(sets(s), windSpeeds(k), gains(1), gains(2), ...
            100*r.Eval.RootMycSum, 100*r.Eval.TwrBsMyt, 100*r.Eval.YawBrMyp, ...
            100*max(r.RootMyc), 100*r.TwrBsMyt, 100*r.YawBrMyp, 100*r.ADC, 100*r.Power, ...
            'VariableNames', {'Set', 'WindSpeed_mps', 'K_P', 'K_I', 'Blades_sum_m10_pct', ...
            'TowerBase_m4_pct', 'TowerTop_m4_pct', 'WorstBlade_m8_pct', 'TowerBase_m3_pct', ...
            'TowerTop_m3_pct', 'ADC_pct', 'Power_pct'});
        T = [T; row]; %#ok<AGROW>
    end
    writetable(T(T.Set == sets(s), :), fullfile(rf, 'Eval.csv'));
end
writetable(T, fullfile(outDir, 'AllSets.csv'));
disp(T);
end
