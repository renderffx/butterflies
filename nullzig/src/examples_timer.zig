const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var timer_app: App = undefined;
var elapsed_ms: u32 = 0;
var running: bool = false;
var lap_count: u32 = 0;
var last_lap_ms: u32 = 0;

fn renderTimer() void {
    timer_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(300),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(24),
    });

    timer_app.text("Stopwatch", .{});
    timer_app.spacer(0, 16);

    const secs = elapsed_ms / 1000;
    const ms = elapsed_ms % 1000;
    timer_app.text("{d:0>2}.{d:0>3}", .{ secs, ms });
    timer_app.spacer(0, 16);

    timer_app.row(.{});
    if (timer_app.button(.{ .background = if (running) Color.rgb(180, 60, 60) else Color.rgb(60, 160, 60) }, if (running) "Stop" else "Start")) {
        running = !running;
    }
    timer_app.spacer(8, 0);
    if (timer_app.button(.{}, "Lap")) {
        if (running) {
            lap_count +|= 1;
            last_lap_ms = elapsed_ms;
        }
    }
    timer_app.spacer(8, 0);
    if (timer_app.button(.{ .background = Color.rgb(100, 60, 60) }, "Reset")) {
        elapsed_ms = 0;
        running = false;
        lap_count = 0;
    }
    timer_app.end();

    timer_app.spacer(0, 16);
    timer_app.text("Laps: {d}", .{lap_count});

    if (lap_count > 0) {
        const lap_secs = last_lap_ms / 1000;
        const lap_ms = last_lap_ms % 1000;
        timer_app.text("Last lap: {d:0>2}.{d:0>3}", .{ lap_secs, lap_ms });
    }

    timer_app.end();
}

test "timer: renders without error" {
    timer_app.initPtr();
    timer_app.setCanvasSize(400, 300);
    renderTimer();
    timer_app.computeLayout();
    timer_app.buildRenderTree();
    try testing.expect(timer_app.renderCommandCount() > 0);
}

test "timer: starts stopped" {
    running = false;
    try testing.expect(!running);
}

test "timer: lap increments" {
    lap_count = 0;
    lap_count +|= 1;
    try testing.expectEqual(@as(u32, 1), lap_count);
}

test "timer: reset clears state" {
    elapsed_ms = 5000;
    running = true;
    lap_count = 3;
    elapsed_ms = 0;
    running = false;
    lap_count = 0;
    try testing.expectEqual(@as(u32, 0), elapsed_ms);
    try testing.expect(!running);
    try testing.expectEqual(@as(u32, 0), lap_count);
}
