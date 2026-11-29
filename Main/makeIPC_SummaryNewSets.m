function [Tab, W] = makeIPC_SummaryNewSets(evalDir, tStart, gainText)
%MAKEIPC_SUMMARYNEWSETS IPC evaluation criteria of the new wind sets averaged over wind speed ranges
%   [Tab, W] = makeIPC_SummaryNewSets(evalDir) computes the evaluation
%   criteria of the thesis (as makeIPC_SummaryTable) from the time series of
%   runIPC_EvalNewSets(..., struct('SaveTimeSeries', true)) in evalDir
%   (Post_processing/IPCeval_<tag>, one subfolder per set NewSeeds_Optim_A,
%   NewSeeds_Verif1_A, NewSeeds_Verif2_B) and averages them over the wind
%   speed ranges 12-25 m/s (above rated), 16-25 m/s, 18 m/s and 25 m/s.
%
%   Criteria (ratio to the baseline CPC only, < 1 = reduction), t >= tStart:
%   - C_DEL_b: sum of the three blade root DELs RootMyc1..3 (Woehler exponent
%     10); additionally the single blades C_DEL_b1..3
%   - C_DEL_t, C_DEL_tt: tower base TwrBsMyt and tower top YawBrMyp (4)
%   - C_P, C_dP: mean and standard deviation of the power GenPwr
%   - C_Act: actuator power (Eq. CAct_calc of the thesis), mean over the
%     blades and time of |pitch rate * RootMzb|
%   C_DEL_*, C_P, C_dP: mean of the ratios of the single wind speeds; C_Act:
%   ratio of the summed actuator powers (as makeIPC_SummaryTable).
%
%   W: criteria per set and wind speed. Results: Summary.csv, WindSpeeds.csv
%   and tab_IPC_summary.tex (layout of the thesis table) in evalDir.
%   tStart: start of the evaluation window in s (default 60). gainText:
%   LaTeX description of the controller gains for the caption (default: the
%   constant IPC gains K_P and K_I of the results).

if nargin < 2 || isempty(tStart), tStart = 60; end
if nargin < 3, gainText = ''; end
mBlade = 10;
mTower = 4;
sets = struct('dir', {'NewSeeds_Optim_A', 'NewSeeds_Verif1_A', 'NewSeeds_Verif2_B'}, ...
    'name', {'Optim.', 'Verif. 1', 'Verif. 2'}, 'turb', {'A', 'A', 'B'});
ranges = struct('name', {'Above rated (12--25\,m/s)', '16--25\,m/s', '18\,m/s', '25\,m/s'}, ...
    'lim', {[12 25], [16 25], [18 18], [25 25]});

% Criteria per set and wind speed
rows = {};
for s = 1:numel(sets)
    folder = fullfile(evalDir, sets(s).dir);
    R = load(fullfile(folder, 'Results.mat'), 'Results');
    S = load(fullfile(folder, 'TimeSeries_RL08.mat'), 'TimeSeries');
    wf = string(R.Results(1).WindFile);
    for k = 1:numel(wf)
        [~, nm] = fileparts(wf(k));
        ws = sscanf(nm, '%dmps');
        b = S.TimeSeries.Baseline{k};
        o = S.TimeSeries.Optimum{k};
        cb = arrayfun(@(i) delChannel(o, "RootMyc" + i, mBlade, tStart)/delChannel(b, "RootMyc" + i, mBlade, tStart), 1:3);
        rows(end+1, :) = {string(sets(s).name), string(sets(s).turb), ws, R.Results(1).K_P, R.Results(1).K_I, ...
            delBlades(o, mBlade, tStart)/delBlades(b, mBlade, tStart), cb(1), cb(2), cb(3), ...
            delChannel(o, "TwrBsMyt", mTower, tStart)/delChannel(b, "TwrBsMyt", mTower, tStart), ...
            delChannel(o, "YawBrMyp", mTower, tStart)/delChannel(b, "YawBrMyp", mTower, tStart), ...
            meanPower(o, tStart)/meanPower(b, tStart), stdPower(o, tStart)/stdPower(b, tStart), ...
            actuatorPower(b, tStart), actuatorPower(o, tStart)}; %#ok<AGROW>
    end
end
W = cell2table(rows, 'VariableNames', {'Dataset', 'TurbClass', 'WindSpeed_mps', 'K_P', 'K_I', 'C_DEL_b', ...
    'C_DEL_b1', 'C_DEL_b2', 'C_DEL_b3', 'C_DEL_t', 'C_DEL_tt', 'C_P', 'C_dP', 'P_Act_Baseline', 'P_Act'});
W.C_Act = W.P_Act ./ W.P_Act_Baseline;

% Means over the wind speed ranges
c = {'C_DEL_b', 'C_DEL_b1', 'C_DEL_b2', 'C_DEL_b3', 'C_DEL_t', 'C_DEL_tt', 'C_P', 'C_dP'};
rows = {};
for r = 1:numel(ranges)
    for s = 1:numel(sets)
        m = W.Dataset == sets(s).name & W.WindSpeed_mps >= ranges(r).lim(1) & W.WindSpeed_mps <= ranges(r).lim(2);
        v = cellfun(@(f) mean(W.(f)(m)), c, 'UniformOutput', false);
        rows(end+1, :) = [{string(ranges(r).name), string(sets(s).name), string(sets(s).turb), ...
            string(mat2str(W.WindSpeed_mps(m)'))}, v, {sum(W.P_Act(m))/sum(W.P_Act_Baseline(m))}]; %#ok<AGROW>
    end
end
Tab = cell2table(rows, 'VariableNames', [{'Range', 'Dataset', 'TurbClass', 'WindSpeeds_mps'}, c, {'C_Act'}]);
disp(Tab);
writetable(W, fullfile(evalDir, 'WindSpeeds.csv'));
writetable(Tab, fullfile(evalDir, 'Summary.csv'));
if isempty(gainText)
    gainText = sprintf('IPC gains $K_{P,\\text{IPC}} = %.3f$ and $K_{I,\\text{IPC}} = %.4f$', W.K_P(1), W.K_I(1));
end
writeTex(Tab, fullfile(evalDir, 'tab_IPC_summary.tex'), gainText);
end

function writeTex(Tab, fTex, gainText)
% Summary table in the layout of the thesis table (blade sum, towers, power, actuator)
fid = fopen(fTex, 'w');
closeF = onCleanup(@() fclose(fid));
p = @(varargin) fprintf(fid, varargin{:});
p('%% Created by makeIPC_SummaryNewSets on %s\n', datestr(now, 'yyyy-mm-dd')); %#ok<TNOW1,DATST>
p('\\begin{table}[h]\n    \\centering\n');
p(['    \\caption{Evaluation criteria for IPC on the new wind datasets: mean values over the wind speed ranges, ' ...
    'normalized by the baseline without IPC. %s, ' ...
    'pitch rate limit 8\\textdegree/s. Blade (sum of the three blades, W\\"ohler exponent 10), tower base and ' ...
    'tower top DELs (W\\"ohler exponent 4), power mean and standard deviation (mean of the ratios of the single ' ...
    'wind speeds), and actuator power (ratio of the mean actuator powers).}\n'], gainText);
p('    \\begin{tabular}{@{}l*{8}{c}@{}}\n        \\toprule\n');
p(['        Wind speeds & Dataset & Turb. class & $C_{\\text{DEL},b}$ & $C_{\\text{DEL},t,\\text{Base}}$ & ' ...
    '$C_{\\text{DEL},t,\\text{Top}}$ & $C_{\\bar{P}}$ & $C_{\\delta P}$ & $C_{\\text{Act}}$ \\\\\n        \\midrule\n']);
for k = 1:height(Tab)
    newRange = k == 1 || Tab.Range(k) ~= Tab.Range(k-1);
    if k > 1 && newRange, p('        \\midrule\n'); end
    rng = '';
    if newRange, rng = sprintf('\\multirow{3}{*}{%s}', Tab.Range(k)); end
    p('        %s & %s & %s & %.2f & %.2f & %.2f & %.2f & %.2f & %.2f \\\\\n', rng, Tab.Dataset(k), Tab.TurbClass(k), ...
        Tab.C_DEL_b(k), Tab.C_DEL_t(k), Tab.C_DEL_tt(k), Tab.C_P(k), Tab.C_dP(k), Tab.C_Act(k));
end
p('        \\bottomrule\n    \\end{tabular}\n\\end{table}\n');
end

function D = delChannel(ts, name, m, tStart)
% DEL of the channel name, t >= tStart, Woehler exponent m (1 Hz equivalent, as makeIPC_SummaryTable)
OutList = strtrim(string(ts.OutList));
t = ts.OutData(:, OutList == "Time");
idx = t >= tStart;
c = rainflow(ts.OutData(idx, OutList == name));
D = (sum(c(:, 1) .* c(:, 2).^m) / (t(find(idx, 1, 'last')) - t(find(idx, 1))))^(1/m);
end

function D = delBlades(ts, m, tStart)
% Sum of the DELs of the three blade root out-of-plane moments RootMyc1..3
D = 0;
for b = 1:3
    D = D + delChannel(ts, "RootMyc" + b, m, tStart);
end
end

function x = meanPower(ts, tStart)
% Mean of GenPwr (kW), t >= tStart
x = mean(channel(ts, "GenPwr", tStart));
end

function s = stdPower(ts, tStart)
% Std of GenPwr (kW), t >= tStart
s = std(channel(ts, "GenPwr", tStart));
end

function y = channel(ts, name, tStart)
OutList = strtrim(string(ts.OutList));
t = ts.OutData(:, OutList == "Time");
y = ts.OutData(t >= tStart, OutList == name);
end

function a = actuatorPower(ts, tStart)
% Actuator power (Eq. CAct_calc of the thesis): mean over the blades and time of
% |pitch rate (deg/s) * pitch moment RootMzb (kNm)|, t >= tStart
OutList = strtrim(string(ts.OutList));
t = ts.OutData(:, OutList == "Time");
idx = t >= tStart;
a = 0;
for b = 1:3
    beta = ts.OutData(idx, OutList == "BldPitch" + b);
    mz = ts.OutData(idx, OutList == "RootMzb" + b);
    a = a + mean(abs(diff(beta) ./ diff(t(idx)) .* mz(1:end-1)))/3;
end
end
