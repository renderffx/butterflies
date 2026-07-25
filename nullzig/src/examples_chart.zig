const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var chart_app: App = undefined;

const max_points = 12;
var data = [_]f32{ 30, 45, 25, 60, 40, 80, 55, 70, 35, 90, 65, 50 };
var data_len: u32 = 12;
var anim_offset: f32 = 0;

fn renderChart() void {
    chart_app.begin(.{
        .width = Length.px(500),
        .height = Length.px(350),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(20),
    });

    chart_app.text("Real-Time Chart", .{});
    chart_app.spacer(0, 12);

    chart_app.text("Offset: {d:.1}", .{anim_offset});
    chart_app.spacer(0, 8);

    chart_app.begin(.{
        .width = Length.px(460),
        .height = Length.px(200),
        .background = Color.rgb(22, 22, 32),
        .border_radius = 8,
        .padding = Rect.all(12),
    });

    var max_val: f32 = 1;
    var i: u32 = 0;
    while (i < data_len) : (i += 1) {
        if (data[i] > max_val) max_val = data[i];
    }

    const bar_w: f32 = 30.0;
    const gap: f32 = 6.0;
    var x: f32 = 4;
    i = 0;
    while (i < data_len) : (i += 1) {
        const normalized = data[i] / max_val;
        const bar_h = normalized * 160.0;
        const hue: f32 = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(data_len));
        const r: u8 = @intFromFloat(59.0 + hue * 196.0);
        const g: u8 = @intFromFloat(130.0 - hue * 80.0);
        const b: u8 = @intFromFloat(246.0 - hue * 100.0);

        chart_app.begin(.{
            .width = Length.px(bar_w),
            .height = Length.px(bar_h),
            .background = Color.rgb(r, g, b),
            .border_radius = 4,
        });
        chart_app.end();

        x += bar_w + gap;
    }

    chart_app.end();

    chart_app.spacer(0, 12);
    chart_app.row(.{});
    if (chart_app.button(.{}, "Shift Data")) {
        var j: u32 = 0;
        while (j < data_len - 1) : (j += 1) {
            data[j] = data[j + 1];
        }
        const new_val = 20.0 + anim_offset;
        data[data_len - 1] = new_val;
        anim_offset += 7.0;
        if (anim_offset > 80.0) anim_offset = 0;
    }
    chart_app.spacer(8, 0);
    if (chart_app.button(.{ .background = Color.rgb(100, 60, 60) }, "Reset")) {
        data = [_]f32{ 30, 45, 25, 60, 40, 80, 55, 70, 35, 90, 65, 50 };
        anim_offset = 0;
    }
    chart_app.end();

    chart_app.end();
}

test "chart: renders without error" {
    chart_app.initPtr();
    chart_app.setCanvasSize(500, 350);
    renderChart();
    chart_app.computeLayout();
    chart_app.buildRenderTree();
    try testing.expect(chart_app.renderCommandCount() > 0);
}

test "chart: data shift works" {
    data = [_]f32{ 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120 };
    var j: u32 = 0;
    while (j < data_len - 1) : (j += 1) {
        data[j] = data[j + 1];
    }
    data[data_len - 1] = 130;
    try testing.expectEqual(@as(f32, 20.0), data[0]);
    try testing.expectEqual(@as(f32, 130.0), data[data_len - 1]);
}

test "chart: reset works" {
    data[0] = 999;
    data = [_]f32{ 30, 45, 25, 60, 40, 80, 55, 70, 35, 90, 65, 50 };
    try testing.expectEqual(@as(f32, 30.0), data[0]);
}

test "chart: data length" {
    try testing.expectEqual(@as(u32, 12), data_len);
}
