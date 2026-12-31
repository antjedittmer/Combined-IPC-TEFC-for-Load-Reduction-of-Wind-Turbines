function T = runAALC_TowerDampOpt(part)
%RUNAALC_TOWERDAMPOPT AALC optimization at 25 m/s with tower damping
%   T = runAALC_TowerDampOpt(part) optimizes the AALC gains [K_P,IPC, K_I,IPC,
%   K_P,TEF] at 25 m/s (NewSeeds_Optim_A, pitch rate limit 8 deg/s) with the
%   tower damping gain K_T = 0.02 rad/(m/s). Cost and constraints as in
%   runAALC_OptimizeNewSeeds: worst blade root DEL (m = 8), tower base DEL
%   (m = 4) <= -0.5 % and C_Act <= 5, relative to the CPC without damping;
%   gains not negative.
%   1. "grid1" ... "grid6": grid of 18 points (independent parts)
%   2. "fmincon1" ... "fmincon3": fmincon from the three best feasible grid
%      points (independent, need the grid)
%   3. "verif1", "verif2": best feasible point of steps 1 and 2 on the 25 m/s
%      fields of the verification sets (independent, need step 2)
%   "all" (default) runs what is missing and writes History.csv (all points)
%   and Optimum.csv to Results_IPC_PI_RateLimitOpt/TowerDamping/AALC25.
%   The parts can run in separate MATLAB processes. Start from the Main folder.

arguments
    part (1,1) string = "all"
end

pp = fullfile(pwd, 'Post_processing');
do = @(name) part == "all" || part == name;
common = struct('RateLimits', 8, 'Vars', "IPC_TEF_KP", 'TStartLog', 60, 'EvalDEL', true, ...
    'TowerDampGain', 0.02, 'TowerMaxRelDEL', -0.005, 'TowerConstraintExp', 4, 'ActMax', 5, ...
    'ConstraintTol', 1e-4, 'lb', [0 0 0], 'ub', [2 3 3]);

%% 1. Grid
kpki = [0 1.2; 0 1.5; 0 1.8; 0 2.1; 0.1 1.5; 0.1 1.8];
for k = 1:6
    if ~do("grid" + k), continue; end
    o = common;
    o.Optimizer = "none";
    o.x0 = [repmat(kpki(k, :), 3, 1), [0.2; 0.4; 0.6]];
    runStep("grid" + k, o, "NewSeeds_Optim_A");
end

%% 2. fmincon from the three best feasible grid points
for k = 1:3
    if ~do("fmincon" + k), continue; end
    H = feasible(history("grid" + (1:6)), common);
    o = common;
    o.Optimizer = "fmincon";
    o.x0 = [H.K_P(k), H.K_I(k), H.TEF_K_P(k)];
    o.MaxFunEvals = 20;
    o.FiniteDiffStep = 0.05;                                               % noisy cost: larger finite difference steps
    runStep("fmincon" + k, o, "NewSeeds_Optim_A");
end

%% 3. Best feasible point on the verification sets
sets = ["NewSeeds_Verif1_A", "NewSeeds_Verif2_B"];
T = table();
for k = 1:2
    if ~do("verif" + k), continue; end
    H = feasible(history(["grid" + (1:6), "fmincon" + (1:3)]), common);
    o = common;
    o.Optimizer = "none";
    o.x0 = [H.K_P(1), H.K_I(1), H.TEF_K_P(1)];
    runStep("verif" + k, o, sets(k));
    V = history("verif" + k);
    T = [T; [table(sets(k), 'VariableNames', {'Set'}), V]]; %#ok<AGROW>
    if k == 1 && part == "all"
        T = [[table("NewSeeds_Optim_A", 'VariableNames', {'Set'}), H(1, :)]; T]; %#ok<AGROW>
    end
end
disp(T);
if part == "all"
    out = fullfile(pwd, 'Results_IPC_PI_RateLimitOpt', 'TowerDamping', 'AALC25');
    if ~isfolder(out), mkdir(out); end
    writetable(history(["grid" + (1:6), "fmincon" + (1:3)]), fullfile(out, 'History.csv'));
    writetable(T, fullfile(out, 'Optimum.csv'));
end

    function runStep(name, o, set)
        folder = fullfile(pp, char("AALCopt_25mps_KT002_" + name));
        if isfile(fullfile(folder, 'Summary.csv')), return; end
        o.WindFile = fullfile("WindData", "Eigene_Wind_Dateien", set, "25mps.bts");
        o.ResultsFolder = folder;
        o.WorkFolder = fullfile(folder, 'work');
        optimizeIPC_PI_RateLimits(o);
    end

    function H = history(names)
        H = table();
        for n = names
            h = readtable(fullfile(pp, char("AALCopt_25mps_KT002_" + n), 'History_RL08.csv'));
            h.Step = repmat(n, height(h), 1);
            H = [H; h]; %#ok<AGROW>
        end
    end
end

function H = feasible(H, o)
% Points that satisfy the constraints, lowest cost first
ok = H.RelDELeval_TwrBsMyt <= o.TowerMaxRelDEL + o.ConstraintTol & H.CAct <= o.ActMax*(1 + o.ConstraintTol);
H = sortrows(H(ok, :), 'Cost');
end
