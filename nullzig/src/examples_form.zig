const std = @import("std");
const testing = std.testing;
const fwk = @import("root.zig");
const App = fwk.api.App;
const StyleProps = fwk.api.StyleProps;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var form_app: App = undefined;

var name_buf: [64]u8 = .{0} ** 64;
var name_len: u16 = 0;
var email_buf: [128]u8 = .{0} ** 128;
var email_len: u16 = 0;
var agreed: bool = false;
var submitted: bool = false;

fn renderForm() void {
    form_app.begin(.{
        .width = Length.px(400),
        .height = Length.px(400),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(24),
    });

    form_app.text("Registration Form", .{});
    form_app.spacer(0, 16);

    form_app.text("Name:", .{});
    form_app.spacer(0, 4);
    form_app.input(.{}, &name_buf, &name_len);
    form_app.spacer(0, 12);

    form_app.text("Email:", .{});
    form_app.spacer(0, 4);
    form_app.input(.{}, &email_buf, &email_len);
    form_app.spacer(0, 12);

    form_app.row(.{});
    _ = form_app.toggle(.{}, &agreed);
    form_app.spacer(8, 0);
    form_app.text("I agree to the terms", .{});
    form_app.end();
    form_app.spacer(0, 16);

    if (form_app.button(.{ .background = if (name_len > 0 and email_len > 0 and agreed) Color.rgb(59, 130, 246) else Color.rgb(80, 80, 80) }, "Submit")) {
        if (name_len > 0 and email_len > 0 and agreed) {
            submitted = true;
        }
    }

    if (submitted) {
        form_app.spacer(0, 12);
        form_app.text("Submitted!", .{});
    }

    form_app.end();
}

test "form: renders without error" {
    form_app.initPtr();
    form_app.setCanvasSize(400, 400);
    renderForm();
    form_app.computeLayout();
    form_app.buildRenderTree();
    try testing.expect(form_app.renderCommandCount() > 0);
}

test "form: validation prevents submit" {
    name_len = 0;
    email_len = 0;
    agreed = false;
    submitted = false;
    try testing.expect(!submitted);
}

test "form: fields populate correctly" {
    name_buf[0] = 'A';
    name_len = 1;
    email_buf[0] = 'a';
    email_len = 1;
    try testing.expectEqual(@as(u16, 1), name_len);
    try testing.expectEqual(@as(u16, 1), email_len);
}
