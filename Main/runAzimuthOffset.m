function T = runAzimuthOffset(part)
%RUNAZIMUTHOFFSET Closed-loop test of the azimuth offsets of IPC and TEFC
%   T = runAzimuthOffset(part) simulates the gain-scheduled IPC and AALC of
%   runAALC_OptimizeNewSeeds, both with tower damping K_T = 0.02 rad/(m/s), at
%   18 and 25 m/s on the three wind datasets with different azimuth offsets of
%   the back-transformations (see analyzeCoupling: about 30 deg for the pitch
%   and -22 deg for the flap path). The gains are the same for all offsets.
%   Changes relative to the CPC without tower damping. DELs: Woehler exponents
%   10 (blade sum) and 4 (tower) from 60 s.
%
%   part: "<ipc|aalc>_<set>_<wind speed>", e.g. "aalc_NewSeeds_Verif1_A_25"
%   (independent, one MATLAB process each), or "all" (default): everything that
%   is missing, then Results_IPC_PI_RateLimitOpt/Coupling/AzimuthOffset.csv.
%   Start from the Main folder.

arguments
    part (1,1) string = "all"
end

pp = fullfile(pwd, 'Post_processing');
q = load(fullfile(pp, 'IPCeval_AALC_GS', 'NewSeeds_Optim_A', 'Results.mat'), 'opts');
T = table();
for set = ["NewSeeds_Optim_A", "NewSeeds_Verif1_A", "NewSeeds_Verif2_B"]
    for ws = [18 25]
        for ctrl = ["ipc", "aalc"]
            name = ctrl + "_" + set + "_" + ws;
            if ~any(part == [name, "all"]), continue; end
            folder = fullfile(pp, char("AzimuthOffset_" + name));
            if ~isfile(fullfile(folder, 'Summary.csv'))
                if ctrl == "ipc", x = [0 0; 30 0]; else, x = [0 0; 30 0; 30 -22]; end
                if set == "NewSeeds_Optim_A" && ctrl == "ipc"              % dependence on the offset, sign check
                    x = [x; -30 0; 15 0; 45 0]; %#ok<AGROW>
                end
                optimizeIPC_PI_RateLimits(struct('RateLimits', 8, 'Optimizer', "none", 'TStartLog', 60, ...
                    'EvalDEL', true, 'Vars', "AZ_OFFSET", 'x0', x, 'IPCGains', [1 1], ...
                    'TEFGain', double(ctrl == "aalc"), 'GainScheduling', q.opts.GainScheduling, ...
                    'TowerDampGain', 0.02, 'ResultsFolder', folder, 'WorkFolder', fullfile(folder, 'work'), ...
                    'WindFile', fullfile("WindData", "Eigene_Wind_Dateien", set, ws + "mps.bts")));
            end
            if part ~= "all", continue; end
            H = readtable(fullfile(folder, 'History_RL08.csv'));
            H = H(1:end, :);
            n = height(H);
            T = [T; table(repmat(set, n, 1), repmat(ws, n, 1), repmat(upper(ctrl), n, 1), H.AzOffsetIPC, H.AzOffsetTEF, ...
                100*H.RelDELeval_RootMycSum, 100*max(H{:, {'RelDEL_RootMyc1', 'RelDEL_RootMyc2', 'RelDEL_RootMyc3'}}, [], 2), ...
                100*H.RelDELeval_TwrBsMyt, 100*H.RelDELeval_YawBrMyp, H.CAct, H.MaxRate, 100*H.RelStdSpeed, ...
                'VariableNames', {'Set', 'WindSpeed', 'Controller', 'OffsetIPC', 'OffsetTEF', 'BladeSum', 'WorstBlade_m8', ...
                'TowerBase', 'TowerTop', 'CAct', 'MaxRate', 'StdSpeed'})]; %#ok<AGROW>
        end
    end
end
if part == "all"
    % Without offsets the AALC must reproduce runTowerDampAALC
    for set = ["NewSeeds_Optim_A", "NewSeeds_Verif1_A", "NewSeeds_Verif2_B"]
        for ws = [18 25]
            r = load(fullfile(pp, char("TowerDampAALC_aalc_" + set + "_" + ws), 'Results.mat'), 'Results');
            i = T.Set == set & T.WindSpeed == ws & T.Controller == "AALC" & T.OffsetIPC == 0;
            fprintf('CHECK %s %g m/s: difference to runTowerDampAALC %.2g %% points\n', set, ws, ...
                T.BladeSum(i) - 100*r.Results.RelChange.Eval.RootMycSum);
        end
    end
    disp(T);
    out = fullfile(pwd, 'Results_IPC_PI_RateLimitOpt', 'Coupling');
    if ~isfolder(out), mkdir(out); end
    writetable(T, fullfile(out, 'AzimuthOffset.csv'));
end
end
