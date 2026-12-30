function T = runTowerDampAALC(part)
%RUNTOWERDAMPAALC Scheduled AALC with tower damping through the collective pitch
%   T = runTowerDampAALC(part) simulates the CPC and the gain-scheduled AALC of
%   runAALC_OptimizeNewSeeds, both with the tower damping gain K_T = 0.02
%   rad/(m/s), at 18 and 25 m/s on NewSeeds_Optim_A, NewSeeds_Verif1_A and
%   NewSeeds_Verif2_B (pitch rate limit 8 deg/s). The AALC without damping is
%   taken from Post_processing/IPCeval_AALC_GS, which must exist; the part
%   "check" repeats one of these cases (18 m/s, NewSeeds_Optim_A).
%   DELs: Woehler exponents 10 (blade sum) and 4 (tower) from 60 s.
%
%   part: "<cpc|aalc>_<set>_<wind speed>", e.g. "aalc_NewSeeds_Verif1_A_25", or
%   "check" (independent, can run in separate MATLAB processes), "all"
%   (default): everything that is missing, then the table
%   Results_IPC_PI_RateLimitOpt/TowerDamping/TowerDampAALC.csv with the changes
%   relative to the CPC without (_CPC) and with damping (_CPCdamp).
%   Start from the Main folder.

arguments
    part (1,1) string = "all"
end

KT = 0.02;
pp = fullfile(pwd, 'Post_processing');
sets = ["NewSeeds_Optim_A", "NewSeeds_Verif1_A", "NewSeeds_Verif2_B"];
refs = cell(1, 3);
for s = 1:3
    refs{s} = load(fullfile(pp, 'IPCeval_AALC_GS', sets(s), 'Results.mat'), 'Results', 'opts');
end
gs = refs{1}.opts.GainScheduling;

if part == "check" || part == "all"
    C = runCase("check", sets(1), 18, 0);
    [cpc, aalc] = stored(refs{1}, 18);
    e = @(a, b) max(abs([a.DELeval.RootMyc, a.DELeval.TwrBsMyt, a.ActPower] ./ ...
        [b.DELeval.RootMyc, b.DELeval.TwrBsMyt, b.ActPower] - 1));
    fprintf('CHECK stored AALC case, max. relative difference: CPC %.2g, AALC %.2g\n', ...
        e(C.Baseline, cpc), e(C.Optimum, aalc));
end

T = table();
for s = 1:3
    for ws = [18 25]
        id = sets(s) + "_" + ws;
        if any(part == ["cpc_" + id, "all"]), D = runCase("cpc_" + id, sets(s), ws, KT); end
        if any(part == ["aalc_" + id, "all"]), A = runCase("aalc_" + id, sets(s), ws, KT); end
        if part ~= "all", continue; end
        [cpc, aalc] = stored(refs{s}, ws);
        runs = {"CPC + damping", D.Optimum; "AALC", aalc; "AALC + damping", A.Optimum};
        for k = 1:3
            r = runs{k, 2};
            T = [T; [table(sets(s), ws, runs{k, 1}, 'VariableNames', {'Set', 'WindSpeed', 'Controller'}), ...
                rel(r, cpc, "_CPC"), rel(r, D.Optimum, "_CPCdamp"), ...
                table(r.ActPower/cpc.ActPower, r.MaxRate, 'VariableNames', {'CAct', 'MaxRate'})]]; %#ok<AGROW>
        end
        for r = {D.Baseline, A.Baseline}                                   % same baseline in all runs
            if abs(r{1}.DELeval.TwrBsMyt/cpc.DELeval.TwrBsMyt - 1) > 1e-9
                warning('Baseline of %s differs from the stored one.', id);
            end
        end
    end
end
if part == "all"
    disp(T);
    writetable(T, fullfile(pwd, 'Results_IPC_PI_RateLimitOpt', 'TowerDamping', 'TowerDampAALC.csv'));
end

    function R = runCase(name, set, v, kt)
        folder = fullfile(pp, char("TowerDampAALC_" + name));
        if ~isfile(fullfile(folder, 'Summary.csv'))
            o = struct('RateLimits', 8, 'Optimizer', "none", 'TStartLog', 60, 'EvalDEL', true, ...
                'ResultsFolder', folder, 'WorkFolder', fullfile(folder, 'work'), 'WindFile', ...
                fullfile("WindData", "Eigene_Wind_Dateien", set, v + "mps.bts"));
            if startsWith(name, "cpc")
                o.Vars = "TWR_DAMP";
                o.x0 = kt;
            else
                o.Vars = "IPC_TEF_KP";
                o.x0 = [1 1 1];                                            % the schedule contains the gains
                o.GainScheduling = gs;
                o.TowerDampGain = kt;
            end
            optimizeIPC_PI_RateLimits(o);
        end
        Q = load(fullfile(folder, 'Results.mat'), 'Results');
        R = Q.Results;
    end
end

function [cpc, aalc] = stored(ref, ws)
% Baseline and scheduled AALC without damping for one wind speed
k = find(endsWith(ref.opts.WindFile, filesep + string(ws) + "mps.bts"));
cpc  = ref.Results.Baseline{k};
aalc = ref.Results.Optimum{k};
end

function t = rel(r, b, suffix)
% Relative changes in %
t = table(100*(sum(r.DELeval.RootMyc)/sum(b.DELeval.RootMyc) - 1), ...
    100*(max(r.DELeval.RootMyc)/max(b.DELeval.RootMyc) - 1), ...
    100*(r.DELeval.TwrBsMyt/b.DELeval.TwrBsMyt - 1), 100*(r.DELeval.YawBrMyp/b.DELeval.YawBrMyp - 1), ...
    100*(r.StdSpeed/b.StdSpeed - 1), 'VariableNames', ...
    ["BladeSum", "BladeMax", "TowerBase", "TowerTop", "StdSpeed"] + suffix);
end
