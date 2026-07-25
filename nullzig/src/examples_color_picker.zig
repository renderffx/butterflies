const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var picker_app: App = undefined;

var hue: f32 = 0.5;
var saturation: f32 = 0.8;
var brightness: f32 = 0.9;

fn hsvToColor(h: f32, s: f32, v: f32) Color {
    const c = v * s;
    const x_val = c * (1.0 - @abs(@mod(h * 6.0, 2.0) - 1.0));
    const m = v - c;

    var r: f32 = 0;
    var g: f32 = 0;
    var b: f32 = 0;

    if (h < 1.0 / 6.0) {
        r = c;
        g = x_val;
        b = 0;
    } else if (h < 2.0 / 6.0) {
        r = x_val;
        g = c;
        b = 0;
    } else if (h < 3.0 / 6.0) {
        r = 0;
        g = c;
        b = x_val;
    } else if (h < 4.0 / 6.0) {
        r = 0;
        g = x_val;
        b = c;
    } else if (h < 5.0 / 6.0) {
        r = x_val;
        g = 0;
        b = c;
    } else {
        r = c;
        g = 0;
        b = x_val;
    }

    return Color{
        .r = @intFromFloat((r + m) * 255.0),
        .g = @intFromFloat((g + m) * 255.0),
        .b = @intFromFloat((b + m) * 255.0),
        .a = 255,
    };
}

fn renderColorPicker() void {
    picker_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(350),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(24),
    });

    picker_app.text("Color Picker", .{});
    picker_app.spacer(0, 16);

    const preview = hsvToColor(hue, saturation, brightness);
    picker_app.coloredBox(preview, 200, 60);
    picker_app.spacer(0, 12);

    picker_app.text("Hue: {d:.0}%", .{hue * 100.0});
    picker_app.slider(.{}, &hue, 0, 1, 352);
    picker_app.spacer(0, 8);

    picker_app.text("Saturation: {d:.0}%", .{saturation * 100.0});
    picker_app.slider(.{}, &saturation, 0, 1, 352);
    picker_app.spacer(0, 8);

    picker_app.text("Brightness: {d:.0}%", .{brightness * 100.0});
    picker_app.slider(.{}, &brightness, 0, 1, 352);
    picker_app.spacer(0, 12);

    picker_app.text("R:{d} G:{d} B:{d}", .{ preview.r, preview.g, preview.b });

    picker_app.end();
}

test "color_picker: renders without error" {
    picker_app.initPtr();
    picker_app.setCanvasSize(400, 350);
    renderColorPicker();
    picker_app.computeLayout();
    picker_app.buildRenderTree();
    try testing.expect(picker_app.renderCommandCount() > 0);
}

test "color_picker: hsvToColor red" {
    const c = hsvToColor(0.0, 1.0, 1.0);
    try testing.expectEqual(@as(u8, 255), c.r);
    try testing.expectEqual(@as(u8, 0), c.g);
    try testing.expectEqual(@as(u8, 0), c.b);
}

test "color_picker: hsvToColor green" {
    const c = hsvToColor(1.0 / 3.0, 1.0, 1.0);
    try testing.expectEqual(@as(u8, 0), c.r);
    try testing.expectEqual(@as(u8, 255), c.g);
    try testing.expectEqual(@as(u8, 0), c.b);
}

test "color_picker: hsvToColor blue" {
    const c = hsvToColor(2.0 / 3.0, 1.0, 1.0);
    try testing.expectEqual(@as(u8, 0), c.r);
    try testing.expectEqual(@as(u8, 0), c.g);
    try testing.expectEqual(@as(u8, 255), c.b);
}

test "color_picker: hsvToColor black" {
    const c = hsvToColor(0.0, 0.0, 0.0);
    try testing.expectEqual(@as(u8, 0), c.r);
    try testing.expectEqual(@as(u8, 0), c.g);
    try testing.expectEqual(@as(u8, 0), c.b);
}
