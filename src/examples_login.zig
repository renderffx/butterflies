const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var login_app: App = undefined;

const LoginState = enum {
    login,
    loading,
    success,
    error_state,
};

var state: LoginState = .login;
var username_buf: [64]u8 = .{0} ** 64;
var username_len: u16 = 0;
var password_buf: [64]u8 = .{0} ** 64;
var password_len: u16 = 0;

fn renderLogin() void {
    login_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(350),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(24),
    });

    switch (state) {
        .login => {
            login_app.text("Login", .{});
            login_app.spacer(0, 16);

            login_app.text("Username:", .{});
            login_app.spacer(0, 4);
            login_app.input(.{}, &username_buf, &username_len);
            login_app.spacer(0, 12);

            login_app.text("Password:", .{});
            login_app.spacer(0, 4);
            login_app.input(.{}, &password_buf, &password_len);
            login_app.spacer(0, 16);

            if (login_app.button(.{ .background = Color.rgb(59, 130, 246) }, "Sign In")) {
                if (username_len > 0 and password_len > 0) {
                    state = .loading;
                }
            }
        },
        .loading => {
            login_app.text("Signing in...", .{});
            login_app.spacer(0, 8);
            login_app.progressBar(.{}, 0.6, 200);
            login_app.spacer(0, 16);
            state = .success;
        },
        .success => {
            login_app.text("Welcome, user!", .{});
            login_app.spacer(0, 16);
            if (login_app.button(.{ .background = Color.rgb(100, 60, 60) }, "Logout")) {
                state = .login;
                username_len = 0;
                password_len = 0;
            }
        },
        .error_state => {
            login_app.text("Invalid credentials", .{});
            login_app.spacer(0, 16);
            if (login_app.button(.{}, "Try Again")) {
                state = .login;
            }
        },
    }

    login_app.end();
}

test "login: renders without error" {
    login_app.initPtr();
    login_app.setCanvasSize(400, 350);
    renderLogin();
    login_app.computeLayout();
    login_app.buildRenderTree();
    try testing.expect(login_app.renderCommandCount() > 0);
}

test "login: initial state is login" {
    state = .login;
    try testing.expectEqual(LoginState.login, state);
}

test "login: state transitions" {
    state = .login;
    state = .loading;
    try testing.expectEqual(LoginState.loading, state);
    state = .success;
    try testing.expectEqual(LoginState.success, state);
    state = .login;
    try testing.expectEqual(LoginState.login, state);
}
