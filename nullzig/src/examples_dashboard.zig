const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var dash_app: App = undefined;

fn metricCard(title: []const u8, value: f32, color: Color) void {
    dash_app.begin(.{
        .width = Length.px(160),
        .height = Length.px(80),
        .background = Color.rgb(28, 28, 38),
        .border_radius = 8,
        .direction = .column,
        .padding = Rect.all(12),
    });

    dash_app.text("{s}", .{title});
    dash_app.text("{d:.1}", .{value});

    dash_app.coloredBox(color, 60, 4);
    dash_app.end();
}

fn renderDashboard() void {
    dash_app.begin(.{
        .width = Length.px(800),
        .height = Length.px(600),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(20),
    });

    dash_app.text("Dashboard", .{});
    dash_app.spacer(0, 16);

    dash_app.row(.{});
    metricCard("CPU Usage", 42.5, Color.rgb(59, 130, 246));
    dash_app.spacer(12, 0);
    metricCard("Memory", 67.8, Color.rgb(16, 185, 129));
    dash_app.spacer(12, 0);
    metricCard("Disk I/O", 23.1, Color.rgb(245, 158, 11));
    dash_app.spacer(12, 0);
    metricCard("Network", 89.3, Color.rgb(239, 68, 68));
    dash_app.end();

    dash_app.spacer(0, 20);

    dash_app.text("Performance", .{});
    dash_app.spacer(0, 8);
    dash_app.progressBar(.{}, 0.65, 760);
    dash_app.spacer(0, 12);
    dash_app.progressBar(.{ .background = Color.rgb(28, 28, 38) }, 0.42, 760);
    dash_app.spacer(0, 12);
    dash_app.progressBar(.{}, 0.89, 760);

    dash_app.spacer(0, 20);

    dash_app.text("Settings", .{});
    dash_app.spacer(0, 8);
    dash_app.begin(.{});
    var dark_mode = true;
    _ = dash_app.toggle(.{}, &dark_mode);
    dash_app.text("  Dark Mode", .{});
    dash_app.end();

    dash_app.spacer(0, 8);

    var volume: f32 = 72;
    dash_app.slider(.{}, &volume, 0, 100, 400);
    dash_app.text("Volume: {d:.0}%", .{volume});

    dash_app.end();
}

test "dashboard: renders without error" {
    dash_app.initPtr();
    dash_app.setCanvasSize(800, 600);
    renderDashboard();
    dash_app.computeLayout();
    dash_app.buildRenderTree();
    try testing.expect(dash_app.renderCommandCount() > 0);
}

test "dashboard: renders metric cards" {
    dash_app.initPtr();
    dash_app.setCanvasSize(800, 600);
    renderDashboard();
    dash_app.computeLayout();
    dash_app.buildRenderTree();
    try testing.expect(dash_app.renderCommandCount() >= 5);
}

test "dashboard: progress bars render" {
    dash_app.initPtr();
    dash_app.setCanvasSize(800, 600);
    dash_app.begin(.{});
    dash_app.progressBar(.{}, 0.5, 200);
    dash_app.progressBar(.{}, 0.75, 200);
    dash_app.end();
    dash_app.computeLayout();
    dash_app.buildRenderTree();
    try testing.expect(dash_app.renderCommandCount() >= 2);
}
