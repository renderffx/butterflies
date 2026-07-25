const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

const MAX_TODOS = 32;
const MAX_TODO_LEN = 64;

const TodoItem = struct {
    text: [MAX_TODO_LEN]u8 = undefined,
    text_len: u16 = 0,
    done: bool = false,
};

var todo_app: App = undefined;
var todos: [MAX_TODOS]TodoItem = undefined;
var todo_count: u32 = 0;

fn addTodo(text: []const u8) void {
    if (todo_count >= MAX_TODOS) return;
    const copy_len = @min(text.len, MAX_TODO_LEN);
    @memcpy(todos[todo_count].text[0..copy_len], text[0..copy_len]);
    todos[todo_count].text_len = @intCast(copy_len);
    todos[todo_count].done = false;
    todo_count += 1;
}

fn renderTodoList() void {
    todo_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(500),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(16),
    });

    todo_app.text("Todo List ({d} items)", .{todo_count});
    todo_app.spacer(0, 12);

    var i: u32 = 0;
    while (i < todo_count) : (i += 1) {
        const item = &todos[i];
        todo_app.row(.{
            .padding = Rect{ .top = 4, .right = 4, .bottom = 4, .left = 4 },
            .margin = Rect{ .bottom = 4 },
            .background = Color.rgb(28, 28, 38),
            .border_radius = 4,
        });

        if (item.done) {
            todo_app.text("[x] ", .{});
        } else {
            todo_app.text("[ ] ", .{});
        }

        if (item.text_len > 0) {
            todo_app.text("{s}", .{item.text[0..item.text_len]});
        }

        todo_app.end();
    }

    todo_app.end();
}

test "todo: add items" {
    todo_count = 0;
    addTodo("Buy groceries");
    addTodo("Write code");
    addTodo("Read docs");
    try testing.expectEqual(@as(u32, 3), todo_count);
    try testing.expect(std.mem.eql(u8, "Buy groceries", todos[0].text[0..todos[0].text_len]));
}

test "todo: toggle done" {
    todo_count = 0;
    addTodo("Task 1");
    try testing.expect(!todos[0].done);
    todos[0].done = true;
    try testing.expect(todos[0].done);
}

test "todo: max items" {
    todo_count = 0;
    var i: u32 = 0;
    while (i < MAX_TODOS + 5) : (i += 1) {
        addTodo("item");
    }
    try testing.expectEqual(@as(u32, MAX_TODOS), todo_count);
}

test "todo: renders without error" {
    todo_count = 0;
    addTodo("Test item");
    todo_app.initPtr();
    todo_app.setCanvasSize(400, 500);
    renderTodoList();
    todo_app.computeLayout();
    todo_app.buildRenderTree();
    try testing.expect(todo_app.renderCommandCount() > 0);
}
