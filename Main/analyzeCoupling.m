function R = analyzeCoupling()
%ANALYZECOUPLING Tilt/yaw coupling of IPC and TEFC from the identification runs
%   R = analyzeCoupling() computes, from the results of runCouplingIdent, the
%   2x2 frequency responses G (rows: moments, columns: commands, order yaw,
%   tilt) of the pitch and the flap path at 13, 18 and 25 m/s, and from these
%   - the relative gain lambda11 = 1/(1 - G12*G21/(G11*G22)): 1 = decoupled,
%     0.5 = both pairings equal, 0 = the axes are exchanged,
%   - the azimuth offset psi0 of the back-transformation (psi + psi0) that
%     minimizes the off-diagonal gains, G(psi0) = G*[cos -sin; sin cos],
%   - max. singular value of the output sensitivity of the blade moments with
%     the scheduled AALC gains with and without the offsets.
%   The flap moments are used with the sign of the TEFC input (setpoint - moment,
%   sum blocks "-+" in TEF_Regler), so both plants have a negative gain.
%   Results: struct R(wind speed) and Results_IPC_PI_RateLimitOpt/Coupling/Coupling.csv.
%   Start from the Main folder.

pp = fullfile(pwd, 'Post_processing');
outDir = fullfile(pwd, 'Results_IPC_PI_RateLimitOpt', 'Coupling');
if ~isfolder(outDir), mkdir(outDir); end
q = load(fullfile(pp, 'IPCeval_AALC_GS', 'NewSeeds_Optim_A', 'Results.mat'), 'opts');
gs = q.opts.GainScheduling;
rot = @(d) [cosd(d) -sind(d); sind(d) cosd(d)];
fr = 12.1/60;                                                              % Hz, 1P
T = table();
for ws = [13 18 25]
    ref = loadRun(ws, "ref");
    inputs = ref.names;
    f = ref.f;
    G = zeros(4, 4, numel(f));                                             % (output, input, line)
    sc = zeros(4, 4, numel(f));                                            % scatter between the three periods
    for k = 1:4
        r = loadRun(ws, inputs(k));
        [yk, uk] = lines3(r, ref, k);
        for l = 1:numel(f)
            g = squeeze(yk(l, :, :))./uk(l);                               % outputs x periods
            G(:, k, l) = mean(g, 2);
            sc(:, k, l) = std(g, 0, 2)/sqrt(3);
        end
    end
    pitch = mean(ref.S.BldPitch1(ref.S.Time >= 100))*pi/180;
    ip = @(v) interp1(gs.PitchAngles, v, min(max(pitch, gs.PitchAngles(1)), gs.PitchAngles(end)));
    K = [ip(gs.FactorP), ip(gs.FactorI), ip(gs.FactorTEF)];
    E = struct('ws', ws, 'f', f, 'G', G, 'scatter', sc, 'K', K);
    band = f <= 0.1;                                                       % controller bandwidth in the tilt/yaw frame
    dirs = {"pitch", 1:2; "flap", 3:4};
    for d = 1:2
        i = dirs{d, 2};
        P = G(i, i, :);
        lam = squeeze(1./(1 - P(1, 2, :).*P(2, 1, :)./(P(1, 1, :).*P(2, 2, :))));
        obj = @(a) offdiag(P(:, :, band), rot(a));
        a = -180:0.5:180;
        J = arrayfun(obj, a);
        neg = arrayfun(@(x) real(trace(mean(P(:, :, band), 3)*rot(x))) < 0, a);  % negative plant gain: K > 0 is stable
        J(~neg) = Inf;
        [Jm, m] = min(J);
        aLine = zeros(numel(f), 1);
        for l = 1:numel(f)                                                 % per line, on the same branch
            Jl = arrayfun(@(x) offdiag(P(:, :, l), rot(x)), a);
            Jl(abs(a - a(m)) > 90) = Inf;
            [~, n] = min(Jl);
            aLine(l) = a(n);
        end
        lamOff = zeros(numel(f), 1);
        for l = 1:numel(f)
            Q = P(:, :, l)*rot(a(m));
            lamOff(l) = 1/(1 - Q(1, 2)*Q(2, 1)/(Q(1, 1)*Q(2, 2)));
        end
        E.(dirs{d, 1}) = struct('lambda', lam, 'lambdaOffset', lamOff, 'offset', a(m), 'offsetLine', aLine, ...
            'ratio0', sqrt(obj(0)), 'ratioOpt', sqrt(Jm), 'P', P);
    end
    % Sensitivity of the raw moments: u_p = K_p*y_p, u_f = K_f*N*y_p (N: notch filters in the fixed frame)
    cases = {"none", [0 0 0]; "present", [0 0 1]; "offset", [E.pitch.offset E.flap.offset 1]; "offsetIPC", [E.pitch.offset 0 1]};
    for c = 1:4
        o = cases{c, 2};
        sv = zeros(1, numel(f)); se = zeros(1, numel(f));
        for l = 1:numel(f)
            Kp = K(1) + K(2)/(2i*pi*f(l));
            N = G(3:4, 1:2, l)/G(1:2, 1:2, l);
            Li = -G(1:2, 1:2, l)*rot(o(1))*Kp;
            Lf = -G(1:2, 3:4, l)*rot(o(2))*K(3)*N;
            sv(l) = norm(inv(eye(2) + o(3)*(Li + Lf)));
            se(l) = norm(inv(eye(2) + o(3)*Li));
        end
        E.S.(cases{c, 1}) = sv;
        E.Sipc.(cases{c, 1}) = se;
    end
    R(ws == [13 18 25]) = E; %#ok<AGROW>
    for d = 1:2
        s = E.(dirs{d, 1});
        [~, l0] = min(abs(f - 0.02));
        [~, l1] = min(abs(f - 0.1));
        T = [T; table(ws, dirs{d, 1}, abs(s.lambda(1)), abs(s.lambda(l0)), abs(s.lambda(l1)), s.ratio0, s.offset, s.ratioOpt, ...
            abs(s.lambdaOffset(l0)), s.offsetLine(1), s.offsetLine(l1), max(abs(sc(dirs{d, 2}, dirs{d, 2}, band)), [], 'all')/max(abs(s.P(:, :, band)), [], 'all'), ...
            'VariableNames', {'WindSpeed', 'Path', 'RGA_001Hz', 'RGA_002Hz', 'RGA_01Hz', 'OffDiagRatio', 'Offset_deg', ...
            'OffDiagRatioOffset', 'RGA_002Hz_Offset', 'Offset_001Hz', 'Offset_01Hz', 'RelScatter'})]; %#ok<AGROW>
    end
    fprintf('%g m/s: gains K_P %.3f, K_I %.3f, K_P,TEF %.3f\n', ws, K);
    [~, l0] = min(abs(f - 0.02));
    disp('  G(0.02 Hz) pitch path:'); disp(G(1:2, 1:2, l0)); disp('  flap path:'); disp(G(3:4, 3:4, l0));
    fprintf('  max. sensitivity AALC: present %.2f, offset both %.2f, offset IPC only %.2f | IPC only: %.2f -> %.2f\n', ...
        max(E.S.present), max(E.S.offset), max(E.S.offsetIPC), max(E.Sipc.present), max(E.Sipc.offset));
    fprintf('  mean sensitivity to 0.1 Hz: present %.2f, offset both %.2f, offset IPC only %.2f | IPC only: %.2f -> %.2f\n', ...
        mean(E.S.present(band)), mean(E.S.offset(band)), mean(E.S.offsetIPC(band)), mean(E.Sipc.present(band)), mean(E.Sipc.offset(band)));
end
disp(T);
fprintf('Offset of the pitch actuator alone (0.1 s lag at 1P): %.1f deg\n', atand(2*pi*fr*0.1));
writetable(T, fullfile(outDir, 'Coupling.csv'));
save(fullfile(outDir, 'Coupling.mat'), 'R', 'T');

    function r = loadRun(v, in)
        r = load(fullfile(pp, char("CouplingIdent_" + v + "_" + in), 'Ident.mat'));
        r.Y(:, 3:4) = -r.Y(:, 3:4);                                        % logged before the sum block "-+"
    end
end

function J = offdiag(P, Rm)
% Off-diagonal relative to diagonal energy of P*Rm, summed over the lines
o = 0; d = 0;
for l = 1:size(P, 3)
    Q = P(:, :, l)*Rm;
    n = sum(abs(P(:, :, l)).^2, 'all');                                    % same weight for every line
    o = o + (abs(Q(1, 2))^2 + abs(Q(2, 1))^2)/n;
    d = d + (abs(Q(1, 1))^2 + abs(Q(2, 2))^2)/n;
end
J = o/d;
end

function [Y, U] = lines3(r, ref, k)
% DFT at the excited lines in three periods after 100 s, reference run subtracted
n = round(r.period/0.01);
i0 = round(100/0.01);
b = round(r.f*r.period) + 1;
Y = zeros(numel(b), 4, 3);
for p = 1:3
    i = i0 + (p - 1)*n + (1:n);
    F = fft(r.Y(i, :) - ref.Y(i, :));
    Y(:, :, p) = F(b, :);
end
F = fft(r.U(i0 + (1:n), k));
U = F(b);
end
