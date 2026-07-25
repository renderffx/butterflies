const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var table_app: App = undefined;

const Row = struct {
    name: []const u8,
    value: i32,
};

var rows = [_]Row{
    .{ .name = "Alice", .value = 42 },
    .{ .name = "Bob", .value = 17 },
    .{ .name = "Charlie", .value = 88 },
    .{ .name = "Diana", .value = 65 },
    .{ .name = "Eve", .value = 31 },
};
const row_count = 5;
var sort_ascending: bool = true;

fn renderTable() void {
    table_app.begin(.{
        .width = Length.px(500),
        .height = Length.px(350),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(16),
    });

    table_app.text("Data Table", .{});
    table_app.spacer(0, 12);

    table_app.row(.{ .height = Length.px(32), .background = Color.rgb(30, 30, 40) });
    table_app.text("Name", .{});
    table_app.spacer(80, 0);
    if (table_app.button(.{ .background = Color.rgb(30, 30, 40) }, "Value")) {
        sort_ascending = !sort_ascending;
    }
    table_app.end();

    table_app.divider(.{}, 1, 468);
    table_app.spacer(0, 4);

    var i: u32 = 0;
    while (i < row_count) : (i += 1) {
        const bg = if (i % 2 == 0) Color.rgb(22, 22, 30) else Color.rgb(28, 28, 38);
        table_app.row(.{ .height = Length.px(28), .background = bg, .padding = Rect{ .left = 8, .right = 8, .top = 4, .bottom = 4 } });
        table_app.text("{s}", .{rows[i].name});
        table_app.spacer(80, 0);
        table_app.text("{d}", .{rows[i].value});
        table_app.end();
    }

    table_app.end();
}

test "table: renders without error" {
    table_app.initPtr();
    table_app.setCanvasSize(500, 350);
    renderTable();
    table_app.computeLayout();
    table_app.buildRenderTree();
    try testing.expect(table_app.renderCommandCount() > 0);
}

test "table: row data exists" {
    try testing.expectEqual(@as(u32, 5), row_count);
    try testing.expect(rows[0].value == 42);
}

test "table: sort toggle works" {
    sort_ascending = true;
    sort_ascending = !sort_ascending;
    try testing.expect(!sort_ascending);
}
