function runCouplingIdent(part)
%RUNCOUPLINGIDENT Identification runs for the tilt/yaw coupling of IPC and TEFC
%   runCouplingIdent(part) simulates the turbine in steady sheared wind (power
%   law exponent 0.2) with the CPC active. The feedback of the IPC and TEFC is
%   opened: the inputs of the back-transformations (tilt/yaw -> blades) are
%   replaced by a multisine on one axis. The outputs are the tilt/yaw moments
%   that the controllers get (after their gain 1e-5). The identified plant
%   therefore contains actuator, transformations, turbine and, for the TEFC,
%   the 2P/3P notch filters. The model is changed in memory only.
%
%   part: "<wind speed>_<input>", input = ref, pitchTilt, pitchYaw, flapTilt or
%   flapYaw, e.g. "18_pitchTilt" (independent, one MATLAB process each).
%   Result: Post_processing/CouplingIdent_<part>/Ident.mat (t, U, Y in the order
%   [pitch yaw, pitch tilt, flap yaw, flap tilt], see analyzeCoupling).
%   Start from the Main folder.

arguments
    part (1,1) string
end

p = split(part, "_");
ws = double(p(1));
input = p(2);
names = ["pitchYaw", "pitchTilt", "flapYaw", "flapTilt"];                   % order of the channels
if input ~= "ref" && ~any(names == input), error('Unknown input "%s".', input); end
period = 100;                                                              % s, multisine period
TMax = 400;                                                                % s, evaluation 100 to 400 s: 3 periods
DT = 0.01;

main = pwd;
[~, n] = fileparts(main);
if n ~= "Main", error('Start runCouplingIdent from the Main folder.'); end
folder = fullfile(main, 'Post_processing', char("CouplingIdent_" + part));
if isfile(fullfile(folder, 'Ident.mat')), disp('Result exists.'); return; end
work = fullfile(folder, 'work');
root = fullfile(work, 'FAST_Sim_TEF');
if ~isfolder(root)                                                         % private copy without the wind data
    copyWithoutWind(fullfile(fileparts(main), 'FAST_Sim_TEF'), root);
end
Simulink.fileGenControl('set', 'CacheFolder', work, 'CodeGenFolder', work, 'createDir', true);
addpath(fullfile(main, 'funktionen'));
addpath(genpath(root));
fst = fullfile(root, '5MW-Turbine-Inputfiles', '5MW_Land.fst');
Edit_fst(fst, 60);
inflow = fullfile(root, '5MW-Turbine-Inputfiles', 'Sub-Inputfiles', 'NRELOffshrBsline5MW_InflowWind_12mps.dat');
lines = readlines(inflow);
if ~contains(lines(5), "WindType") || ~contains(lines(13), "HWindSpeed"), error('Unexpected InflowWind file.'); end
lines(5)  = "1   WindType   - steady wind";
lines(13) = ws + "   HWindSpeed   - Horizontal wind speed (m/s)";
writelines(lines, inflow);

%% Configuration: CPC on, IPC and TEFC switched on, their outputs are replaced
C.TMax = TMax;
C.FAST_InputFileName = fst;
c.GenTq.GenTq_Cotroller_switch = 1;
c.CPC = struct('CPC_Cotroller_switch', 1, 'InitialPitchAngle', 20);
gs = struct('PitchAngles', [0 1], 'FactorP', [1 1], 'FactorI', [1 1]);
c.IPC = struct('IPC_Cotroller_switch', 1, 'K_P', 0, 'K_I', 0, 'K_D', 0, 'GS', gs);
c.TEF = struct('TEF_Cotroller_switch', 1, 'TEF_OLvalue', 0, 'K_P', 0, 'K_I', 0, 'K_D', 0, 'G', 0, 'GS', gs);
C.controller = c;
assignin('base', 'SimConfig', C);
assignin('base', 'TMax', TMax);
assignin('base', 'DT', DT);
assignin('base', 'FAST_InputFileName', fst);
LoadDataForCPC(C);
Control = evalin('base', 'Control');
Control.Pitch.Maxrate = 8;
Control.Pitch.Minrate = -8;
assignin('base', 'Control', Control);

%% Multisine (deg -> rad), Schroeder phases, no lines close to the harmonics of 3P
t = (0:DT:TMax)';
f = unique(round(logspace(log10(0.01), log10(2), 60)*period))/period;
f = f(abs(f - 0.6) > 0.03 & abs(f - 1.21) > 0.03 & abs(f - 1.815) > 0.03);
a = 0.1*min(1, 0.3./f);                                                    % deg per line, limits the pitch rate
if startsWith(input, "flap"), a = 3*a; end
k = 1:numel(f);
u = sum(a.*cos(2*pi*t.*f - pi*k.*(k - 1)/numel(f)), 2)*pi/180;
u = u.*min(1, max(0, (t - 30)/20));                                        % fade-in 30 to 50 s
E = zeros(numel(t), 4);
if input ~= "ref", E(:, names == input) = u; end

%% Open the loops in memory
mdl = 'ClosedLoop_V5_2020b';
load_system(fullfile(root, 'simulink', [mdl '.slx']));
closeMdl = onCleanup(@() close_system(mdl, 0));
load_system('simulink');
act = {'Aktuatormodel für den Pitchaktuator1', 'Aktuatormodel für den Pitchaktuator2'};
for q = 1:2
    set_param([mdl '/' act{q} '/Constant2'], 'Value', 'Control.Pitch.Maxrate*pi/180');
    set_param([mdl '/' act{q} '/Constant3'], 'Value', 'Control.Pitch.Minrate*pi/180');
end
openLoop([mdl '/Individual Pitch Controller'], 1, {'Gain 6', 'Gain 1'}, 'Pitch');
openLoop([mdl '/TEF_Regler'], 3, {'Gain8', 'Gain1'}, 'Flap');
for q = 1:4, assignin('base', "identU" + q, [t E(:, q)]); end

clear mex
out = sim(mdl, 'StopTime', num2str(TMax), 'ReturnWorkspaceOutputs', 'on');
clear mex
OutList = string(evalin('base', 'OutList'));
OutData = out.get('OutData');
PitchCmd = out.get('PitchCmd');
get1 = @(v) interp1(v.time, v.signals.values, t, 'nearest');
Y = [get1(out.get('identYPitch1')), get1(out.get('identYPitch2')), ...
    get1(out.get('identYFlap1')), get1(out.get('identYFlap2'))];
U = E;
ch = @(s) OutData(:, find(strtrim(OutList) == s, 1));
S = struct();
for s = ["Time" "Azimuth" "RotSpeed" "BldPitch1" "BldPitch2" "BldPitch3" "RootMyc1" "RootMyc2" "RootMyc3" "TwrBsMyt" "YawBrMyp"]
    S.(s) = ch(s);
end
i = PitchCmd.time >= 100;
maxRate = max(abs(diff(PitchCmd.signals.values(i, :))./diff(PitchCmd.time(i))), [], 'all');
save(fullfile(folder, 'Ident.mat'), 't', 'U', 'Y', 'S', 'f', 'period', 'ws', 'input', 'names', 'maxRate');
fprintf('%s: done, mean pitch %.2f deg, mean rotor speed %.2f rpm, max. pitch rate %.2f deg/s\n', part, ...
    mean(S.BldPitch1(S.Time >= 100)), mean(S.RotSpeed(S.Time >= 100)), maxRate);
end

function openLoop(sys, first, gains, tag)
% Replace inputs 2 and 3 of the back-transformation, log the controller inputs
dst = [sys '/Coleman Transformation1'];
for q = 1:2
    ph = get_param(dst, 'PortHandles');
    delete_line(get_param(ph.Inport(q + 1), 'Line'));
    src = sprintf('%s/ident%d', sys, q);
    add_block('simulink/Sources/From Workspace', src, 'VariableName', sprintf('identU%d', first + q - 1), 'SampleTime', '0');
    s = get_param(src, 'PortHandles');
    add_line(sys, s.Outport(1), ph.Inport(q + 1));
    log = sprintf('%s/identLog%d', sys, q);
    add_block('simulink/Sinks/To Workspace', log, 'VariableName', sprintf('identY%s%d', tag, q), ...
        'SaveFormat', 'Structure With Time', 'SampleTime', 'DT', 'MaxDataPoints', 'inf');
    g = get_param([sys '/' gains{q}], 'PortHandles');
    l = get_param(log, 'PortHandles');
    add_line(sys, g.Outport(1), l.Inport(1));
end
end

function copyWithoutWind(src, dst)
% Recursive copy without the folder WindData and old outputs
mkdir(dst);
d = dir(src);
for k = 1:numel(d)
    if any(strcmp(d(k).name, {'.', '..', 'WindData'})), continue; end
    if d(k).isdir
        copyWithoutWind(fullfile(src, d(k).name), fullfile(dst, d(k).name));
    else
        copyfile(fullfile(src, d(k).name), dst);
    end
end
end
