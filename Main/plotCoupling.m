function plotCoupling()
%PLOTCOUPLING Figures of the tilt/yaw coupling (after analyzeCoupling)
%   Coupling_RGA: relative gain |lambda11| over the frequency in the tilt/yaw
%   frame without and with azimuth offset. Coupling_Offset: off-diagonal gain
%   relative to the diagonal over the azimuth offset (mean up to 0.1 Hz).
%   Saved as PDF and PNG in Results_IPC_PI_RateLimitOpt/Coupling.
%   Start from the Main folder.

out = fullfile(pwd, 'Results_IPC_PI_RateLimitOpt', 'Coupling');
R = load(fullfile(out, 'Coupling.mat')).R;
col = [37 125 224; 244 114 48; 0 184 148]/255;                            % 13, 18, 25 m/s
mk = {'o', 's', '^'};
ink = [0.32 0.32 0.30];
paths = {'pitch', 'flap'};
titles = {'(a) Pitch path (IPC)', '(b) Flap path (TEFC)'};

fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 17 8]);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for p = 1:2
    ax = nexttile(tl); hold(ax, 'on');
    yline(ax, 1, '-', 'Color', [0.6 0.6 0.6], 'HandleVisibility', 'off');
    h = gobjects(1, 3);
    for k = 1:3
        i = R(k).f <= 0.5;
        s = R(k).(paths{p});
        h(k) = plot(ax, R(k).f(i), abs(s.lambda(i)), '-', 'Color', col(k, :), 'LineWidth', 1.5, ...
            'Marker', mk{k}, 'MarkerSize', 4, 'MarkerFaceColor', col(k, :), 'MarkerIndices', k:5:nnz(i));
        plot(ax, R(k).f(i), abs(s.lambdaOffset(i)), '--', 'Color', col(k, :), 'LineWidth', 1.5, 'HandleVisibility', 'off');
    end
    style(ax, ink);
    set(ax, 'XScale', 'log', 'XLim', [0.01 0.5], 'XTick', [0.01 0.02 0.05 0.1 0.2 0.5]);
    ylim(ax, [0 3.2]);
    if p == 1, ylim(ax, [0 1.2]); end
    title(ax, titles{p}, 'FontWeight', 'normal', 'Color', ink);
    xlabel(ax, 'Frequency in the tilt/yaw frame (Hz)');
    ylabel(ax, 'Relative gain |\lambda_{11}|');
end
d = [plot(ax, nan, nan, '-', 'Color', ink, 'LineWidth', 1.5), plot(ax, nan, nan, '--', 'Color', ink, 'LineWidth', 1.5)];
lg = legend(ax, [h d], {'13 m/s', '18 m/s', '25 m/s', 'without offset', 'with offset'}, 'Orientation', 'horizontal', 'Box', 'off', 'TextColor', ink);
lg.Layout.Tile = 'south';
save2(fig, fullfile(out, 'Coupling_RGA'));

fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 17 8]);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
a = -60:60;
for p = 1:2
    ax = nexttile(tl); hold(ax, 'on');
    xline(ax, 0, '-', 'Color', [0.6 0.6 0.6], 'HandleVisibility', 'off');
    for k = 1:3
        P = R(k).(paths{p}).P(:, :, R(k).f <= 0.1);
        J = arrayfun(@(x) ratio(P, x), a);
        h(k) = plot(ax, a, J, '-', 'Color', col(k, :), 'LineWidth', 1.5, 'Marker', mk{k}, 'MarkerSize', 4, ...
            'MarkerFaceColor', col(k, :), 'MarkerIndices', 4*k:20:numel(a));
    end
    style(ax, ink);
    set(ax, 'XLim', [-60 60], 'XTick', -60:20:60, 'YLim', [0 1.5]);
    title(ax, titles{p}, 'FontWeight', 'normal', 'Color', ink);
    xlabel(ax, 'Azimuth offset \psi_0 (deg)');
    ylabel(ax, 'Off-diagonal / diagonal gain');
end
lg = legend(ax, h, {'13 m/s', '18 m/s', '25 m/s'}, 'Orientation', 'horizontal', 'Box', 'off', 'TextColor', ink);
lg.Layout.Tile = 'south';
save2(fig, fullfile(out, 'Coupling_Offset'));
end

function r = ratio(P, d)
% As the cost in analyzeCoupling (every line with the same weight)
o = 0; g = 0;
for l = 1:size(P, 3)
    Q = P(:, :, l)*[cosd(d) -sind(d); sind(d) cosd(d)]/norm(P(:, :, l), 'fro');
    o = o + abs(Q(1, 2))^2 + abs(Q(2, 1))^2;
    g = g + abs(Q(1, 1))^2 + abs(Q(2, 2))^2;
end
r = sqrt(o/g);
end

function style(ax, ink)
set(ax, 'FontName', 'Arial', 'FontSize', 9, 'XColor', ink, 'YColor', ink, 'Box', 'off', 'TickDir', 'out', ...
    'YGrid', 'on', 'GridColor', [0.8 0.8 0.8], 'GridAlpha', 0.6, 'XMinorTick', 'off');
end

function save2(fig, file)
exportgraphics(fig, [file '.pdf'], 'ContentType', 'vector');
exportgraphics(fig, [file '.png'], 'Resolution', 200);
close(fig);
end
