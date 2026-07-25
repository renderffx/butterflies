const std = @import("std");
const testing = std.testing;

pub const EventType = enum(u8) {
    click,
    keydown,
    keyup,
    mousemove,
    mousedown,
    mouseup,
    input,
    resize,
    scroll,
    wheel,
    focus,
    blur,
};

pub const Event = struct {
    event_type: EventType,
    target_id: u32 = 0,
    x: f32 = 0,
    y: f32 = 0,
    key_code: u32 = 0,
    char_code: u32 = 0,
    delta_x: f32 = 0,
    delta_y: f32 = 0,
    width: u32 = 0,
    height: u32 = 0,
};

pub const JsBridge = struct {
    const Self = @This();
    const MAX_EVENTS = 1 << 14; // 16K events
    const MAX_COMMANDS = 1 << 14;

    pub const CommandType = enum(u8) {
        create_element,
        set_attribute,
        remove_attribute,
        set_text,
        append_child,
        remove_child,
        set_style,
        requestAnimationFrame,
        log,
    };

    pub const Command = struct {
        cmd_type: CommandType,
        target_id: u32 = 0,
        arg0: u32 = 0,
        arg1: u32 = 0,
        float_arg0: f32 = 0,
        float_arg1: f32 = 0,
    };

    events: [MAX_EVENTS]Event = undefined,
    event_head: u32 = 0,
    event_count: u32 = 0,
    commands: [MAX_COMMANDS]Command = undefined,
    cmd_head: u32 = 0,
    cmd_count: u32 = 0,
    canvas_width: f32 = 0,
    canvas_height: f32 = 0,
    device_pixel_ratio: f32 = 1.0,

    pub fn init() Self {
        return .{};
    }

    pub fn pushEvent(self: *Self, event: Event) void {
        if (self.event_count >= MAX_EVENTS) return;
        self.events[(self.event_head + self.event_count) % MAX_EVENTS] = event;
        self.event_count += 1;
    }

    pub fn popEvent(self: *Self) ?Event {
        if (self.event_count == 0) return null;
        const e = self.events[self.event_head];
        self.event_head = (self.event_head + 1) % MAX_EVENTS;
        self.event_count -= 1;
        return e;
    }

    pub fn pushCommand(self: *Self, cmd: Command) void {
        if (self.cmd_count >= MAX_COMMANDS) return;
        self.commands[(self.cmd_head + self.cmd_count) % MAX_COMMANDS] = cmd;
        self.cmd_count += 1;
    }

    pub fn popCommand(self: *Self) ?Command {
        if (self.cmd_count == 0) return null;
        const c = self.commands[self.cmd_head];
        self.cmd_head = (self.cmd_head + 1) % MAX_COMMANDS;
        self.cmd_count -= 1;
        return c;
    }

    pub fn setCanvasSize(self: *Self, w: f32, h: f32, dpr: f32) void {
        self.canvas_width = w;
        self.canvas_height = h;
        self.device_pixel_ratio = dpr;
    }

    pub fn createElement(self: *Self, tag_id: u32) void {
        self.pushCommand(.{ .cmd_type = .create_element, .target_id = tag_id });
    }

    pub fn setAttribute(self: *Self, elem_id: u32, attr_id: u32, value_id: u32) void {
        self.pushCommand(.{ .cmd_type = .set_attribute, .target_id = elem_id, .arg0 = attr_id, .arg1 = value_id });
    }

    pub fn setText(self: *Self, elem_id: u32, text_id: u32) void {
        self.pushCommand(.{ .cmd_type = .set_text, .target_id = elem_id, .arg0 = text_id });
    }

    pub fn requestFrame(self: *Self) void {
        self.pushCommand(.{ .cmd_type = .requestAnimationFrame });
    }

    pub fn clearEvents(self: *Self) void {
        self.event_head = 0;
        self.event_count = 0;
    }

    pub fn clearCommands(self: *Self) void {
        self.cmd_head = 0;
        self.cmd_count = 0;
    }
};

test "init" {
    const bridge = JsBridge.init();
    try testing.expectEqual(@as(u32, 0), bridge.event_count);
    try testing.expectEqual(@as(u32, 0), bridge.cmd_count);
}

test "push and pop event" {
    var bridge = JsBridge.init();
    bridge.pushEvent(.{ .event_type = .click, .x = 100, .y = 200 });
    bridge.pushEvent(.{ .event_type = .keydown, .key_code = 65 });
    const e1 = bridge.popEvent();
    try testing.expect(e1 != null);
    try testing.expectEqual(EventType.click, e1.?.event_type);
    try testing.expectApproxEqAbs(@as(f32, 200), e1.?.y, 1e-6);
}

test "push and pop command" {
    var bridge = JsBridge.init();
    bridge.pushCommand(.{ .cmd_type = .create_element, .target_id = 1 });
    bridge.pushCommand(.{ .cmd_type = .set_attribute, .target_id = 1, .arg0 = 2, .arg1 = 3 });
    const c1 = bridge.popCommand();
    try testing.expect(c1 != null);
    try testing.expectEqual(JsBridge.CommandType.create_element, c1.?.cmd_type);
}

test "setCanvasSize" {
    var bridge = JsBridge.init();
    bridge.setCanvasSize(1920, 1080, 2.0);
    try testing.expectApproxEqAbs(@as(f32, 1920), bridge.canvas_width, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 2.0), bridge.device_pixel_ratio, 1e-6);
}

test "createElement helper" {
    var bridge = JsBridge.init();
    bridge.createElement(42);
    try testing.expectEqual(@as(u32, 1), bridge.cmd_count);
    try testing.expectEqual(JsBridge.CommandType.create_element, bridge.commands[0].cmd_type);
    try testing.expectEqual(@as(u32, 42), bridge.commands[0].target_id);
}

test "clearEvents" {
    var bridge = JsBridge.init();
    bridge.pushEvent(.{ .event_type = .click });
    bridge.pushEvent(.{ .event_type = .click });
    bridge.clearEvents();
    try testing.expectEqual(@as(u32, 0), bridge.event_count);
}

test "clearCommands" {
    var bridge = JsBridge.init();
    bridge.pushCommand(.{ .cmd_type = .log });
    bridge.clearCommands();
    try testing.expectEqual(@as(u32, 0), bridge.cmd_count);
}

test "FIFO order preserved for events" {
    var bridge = JsBridge.init();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        bridge.pushEvent(.{ .event_type = .click, .x = @as(f32, @floatFromInt(i)) });
    }
    var j: u32 = 0;
    while (j < 100) : (j += 1) {
        const e = bridge.popEvent().?;
        try testing.expectApproxEqAbs(@as(f32, @floatFromInt(j)), e.x, 1e-6);
    }
    try testing.expect(bridge.popEvent() == null);
}

test "FIFO order preserved for commands" {
    var bridge = JsBridge.init();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        bridge.pushCommand(.{ .cmd_type = .set_text, .target_id = i });
    }
    var j: u32 = 0;
    while (j < 100) : (j += 1) {
        const c = bridge.popCommand().?;
        try testing.expectEqual(j, c.target_id);
    }
    try testing.expect(bridge.popCommand() == null);
}

test "overflow silently drops events" {
    var bridge = JsBridge.init();
    var i: u32 = 0;
    while (i < JsBridge.MAX_EVENTS + 100) : (i += 1) {
        bridge.pushEvent(.{ .event_type = .click });
    }
    try testing.expectEqual(JsBridge.MAX_EVENTS, bridge.event_count);
}

test "perf: 100K events" {
    var bridge = JsBridge.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        bridge.pushEvent(.{ .event_type = .click, .x = @as(f32, @floatFromInt(i)) });
        _ = bridge.popEvent();
    }
    try testing.expect(timer.read() < 50_000_000);
}

test "perf: 100K commands" {
    var bridge = JsBridge.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        bridge.pushCommand(.{ .cmd_type = .set_text, .target_id = i });
        _ = bridge.popCommand();
    }
    try testing.expect(timer.read() < 50_000_000);
}
