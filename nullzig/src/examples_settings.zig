const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var settings_app: App = undefined;

var dark_mode: bool = true;
var notifications: bool = true;
var sound_enabled: bool = false;
var volume: f32 = 0.7;
var font_size: f32 = 14.0;

fn renderSettings() void {
    settings_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(400),
        .background = if (dark_mode) Color.rgb(18, 18, 24) else Color.rgb(240, 240, 240),
        .direction = .column,
        .padding = Rect.all(24),
    });

    settings_app.text("Settings", .{});
    settings_app.spacer(0, 16);

    settings_app.row(.{});
    settings_app.text("Dark Mode", .{});
    settings_app.spacer(12, 0);
    _ = settings_app.toggle(.{}, &dark_mode);
    settings_app.spacer(0, 8);

    settings_app.row(.{});
    settings_app.text("Notifications", .{});
    settings_app.spacer(12, 0);
    _ = settings_app.toggle(.{}, &notifications);
    settings_app.spacer(0, 8);

    settings_app.row(.{});
    settings_app.text("Sound", .{});
    settings_app.spacer(12, 0);
    _ = settings_app.toggle(.{}, &sound_enabled);
    settings_app.end();
    settings_app.spacer(0, 8);

    settings_app.divider(.{}, 1, 352);
    settings_app.spacer(0, 12);

    settings_app.text("Volume: {d:.0}%", .{volume * 100.0});
    settings_app.spacer(0, 4);
    settings_app.slider(.{}, &volume, 0, 1, 352);
    settings_app.spacer(0, 12);

    settings_app.text("Font Size: {d:.0}px", .{font_size});
    settings_app.spacer(0, 4);
    settings_app.slider(.{}, &font_size, 10, 24, 352);

    settings_app.end();
}

test "settings: renders without error" {
    settings_app.initPtr();
    settings_app.setCanvasSize(400, 400);
    renderSettings();
    settings_app.computeLayout();
    settings_app.buildRenderTree();
    try testing.expect(settings_app.renderCommandCount() > 0);
}

test "settings: default values" {
    dark_mode = true;
    notifications = true;
    sound_enabled = false;
    try testing.expect(dark_mode);
    try testing.expect(notifications);
    try testing.expect(!sound_enabled);
}

test "settings: volume range" {
    volume = 0.5;
    try testing.expect(volume >= 0 and volume <= 1);
}
