const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var counter_app: App = undefined;
var count: i32 = 0;

fn renderCounter() void {
    counter_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(300),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(24),
    });

    counter_app.text("Count: {d}", .{count});
    counter_app.spacer(0, 16);

    counter_app.row(.{});
    if (counter_app.button(.{}, "-")) {
        if (count > 0) count -= 1;
    }
    counter_app.spacer(8, 0);
    if (counter_app.button(.{}, "+")) {
        count +|= 1;
    }
    counter_app.end();

    counter_app.spacer(0, 12);

    if (counter_app.button(.{
        .background = Color.rgb(180, 40, 40),
    }, "Reset")) {
        count = 0;
    }

    counter_app.end();
}

test "counter: renders without error" {
    counter_app.initPtr();
    counter_app.setCanvasSize(400, 300);
    renderCounter();
    counter_app.computeLayout();
    counter_app.buildRenderTree();
    try testing.expect(counter_app.renderCommandCount() > 0);
}

test "counter: count starts at 0" {
    count = 0;
    try testing.expectEqual(@as(i32, 0), count);
}

test "counter: count increments" {
    count = 0;
    count +|= 1;
    try testing.expectEqual(@as(i32, 1), count);
}

test "counter: count decrements" {
    count = 5;
    count -|= 1;
    try testing.expectEqual(@as(i32, 4), count);
}

test "counter: count saturates at zero" {
    count = 0;
    if (count > 0) count -= 1;
    try testing.expectEqual(@as(i32, 0), count);
}
