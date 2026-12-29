function T = runTEF_KPKD_FadeIn(part)
%RUNTEF_KPKD_FADEIN Test of a derivative gain of the TEF controller with the fade-in
%   T = runTEF_KPKD_FadeIn(part) checks whether a K_D of the TEF controller pays
%   off (Vars "TEF_KPKD", TEF K_I = 0, 8 deg/s, 18 m/s, NTM class A,
%   optimization set). The IPC is fixed at the gains of the joint IPC + TEF
%   fade-in optimization (best.RL08_IPC_TEF_KP_fmincon), as in
%   runTEF_KPKI_FadeIn. The earlier TEF_KPKD runs (TEF_RL08_*_KPKD) only
%   covered K_D = 0.0011 to 0.0021, because start value and step were tiny.
%
%   1. Scan: K_D from -0.1 to 0.8 at the TEF K_P of that optimization
%   2. fminsearch from K_D = 0 with initial steps [0.2 0.1], then fmincon
%      (tower DEL <= baseline) from its result
%   3. Start point and optimum on the 18 m/s seeds B and C
%   4. Flap and pitch activity of start point and optimum (seed A)
%
%   Results: Main/Post_processing/IPCfade_RL08_TEF_KPKD_* (full), copies in
%   Results_IPC_PI_RateLimitOpt/FadeIn/RL08_TEF_KPKD_*. Finished steps are
%   skipped when the function is started again. Start from the Main folder.
%
%   Without part (or "all") everything runs in sequence. The parts can run in
%   separate MATLAB processes, each has its own work folder:
%   "scan1", "scan2", "scan3", "fminsearch" and "TS_KD0" are independent,
%   "fmincon" needs "fminsearch", "seedB", "seedC" and "TS_KDopt" need
%   "fmincon". "all" afterwards only collects the results.

arguments
    part (1,1) string = "all"
end

pp = fullfile(pwd, 'Post_processing');
fadeIn = fullfile(pwd, 'Results_IPC_PI_RateLimitOpt', 'FadeIn');
fBest = fullfile(fadeIn, 'best.mat');
B = load(fBest, 'best');
best = B.best;
ipc = best.RL08_IPC_TEF_KP_fmincon(1:2);
kp0 = best.RL08_IPC_TEF_KP_fmincon(3);
do = @(name) part == "all" || part == name;
common = struct('RateLimits', 8, 'Vars', "TEF_KPKD", 'TEFKDScale', 1, 'IPCGains', ipc);
T = table();

%% 1. Scan over K_D
kd = [0 -0.1 -0.05; 0.02 0.05 0.1; 0.2 0.4 0.8];
H = table();
for k = 1:size(kd, 1)
    if do("scan" + k)
        o = common;
        o.Optimizer = "none";
        o.x0 = [repmat(kp0, size(kd, 2), 1), kd(k, :)'];
        [~, folder] = runStep("scan" + k, o);
        H = [H; readtable(fullfile(folder, 'History_RL08.csv'))]; %#ok<AGROW>
    end
end
if part == "all"
    writetable(sortrows(H, 'TEF_K_D'), fullfile(fadeIn, 'RL08_TEF_KPKD_Scan.csv'));
end

%% 2. Optimization
x0 = [kp0, 0];
for opt = ["fminsearch", "fmincon"]
    if ~do(opt) && ~isDone(opt), break; end
    o = common;
    o.Optimizer = opt;
    o.x0 = x0;
    o.MaxFunEvals = 60;
    if opt == "fminsearch"
        o.InitialStep = [0.2 0.1];
    else
        o.lb = [0 -2];
        o.ub = [4 2];
        o.FiniteDiffStep = 0.05;                                           % noisy cost: larger finite difference steps
    end
    R = runStep(opt, o);
    x0 = [R.TEF_K_P, R.TEF_K_D];                                           % fmincon starts from the fminsearch result
    best.("RL08_TEF_KPKD_" + opt) = [ipc, x0];
end
if part == "all", save(fBest, 'best'); end
points = [kp0, 0; x0];

%% 3. Seeds B and C
seeds = ["B", fullfile("WindData", "Eigene_Wind_Dateien", "18mps.bts"); ...
         "C", fullfile("WindData", "Eigene_Wind_Dateien", "TurbKlasseAnewSeed", "18mps.bts")];
S = table();
for s = 1:size(seeds, 1)
    if ~do("seed" + seeds(s, 1)), continue; end
    o = common;
    o.Optimizer = "none";
    o.x0 = points;
    o.WindFile = seeds(s, 2);
    [~, folder] = runStep("seed" + seeds(s, 1), o);
    H = readtable(fullfile(folder, 'History_RL08.csv'));
    H.Seed = repmat(seeds(s, 1), height(H), 1);
    S = [S; H(:, {'Seed', 'TEF_K_P', 'TEF_K_D', 'Cost', 'RelDEL_RootMyc1', 'RelDEL_RootMyc2', ...
        'RelDEL_RootMyc3', 'RelDEL_TwrBsMyt', 'RelADC', 'RelPower'})]; %#ok<AGROW>
end
if part == "all", writetable(S, fullfile(fadeIn, 'RL08_TEF_KPKD_Seeds.csv')); end
disp(S);

%% 4. Flap and pitch activity (definitions as in checkTEF_KI_Flaps)
names = ["KD0", "KDopt"];
for k = 1:2
    if ~do("TS_" + names(k)), continue; end
    o = common;
    o.Optimizer = "none";
    o.x0 = points(k, :);
    o.SaveTimeSeries = true;
    [R, folder] = runStep("TS_" + names(k), o);
    L = load(fullfile(folder, 'TimeSeries_RL08.mat'), 'TimeSeries');
    TS = L.TimeSeries.Optimum;
    F = TS.FlapAngles;                                                     % time, angle 1..3, ...
    i = F(:, 1) >= 66;
    d = F(i, 2:4);                                                         % deg
    r = diff(d) / mean(diff(F(i, 1)));                                     % deg/s
    OL = strtrim(TS.OutList);
    t = TS.OutData(:, OL == "Time");
    iO = t >= 66;
    p = TS.OutData(iO, startsWith(OL, "BldPitch"));
    T = [T; table(names(k), points(k,1), points(k,2), R.Cost, 100*R.RelChange.TwrBsMyt, ...
        100*R.RelChange.ADC, mean(abs(diff(p)), 'all')/mean(diff(t(iO))), rms(d, 'all'), ...
        max(abs(d), [], 'all'), mean(abs(r), 'all'), 100*mean(abs(d) >= 9.99, 'all'), ...
        100*mean(abs(r) >= 19.9, 'all'), 'VariableNames', {'Point', 'TEF_K_P', 'TEF_K_D', ...
        'Cost_maxRelDEL_RootMyc', 'RelDEL_TwrBsMyt_pct', 'RelADC_pct', 'PitchADC_degps', ...
        'FlapRMS_deg', 'FlapMax_deg', 'FlapADC_degps', 'FlapSat_pct', 'FlapRateSat_pct'})]; %#ok<AGROW>
end
if part == "all", writetable(T, fullfile(fadeIn, 'RL08_TEF_KPKD_Flaps.csv')); end
disp(T);
fprintf('##### ALL DONE %s\n', char(datetime('now')));

    function tf = isDone(name)
        tf = isfile(fullfile(pp, char("IPCfade_RL08_TEF_KPKD_" + name), 'Summary.csv'));
    end

    function [R, folder] = runStep(name, o)
        folder = fullfile(pp, char("IPCfade_RL08_TEF_KPKD_" + name));
        if ~isDone(name)
            o.WorkFolder = fullfile(folder, 'work');
            fprintf('\n##### START %s %s\n', name, char(datetime('now')));
            o.ResultsFolder = folder;
            optimizeIPC_PI_RateLimits(o);
        end
        Q = load(fullfile(folder, 'Results.mat'), 'Results');
        R = Q.Results;
        fprintf('##### %s: TEF K_P = %.4f, K_D = %.4f, cost = %.4f, tower %+.2f %%, ADC %+.0f %%\n', ...
            name, R.TEF_K_P, R.TEF_K_D, R.Cost, 100*R.RelChange.TwrBsMyt, 100*R.RelChange.ADC);
        if part == "all" && any(name == ["fminsearch", "fmincon"])
            out = fullfile(fadeIn, char("RL08_TEF_KPKD_" + name));
            if ~isfolder(out), mkdir(out); end
            for f = ["History_RL08.csv", "Results.mat", "Summary.csv"]
                copyfile(fullfile(folder, f), fullfile(out, f));
            end
        end
    end
end
