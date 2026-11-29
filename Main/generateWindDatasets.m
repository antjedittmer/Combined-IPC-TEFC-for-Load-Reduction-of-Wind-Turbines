function T = generateWindDatasets(opts)
%GENERATEWINDDATASETS TurbSim wind fields of the optimization and verification datasets
%   T = generateWindDatasets creates the three turbulent wind datasets with
%   TurbSim (FAST_Sim_TEF/bin/TurbSim_x64.exe), one TurbSim input file and
%   one full-field file <ws>mps.bts per wind speed, in
%   FAST_Sim_TEF/5MW-Turbine-Inputfiles/Sub-Inputfiles/WindData/Eigene_Wind_Dateien/<set>:
%
%   set (folder)          IEC NTM class   seed (RandSeed1, RanLux)
%   NewSeeds_Optim_A      A               ws        (4, 6, ..., 25)
%   NewSeeds_Verif1_A     A               10*ws     (40, 60, ..., 250)
%   NewSeeds_Verif2_B     B               100*ws    (400, 600, ..., 2500)
%
%   so that every wind field has its own seed (the old datasets used one
%   seed for all wind speeds of a set) and the seed shows the dataset and
%   the wind speed. The other settings are those of the old datasets
%   (read from their .bts files): Kaimal (IECKAI), IEC 61400-1 ed. 3, power
%   law profile, hub height 90 m, 31 x 31 grid of 145 m x 145 m, time step
%   0.05 s, usable time 700 s (+ 145 m / ws), tower points, no scaling of
%   the turbulence to the exact target (ScaleIEC = 0).
%
%   Options (struct opts, all optional):
%   - Sets: names of the sets to create (default all three)
%   - WindSpeeds: wind speeds in m/s (default [4 6 8 10 11 12 13 14 16 18 20 22 24 25])
%   - Overwrite: true to regenerate existing .bts files (default false)
%   - WindDir: base folder (default Eigene_Wind_Dateien, see above)
%   - TurbSim: TurbSim executable (default FAST_Sim_TEF/bin/TurbSim_x64.exe)
%
%   T: table of the files with set, wind speed, class and seed; also written
%   as Seeds.csv to WindDir. Start from the Main folder. The datasets are
%   used with checkIPC_WindSpeeds by opts.WindSet = "NewSeeds_Optim_A" etc.
%
%   Example (one file only): generateWindDatasets(struct('Sets', "NewSeeds_Optim_A", 'WindSpeeds', 18))

if nargin < 1, opts = struct(); end
mainDir = fileparts(mfilename('fullpath'));
fastDir = fullfile(fileparts(mainDir), 'FAST_Sim_TEF');
def.Sets = ["NewSeeds_Optim_A", "NewSeeds_Verif1_A", "NewSeeds_Verif2_B"];
def.WindSpeeds = [4 6 8 10 11 12 13 14 16 18 20 22 24 25];
def.Overwrite = false;
def.WindDir = fullfile(fastDir, '5MW-Turbine-Inputfiles', 'Sub-Inputfiles', 'WindData', 'Eigene_Wind_Dateien');
def.TurbSim = fullfile(fastDir, 'bin', 'TurbSim_x64.exe');
fn = fieldnames(def);
for k = 1:numel(fn)
    if ~isfield(opts, fn{k}), opts.(fn{k}) = def.(fn{k}); end
end

% Dataset definitions: IEC turbulence class and seed factor
allSets = struct('name', {"NewSeeds_Optim_A", "NewSeeds_Verif1_A", "NewSeeds_Verif2_B"}, ...
    'turbc', {'A', 'A', 'B'}, 'seedFactor', {1, 10, 100}, ...
    'descr', {'optimization set, NTM class A', 'verification set 1, NTM class A', 'verification set 2, NTM class B'});

rows = {};
for s = 1:numel(allSets)
    set = allSets(s);
    if ~ismember(set.name, string(opts.Sets)), continue; end
    setDir = fullfile(opts.WindDir, set.name);
    if ~isfolder(setDir), mkdir(setDir); end
    for ws = opts.WindSpeeds(:)'
        seed = set.seedFactor*ws;
        assert(seed == round(seed), 'Seed %g of %g m/s is not an integer.', seed, ws);
        root = sprintf('%dmps', ws);
        fBts = fullfile(setDir, [root '.bts']);
        if isfile(fBts) && ~opts.Overwrite
            fprintf('%s exists, skipped\n', fBts);
        else
            fInp = fullfile(setDir, [root '.inp']);
            writeInput(fInp, ws, set.turbc, seed, set.descr);
            fprintf('TurbSim %s (%g m/s, class %s, seed %d) ...\n', fInp, ws, set.turbc, seed);
            t0 = tic;
            [status, out] = system(sprintf('"%s" "%s"', opts.TurbSim, fInp));
            if status ~= 0 || ~isfile(fBts)
                error('TurbSim failed for %s:\n%s', fInp, out);
            end
            fprintf('   done in %.0f s\n', toc(t0));
        end
        rows(end+1, :) = {set.name, ws, string(set.turbc), seed, string(fullfile(set.name, [root '.bts']))}; %#ok<AGROW>
    end
end
T = cell2table(rows, 'VariableNames', {'Set', 'WindSpeed_mps', 'IECClass', 'RandSeed1', 'File'});
fSeeds = fullfile(opts.WindDir, 'Seeds.csv');
if isfile(fSeeds) % keep the rows of the sets and wind speeds not created in this call
    old = readtable(fSeeds, 'TextType', 'string');
    keep = ~ismember(old.File, T.File);
    T = sortrows([old(keep, :); T], {'Set', 'WindSpeed_mps'});
end
writetable(T, fSeeds);
disp(T);
end

function writeInput(fInp, ws, turbc, seed, descr)
% TurbSim v2 input file (format of Sub-Inputfiles/Wind/90m_12mps_twr.inp)
fid = fopen(fInp, 'w');
closeF = onCleanup(@() fclose(fid));
p = @(varargin) fprintf(fid, varargin{:});
p('---------TurbSim v2.* Input File------------------------\n');
p('%s, %g m/s, created by generateWindDatasets (seed = wind speed x 1/10/100 for the optimization/verification 1/verification 2 set)\n', descr, ws);
p('---------Runtime Options-----------------------------------\n');
p('False         Echo            - Echo input data to <RootName>.ech (flag)\n');
p('%11d   RandSeed1       - First random seed  (-2147483648 to 2147483647)\n', seed);
p('"RanLux"      RandSeed2       - Second random seed (-2147483648 to 2147483647) for intrinsic pRNG, or an alternative pRNG: "RanLux" or "RNSNLW"\n');
p('False         WrBHHTP         - Output hub-height turbulence parameters in binary form?  (Generates RootName.bin)\n');
p('False         WrFHHTP         - Output hub-height turbulence parameters in formatted form?  (Generates RootName.dat)\n');
p('False         WrADHH          - Output hub-height time-series data in AeroDyn form?  (Generates RootName.hh)\n');
p('True          WrADFF          - Output full-field time-series data in TurbSim/AeroDyn form? (Generates RootName.bts)\n');
p('False         WrBLFF          - Output full-field time-series data in BLADED/AeroDyn form?  (Generates RootName.wnd)\n');
p('True          WrADTWR         - Output tower time-series data? (Generates RootName.twr)\n');
p('False         WrHAWCFF        - Output full-field time-series data in HAWC form?  (Generates RootName-u.bin, RootName-v.bin, RootName-w.bin, RootName.hawc)\n');
p('False         WrFMTFF         - Output full-field time-series data in formatted (readable) form?  (Generates RootName.u, RootName.v, RootName.w)\n');
p('False         WrACT           - Output coherent turbulence time steps in AeroDyn form? (Generates RootName.cts)\n');
p('          0   ScaleIEC        - Scale IEC turbulence models to exact target standard deviation? [0=no additional scaling; 1=use hub scale uniformly; 2=use individual scales]\n');
p('\n--------Turbine/Model Specifications-----------------------\n');
p('         31   NumGrid_Z       - Vertical grid-point matrix dimension\n');
p('         31   NumGrid_Y       - Horizontal grid-point matrix dimension\n');
p('       0.05   TimeStep        - Time step [seconds]\n');
p('        700   AnalysisTime    - Length of analysis time series [seconds] (program will add time if necessary: AnalysisTime = MAX(AnalysisTime, UsableTime+GridWidth/MeanHHWS) )\n');
p('        700   UsableTime      - Usable length of output time series [seconds] (program will add GridWidth/MeanHHWS seconds unless UsableTime is "ALL")\n');
p('         90   HubHt           - Hub height [m] (should be > 0.5*GridHeight)\n');
p('        145   GridHeight      - Grid height [m]\n');
p('        145   GridWidth       - Grid width [m] (should be >= 2*(RotorRadius+ShaftLength))\n');
p('          0   VFlowAng        - Vertical mean flow (uptilt) angle [degrees]\n');
p('          0   HFlowAng        - Horizontal mean flow (skew) angle [degrees]\n');
p('\n--------Meteorological Boundary Conditions-------------------\n');
p('"IECKAI"      TurbModel       - Turbulence model ("IECKAI","IECVKM","GP_LLJ","NWTCUP","SMOOTH","WF_UPW","WF_07D","WF_14D","TIDAL","API","USRINP","TIMESR", or "NONE")\n');
p('"unused"      UserFile        - Name of the file that contains inputs for user-defined spectra or time series inputs (used only for "USRINP" and "TIMESR" models)\n');
p('"1-ed3"       IECstandard     - Number of IEC 61400-x standard (x=1,2, or 3 with optional 61400-1 edition number (i.e. "1-Ed2") )\n');
p('"%s"           IECturbc        - IEC turbulence characteristic ("A", "B", "C" or the turbulence intensity in percent) ("KHTEST" option with NWTCUP model, not used for other models)\n', turbc);
p('"NTM"         IEC_WindType    - IEC turbulence type ("NTM"=normal, "xETM"=extreme turbulence, "xEWM1"=extreme 1-year wind, "xEWM50"=extreme 50-year wind, where x=wind turbine class 1, 2, or 3)\n');
p('"default"     ETMc            - IEC Extreme Turbulence Model "c" parameter [m/s]\n');
p('"PL"          WindProfileType - Velocity profile type ("LOG";"PL"=power law;"JET";"H2L"=Log law for TIDAL model;"API";"USR";"TS";"IEC"=PL on rotor disk, LOG elsewhere; or "default")\n');
p('"unused"      ProfileFile     - Name of the file that contains input profiles for WindProfileType="USR" and/or TurbModel="USRVKM" [-]\n');
p('         90   RefHt           - Height of the reference velocity (URef) [m]\n');
p('%11g   URef            - Mean (total) velocity at the reference height [m/s] (or "default" for JET velocity profile) [must be 1-hr mean for API model; otherwise is the mean over AnalysisTime seconds]\n', ws);
p('"default"     ZJetMax         - Jet height [m] (used only for JET velocity profile, valid 70-490 m)\n');
p('"default"     PLExp           - Power law exponent [-] (or "default")\n');
p('"default"     Z0              - Surface roughness length [m] (or "default")\n');
p('\n--------Non-IEC Meteorological Boundary Conditions------------\n');
p('"default"     Latitude        - Site latitude [degrees] (or "default")\n');
p('       0.05   RICH_NO         - Gradient Richardson number [-]\n');
p('"default"     UStar           - Friction or shear velocity [m/s] (or "default")\n');
p('"default"     ZI              - Mixing layer depth [m] (or "default")\n');
p('"default"     PC_UW           - Hub mean u''w'' Reynolds stress [m^2/s^2] (or "default" or "none")\n');
p('"default"     PC_UV           - Hub mean u''v'' Reynolds stress [m^2/s^2] (or "default" or "none")\n');
p('"default"     PC_VW           - Hub mean v''w'' Reynolds stress [m^2/s^2] (or "default" or "none")\n');
p('\n--------Spatial Coherence Parameters----------------------------\n');
p('"default"     SCMod1          - u-component coherence model ("GENERAL","IEC","API","NONE", or "default")\n');
p('"default"     SCMod2          - v-component coherence model ("GENERAL","IEC","NONE", or "default")\n');
p('"default"     SCMod3          - w-component coherence model ("GENERAL","IEC","NONE", or "default")\n');
p('"default"     InCDec1         - u-component coherence parameters for general or IEC models [-, m^-1] (e.g. "10.0  0.3e-3" in quotes) (or "default")\n');
p('"default"     InCDec2         - v-component coherence parameters for general or IEC models [-, m^-1] (e.g. "10.0  0.3e-3" in quotes) (or "default")\n');
p('"default"     InCDec3         - w-component coherence parameters for general or IEC models [-, m^-1] (e.g. "10.0  0.3e-3" in quotes) (or "default")\n');
p('"default"     CohExp          - Coherence exponent for general model [-] (or "default")\n');
p('\n--------Coherent Turbulence Scaling Parameters-------------------\n');
p('"unused"      CTEventPath     - Name of the path where event data files are located\n');
p('"Random"      CTEventFile     - Type of event files ("LES", "DNS", or "RANDOM")\n');
p('true          Randomize       - Randomize the disturbance scale and locations? (true/false)\n');
p('          1   DistScl         - Disturbance scale [-] (ratio of event dataset height to rotor disk). (Ignored when Randomize = true.)\n');
p('        0.5   CTLy            - Fractional location of tower centerline from right [-] (looking downwind) to left side of the dataset. (Ignored when Randomize = true.)\n');
p('        0.5   CTLz            - Fractional location of hub height from the bottom of the dataset. [-] (Ignored when Randomize = true.)\n');
p('         10   CTStartTime     - Minimum start time for coherent structures in RootName.cts [seconds]\n');
p('\n====================================================\n');
p('! NOTE: Do not add or remove any lines in this file!\n');
p('====================================================\n');
end
