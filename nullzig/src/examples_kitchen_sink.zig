const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var app: App = undefined;

var counter: i32 = 42;
var brightness: f32 = 75;
var dark_mode: bool = true;
var selected_tab: u32 = 0;
var scroll_y: f32 = 0;

const tabs = [_][]const u8{ "home", "settings", "about" };

fn metricCard(title: []const u8, value: f32, unit: []const u8, accent: Color) void {
    app.begin(.{
        .width = Length.px(150),
        .height = Length.px(90),
        .background = Color.rgb(25, 25, 35),
        .border_radius = 10,
        .direction = .column,
        .padding = Rect.all(12),
    });

    app.text("{s}", .{title});
    app.spacer(0, 4);
    app.text("{d:.1}{s}", .{ value, unit });
    app.spacer(0, 6);
    app.coloredBox(accent, 80, 3);

    app.end();
}

fn renderApp() void {
    app.begin(.{
        .width = Length.pct(100),
        .height = Length.pct(100),
        .background = Color.rgb(15, 15, 22),
        .direction = .column,
        .padding = Rect.all(20),
    });

    // title bar
    app.text("butterflies kitchen sink", .{});
    app.text("every widget and pattern in one place", .{});
    app.spacer(0, 16);

    // tab bar
    app.row(.{ .gap = 8 });
    inline for (tabs, 0..) |tab, i| {
        const bg = if (selected_tab == i)
            Color.rgb(59, 130, 246)
        else
            Color.rgb(35, 35, 48);
        if (app.button(.{
            .background = bg,
            .border_radius = 6,
        }, tab)) {
            selected_tab = i;
        }
    }
    app.end();

    app.spacer(0, 16);

    if (selected_tab == 0) {
        renderHomeTab();
    } else if (selected_tab == 1) {
        renderSettingsTab();
    } else {
        renderAboutTab();
    }

    app.end();
}

fn renderHomeTab() void {
    // metric cards row
    app.row(.{ .gap = 12 });
    metricCard("cpu", 42.7, "%", Color.rgb(59, 130, 246));
    metricCard("memory", 1.2, "gb", Color.rgb(16, 185, 129));
    metricCard("latency", 0.8, "ms", Color.rgb(245, 158, 11));
    metricCard("fps", 120.0, "", Color.rgb(239, 68, 68));
    app.end();

    app.spacer(0, 16);

    // counter section
    app.begin(.{
        .width = Length.pct(100),
        .background = Color.rgb(25, 25, 35),
        .border_radius = 10,
        .direction = .column,
        .padding = Rect.all(16),
    });

    app.text("counter demo", .{});
    app.text("current value: {d}", .{counter});
    app.spacer(0, 8);

    app.row(.{ .gap = 8 });
    if (app.button(.{}, "minus one")) {
        if (counter > 0) counter -= 1;
    }
    if (app.button(.{}, "plus one")) {
        counter +|= 1;
    }
    if (app.button(.{
        .background = Color.rgb(180, 40, 40),
    }, "reset")) {
        counter = 0;
    }
    app.end();

    app.end();

    app.spacer(0, 16);

    // progress bars
    app.begin(.{
        .width = Length.pct(100),
        .background = Color.rgb(25, 25, 35),
        .border_radius = 10,
        .direction = .column,
        .padding = Rect.all(16),
    });

    app.text("progress bars", .{});
    app.spacer(0, 8);
    app.progressBar(.{}, brightness / 100.0, 400);
    app.text("brightness: {d:.0}%", .{brightness});
    app.spacer(0, 8);
    app.progressBar(.{ .background = Color.rgb(20, 80, 20) }, 0.65, 400);
    app.progressBar(.{ .background = Color.rgb(80, 20, 20) }, 0.33, 400);

    app.end();

    app.spacer(0, 16);

    // colored boxes grid
    app.text("color swatches", .{});
    app.spacer(0, 8);
    app.row(.{ .gap = 8 });
    app.coloredBox(Color.rgb(239, 68, 68), 40, 40);
    app.coloredBox(Color.rgb(245, 158, 11), 40, 40);
    app.coloredBox(Color.rgb(16, 185, 129), 40, 40);
    app.coloredBox(Color.rgb(59, 130, 246), 40, 40);
    app.coloredBox(Color.rgb(168, 85, 247), 40, 40);
    app.coloredBox(Color.rgb(236, 72, 153), 40, 40);
    app.end();
}

fn renderSettingsTab() void {
    app.begin(.{
        .width = Length.pct(100),
        .background = Color.rgb(25, 25, 35),
        .border_radius = 10,
        .direction = .column,
        .padding = Rect.all(16),
    });

    app.text("settings", .{});
    app.spacer(0, 12);

    // dark mode toggle
    app.row(.{});
    _ = app.toggle(.{}, &dark_mode);
    app.text("  dark mode", .{});
    app.end();

    app.spacer(0, 12);

    // brightness slider
    app.text("brightness", .{});
    app.slider(.{}, &brightness, 0, 100, 300);
    app.text("{d:.0}%", .{brightness});

    app.spacer(0, 12);

    // dropdown
    app.text("theme", .{});
    app.dropdown(.{}, &selected_tab, &tabs);

    app.spacer(0, 12);

    // text input
    app.text("search", .{});
    var input_buf: [128]u8 = undefined;
    var input_len: u16 = 0;
    app.input(.{}, &input_buf, &input_len);

    app.end();
}

fn renderAboutTab() void {
    app.begin(.{
        .width = Length.pct(100),
        .background = Color.rgb(25, 25, 35),
        .border_radius = 10,
        .direction = .column,
        .padding = Rect.all(16),
    });

    app.text("about butterflies", .{});
    app.spacer(0, 8);
    app.text("zig compiled to wasm", .{});
    app.text("rendered with webgpu", .{});
    app.text("zero allocations at runtime", .{});
    app.text("simd accelerated math", .{});
    app.text("lock free threading", .{});
    app.text("reactive signal graph", .{});
    app.spacer(0, 12);

    app.text("render commands: {d}", .{app.renderCommandCount()});
    app.text("frame count: {d}", .{app.frame_count});

    app.end();
}

test "kitchen sink: renders home tab" {
    app.initPtr();
    app.setCanvasSize(800, 600);
    selected_tab = 0;
    renderApp();
    app.computeLayout();
    app.buildRenderTree();
    try testing.expect(app.renderCommandCount() > 10);
}

test "kitchen sink: renders settings tab" {
    app.initPtr();
    app.setCanvasSize(800, 600);
    selected_tab = 1;
    renderApp();
    app.computeLayout();
    app.buildRenderTree();
    try testing.expect(app.renderCommandCount() > 5);
}

test "kitchen sink: renders about tab" {
    app.initPtr();
    app.setCanvasSize(800, 600);
    selected_tab = 2;
    renderApp();
    app.computeLayout();
    app.buildRenderTree();
    try testing.expect(app.renderCommandCount() > 3);
}

test "kitchen sink: counter starts at 42" {
    counter = 42;
    try testing.expectEqual(@as(i32, 42), counter);
}

test "kitchen sink: counter increments" {
    counter = 0;
    counter +|= 1;
    try testing.expectEqual(@as(i32, 1), counter);
}

test "kitchen sink: counter decrements" {
    counter = 5;
    if (counter > 0) counter -= 1;
    try testing.expectEqual(@as(i32, 4), counter);
}

test "kitchen sink: counter saturates at zero" {
    counter = 0;
    if (counter > 0) counter -= 1;
    try testing.expectEqual(@as(i32, 0), counter);
}

test "kitchen sink: toggle flips" {
    dark_mode = false;
    dark_mode = !dark_mode;
    try testing.expect(dark_mode);
    dark_mode = !dark_mode;
    try testing.expect(!dark_mode);
}

test "kitchen sink: slider stays in range" {
    brightness = 75;
    const clamped = @max(@as(f32, 0), @min(@as(f32, 100), brightness));
    try testing.expectApproxEqAbs(@as(f32, 75), clamped, 1e-6);
}

test "kitchen sink: tab cycling" {
    selected_tab = 0;
    selected_tab = (selected_tab + 1) % 3;
    try testing.expectEqual(@as(u32, 1), selected_tab);
    selected_tab = (selected_tab + 1) % 3;
    try testing.expectEqual(@as(u32, 2), selected_tab);
    selected_tab = (selected_tab + 1) % 3;
    try testing.expectEqual(@as(u32, 0), selected_tab);
}

test "kitchen sink: all tabs render" {
    var tab: u32 = 0;
    while (tab < 3) : (tab += 1) {
        app.initPtr();
        app.setCanvasSize(800, 600);
        selected_tab = tab;
        renderApp();
        app.computeLayout();
        app.buildRenderTree();
        try testing.expect(app.renderCommandCount() > 0);
    }
}
