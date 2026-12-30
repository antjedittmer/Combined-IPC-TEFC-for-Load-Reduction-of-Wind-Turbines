function T = runTowerDampScan(part)
%RUNTOWERDAMPSCAN Scan of the tower damping gain K_T (collective pitch), CPC only
%   T = runTowerDampScan(part) simulates the baseline controller (IPC and TEF
%   off, pitch rate limit 8 deg/s) with the tower damping filter
%       beta_T = K_T * 2*D*w/(s^2 + 2*D*w*s + w^2) * tower top acceleration,
%   w = 2*pi*0.32 rad/s, D = 0.2 (block Controller/Fore-Aft Tower Control),
%   for several gains K_T (rad/(m/s)) at 18 and 25 m/s of the optimization set
%   NewSeeds_Optim_A. All changes are relative to the baseline with K_T = 0.
%   The negative gain checks the sign of the feedback. DELs: Woehler exponents
%   10 (blades) and 4 (tower) from 60 s.
%
%   part: "18a", "18b", "25a" or "25b" (independent, can run in separate MATLAB
%   processes) or "all" (default): everything that is missing, then the table
%   Results_IPC_PI_RateLimitOpt/TowerDamping/TowerDampScan.csv.
%   Start from the Main folder.

arguments
    part (1,1) string = "all"
end

gains = struct('a', [0; -0.005; 0.005; 0.01], 'b', [0.02; 0.03; 0.04; 0.08]);
T = table();
for ws = [18 25]
    for s = ["a", "b"]
        name = ws + s;
        if part ~= "all" && part ~= name, continue; end
        folder = fullfile(pwd, 'Post_processing', char("TowerDampScan_" + name));
        if ~isfile(fullfile(folder, 'Summary.csv'))
            optimizeIPC_PI_RateLimits(struct('RateLimits', 8, 'Vars', "TWR_DAMP", 'Optimizer', "none", ...
                'x0', gains.(s), 'TStartLog', 60, 'EvalDEL', true, 'ResultsFolder', folder, ...
                'WorkFolder', fullfile(folder, 'work'), 'WindFile', ...
                fullfile("WindData", "Eigene_Wind_Dateien", "NewSeeds_Optim_A", ws + "mps.bts")));
        end
        H = readtable(fullfile(folder, 'History_RL08.csv'));
        H.WindSpeed = repmat(ws, height(H), 1);
        T = [T; H]; %#ok<AGROW>
    end
end
rel = ["RelDELeval_TwrBsMyt", "RelDELeval_YawBrMyp", "RelDELeval_RootMycSum", ...
    "RelStdTwrAcc", "RelStdSpeed", "RelStdPower", "RelPower", "RelADC"];
P = T(:, ["WindSpeed", "K_T"]);
for n = rel
    P.(erase(n, "eval") + "_pct") = 100*T.(n);
end
P.CAct = T.CAct;
P.MaxRate = T.MaxRate;
T = sortrows(P, {'WindSpeed', 'K_T'});
disp(T);
if part == "all"
    out = fullfile(pwd, 'Results_IPC_PI_RateLimitOpt', 'TowerDamping');
    if ~isfolder(out), mkdir(out); end
    writetable(T, fullfile(out, 'TowerDampScan.csv'));
end
end
