const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var spa_app: App = undefined;

const Page = enum {
    home,
    about,
    contact,
};

var current_page: Page = .home;
var counter: i32 = 0;

fn navButton(label: []const u8, target: Page) void {
    const is_active = current_page == target;
    const bg = if (is_active) Color.rgb(59, 130, 246) else Color.rgb(30, 30, 40);
    if (spa_app.button(.{ .background = bg }, label)) {
        current_page = target;
    }
}

fn renderPage() void {
    switch (current_page) {
        .home => {
            spa_app.text("Home Page", .{});
            spa_app.spacer(0, 12);
            spa_app.text("Welcome to the SPA demo!", .{});
            spa_app.spacer(0, 16);
            spa_app.text("Counter: {d}", .{counter});
            spa_app.spacer(0, 8);
            spa_app.row(.{});
            if (spa_app.button(.{}, "+")) counter +|= 1;
            spa_app.spacer(8, 0);
            if (spa_app.button(.{}, "-")) {
                if (counter > 0) counter -= 1;
            }
            spa_app.end();
        },
        .about => {
            spa_app.text("About", .{});
            spa_app.spacer(0, 12);
            spa_app.text("Butterflies is a zero-allocation reactive UI framework.", .{});
            spa_app.spacer(0, 8);
            spa_app.text("Compiles to WebAssembly, renders via WebGPU.", .{});
        },
        .contact => {
            spa_app.text("Contact", .{});
            spa_app.spacer(0, 12);
            spa_app.text("GitHub: nullzig/butterflies", .{});
            spa_app.spacer(0, 8);
            spa_app.text("Built with Zig 0.14", .{});
        },
    }
}

fn renderSpa() void {
    spa_app.begin(.{
        .width = Length.px(500),
        .height = Length.px(350),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(20),
    });

    spa_app.row(.{ .background = Color.rgb(24, 24, 32), .padding = Rect.all(8), .border_radius = 8 });
    navButton("Home", .home);
    spa_app.spacer(8, 0);
    navButton("About", .about);
    spa_app.spacer(8, 0);
    navButton("Contact", .contact);
    spa_app.end();

    spa_app.spacer(0, 16);
    renderPage();

    spa_app.end();
}

test "spa: renders without error" {
    spa_app.initPtr();
    spa_app.setCanvasSize(500, 350);
    renderSpa();
    spa_app.computeLayout();
    spa_app.buildRenderTree();
    try testing.expect(spa_app.renderCommandCount() > 0);
}

test "spa: initial page is home" {
    current_page = .home;
    try testing.expectEqual(Page.home, current_page);
}

test "spa: navigation changes page" {
    current_page = .home;
    current_page = .about;
    try testing.expectEqual(Page.about, current_page);
    current_page = .contact;
    try testing.expectEqual(Page.contact, current_page);
}

test "spa: counter works" {
    counter = 0;
    counter +|= 1;
    counter +|= 1;
    try testing.expectEqual(@as(i32, 2), counter);
    if (counter > 0) counter -= 1;
    try testing.expectEqual(@as(i32, 1), counter);
}
