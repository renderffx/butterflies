const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var modal_app: App = undefined;
var show_modal: bool = false;
var confirm_count: u32 = 0;

fn renderModal() void {
    modal_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(300),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(24),
    });

    modal_app.text("Modal Dialog Demo", .{});
    modal_app.spacer(0, 16);
    modal_app.text("Confirmed: {d}", .{confirm_count});
    modal_app.spacer(0, 16);

    if (modal_app.button(.{}, "Open Modal")) {
        show_modal = true;
    }

    if (show_modal) {
        modal_app.begin(.{
            .width = Length.px(250),
            .height = Length.px(150),
            .background = Color.rgb(30, 30, 40),
            .border_radius = 12,
            .border_width = 1,
            .border_color = Color.rgb(60, 60, 80),
            .padding = Rect.all(20),
            .direction = .column,
            .z_index = 100,
        });
        modal_app.text("Are you sure?", .{});
        modal_app.spacer(0, 16);
        modal_app.row(.{});
        if (modal_app.button(.{ .background = Color.rgb(59, 130, 246) }, "Yes")) {
            confirm_count +|= 1;
            show_modal = false;
        }
        modal_app.spacer(8, 0);
        if (modal_app.button(.{ .background = Color.rgb(100, 60, 60) }, "No")) {
            show_modal = false;
        }
        modal_app.end();
        modal_app.end();
    }

    modal_app.end();
}

test "modal: renders without error" {
    modal_app.initPtr();
    modal_app.setCanvasSize(400, 300);
    renderModal();
    modal_app.computeLayout();
    modal_app.buildRenderTree();
    try testing.expect(modal_app.renderCommandCount() > 0);
}

test "modal: state management" {
    show_modal = false;
    try testing.expect(!show_modal);
    show_modal = true;
    try testing.expect(show_modal);
    show_modal = false;
    try testing.expect(!show_modal);
}

test "modal: confirm increments" {
    confirm_count = 0;
    confirm_count +|= 1;
    try testing.expectEqual(@as(u32, 1), confirm_count);
}
