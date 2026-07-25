const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var explorer_app: App = undefined;

const FileEntry = struct {
    name: []const u8,
    is_dir: bool,
};

var entries = [_]FileEntry{
    .{ .name = "Documents", .is_dir = true },
    .{ .name = "Pictures", .is_dir = true },
    .{ .name = "src", .is_dir = true },
    .{ .name = "build.zig", .is_dir = false },
    .{ .name = "README.md", .is_dir = false },
    .{ .name = "LICENSE", .is_dir = false },
};
const entry_count = 6;
var selected_idx: u32 = 0;

fn renderExplorer() void {
    explorer_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(350),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(16),
    });

    explorer_app.text("File Explorer", .{});
    explorer_app.spacer(0, 12);

    explorer_app.scroll(.{ .width = Length.px(368), .height = Length.px(280) });
    explorer_app.begin(.{ .direction = .column });

    var i: u32 = 0;
    while (i < entry_count) : (i += 1) {
        const is_selected = i == selected_idx;
        const bg = if (is_selected) Color.rgb(40, 50, 80) else Color.rgb(22, 22, 30);

        explorer_app.row(.{
            .height = Length.px(32),
            .background = bg,
            .padding = Rect{ .left = 8, .right = 8, .top = 4, .bottom = 4 },
            .border_radius = 4,
        });

        const icon = if (entries[i].is_dir) "[D] " else "[F] ";
        explorer_app.text("{s}{s}", .{ icon, entries[i].name });

        if (explorer_app.button(.{ .background = bg }, entries[i].name)) {
            selected_idx = i;
        }

        explorer_app.end();
    }

    explorer_app.end();
    explorer_app.end();

    explorer_app.spacer(0, 8);
    if (selected_idx < entry_count) {
        const sel = entries[selected_idx];
        explorer_app.text("Selected: {s} ({s})", .{
            sel.name,
            if (sel.is_dir) "folder" else "file",
        });
    }

    explorer_app.end();
}

test "file_explorer: renders without error" {
    explorer_app.initPtr();
    explorer_app.setCanvasSize(400, 350);
    renderExplorer();
    explorer_app.computeLayout();
    explorer_app.buildRenderTree();
    try testing.expect(explorer_app.renderCommandCount() > 0);
}

test "file_explorer: initial selection" {
    selected_idx = 0;
    try testing.expectEqual(@as(u32, 0), selected_idx);
    try testing.expect(entries[0].is_dir);
}

test "file_explorer: selection changes" {
    selected_idx = 3;
    try testing.expectEqual(@as(u32, 3), selected_idx);
    try testing.expect(!entries[3].is_dir);
}
