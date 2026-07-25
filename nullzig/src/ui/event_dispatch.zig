const std = @import("std");
const testing = std.testing;
const component_mod = @import("component.zig");
const layout_mod = @import("layout.zig");

const CACHE_LINE: usize = 64;

pub const EventType = enum(u8) {
    click,
    mouse_down,
    mouse_up,
    mouse_move,
    hover_enter,
    hover_exit,
    focus_enter,
    focus_exit,
    key_down,
    key_up,
    resize,
    scroll,
};

pub const UiEvent = extern struct {
    event_type: EventType,
    target_id: component_mod.EntityId,
    bubble_id: component_mod.EntityId = component_mod.INVALID_ENTITY,
    x: f32 = 0,
    y: f32 = 0,
    delta_x: f32 = 0,
    delta_y: f32 = 0,
    key_code: u32 = 0,
    modifiers: u8 = 0,
};

pub const EventHandler = *const fn (ctx: *anyopaque, event: UiEvent) void;

pub const EventDispatch = struct {
    const Self = @This();
    const MAX_LISTENERS = 1024;
    const MAX_EVENT_QUEUE = 4096;

    listeners: [MAX_LISTENERS]ListenerEntry align(CACHE_LINE) = undefined,
    listener_count: u32 = 0,
    event_queue: [MAX_EVENT_QUEUE]UiEvent align(CACHE_LINE) = undefined,
    event_head: u32 = 0,
    event_count: u32 = 0,
    hover_entity: component_mod.EntityId = component_mod.INVALID_ENTITY,
    focus_entity: component_mod.EntityId = component_mod.INVALID_ENTITY,

    const ListenerEntry = struct {
        entity_id: component_mod.EntityId,
        event_type: EventType,
        handler: EventHandler,
        ctx: *anyopaque,
    };

    pub fn init() Self {
        return .{};
    }

    pub fn register(self: *Self, entity_id: component_mod.EntityId, etype: EventType, handler: EventHandler, ctx: *anyopaque) void {
        if (self.listener_count >= MAX_LISTENERS) return;
        self.listeners[self.listener_count] = .{
            .entity_id = entity_id,
            .event_type = etype,
            .handler = handler,
            .ctx = ctx,
        };
        self.listener_count += 1;
    }

    pub fn unregister(self: *Self, entity_id: component_mod.EntityId, etype: EventType) void {
        var i: u32 = 0;
        while (i < self.listener_count) {
            if (self.listeners[i].entity_id == entity_id and self.listeners[i].event_type == etype) {
                self.listeners[i] = self.listeners[self.listener_count - 1];
                self.listener_count -|= 1;
            } else {
                i += 1;
            }
        }
    }

    pub fn pushEvent(self: *Self, event: UiEvent) void {
        if (self.event_count >= MAX_EVENT_QUEUE) return;
        self.event_queue[(self.event_head + self.event_count) % MAX_EVENT_QUEUE] = event;
        self.event_count += 1;
    }

    pub fn popEvent(self: *Self) ?UiEvent {
        if (self.event_count == 0) return null;
        const e = self.event_queue[self.event_head];
        self.event_head = (self.event_head + 1) % MAX_EVENT_QUEUE;
        self.event_count -= 1;
        return e;
    }

    pub fn dispatch(self: *Self, components: *const component_mod.ComponentStore, event: UiEvent) void {
        var e = event;
        var current: ?component_mod.EntityId = event.target_id;
        while (current) |cid| {
            e.bubble_id = cid;
            self.notifyListeners(cid, e);
            current = if (components.parent[cid] != component_mod.INVALID_ENTITY)
                components.parent[cid]
            else
                null;
        }
    }

    fn notifyListeners(self: *Self, entity_id: component_mod.EntityId, event: UiEvent) void {
        var i: u32 = 0;
        while (i < self.listener_count) : (i += 1) {
            const l = &self.listeners[i];
            if (l.entity_id == entity_id and l.event_type == event.event_type) {
                l.handler(l.ctx, event);
            }
        }
    }

    pub fn processQueue(self: *Self, components: *const component_mod.ComponentStore) void {
        while (self.popEvent()) |event| {
            self.dispatch(components, event);
        }
    }

    pub fn hitTest(self: *Self, layout: *const layout_mod.LayoutEngine, root_id: layout_mod.LayoutId, px: f32, py: f32) ?component_mod.EntityId {
        _ = self;
        const hit = layout.hitTest(root_id, px, py);
        return hit;
    }

    pub fn updateHover(self: *Self, new_hover: component_mod.EntityId, components: *const component_mod.ComponentStore) void {
        if (self.hover_entity != new_hover) {
            if (self.hover_entity != component_mod.INVALID_ENTITY) {
                self.dispatch(components, .{
                    .event_type = .hover_exit,
                    .target_id = self.hover_entity,
                });
            }
            if (new_hover != component_mod.INVALID_ENTITY) {
                self.dispatch(components, .{
                    .event_type = .hover_enter,
                    .target_id = new_hover,
                });
            }
            self.hover_entity = new_hover;
        }
    }

    pub fn setFocus(self: *Self, new_focus: component_mod.EntityId, components: *const component_mod.ComponentStore) void {
        if (self.focus_entity != new_focus) {
            if (self.focus_entity != component_mod.INVALID_ENTITY) {
                self.dispatch(components, .{
                    .event_type = .focus_exit,
                    .target_id = self.focus_entity,
                });
            }
            if (new_focus != component_mod.INVALID_ENTITY) {
                self.dispatch(components, .{
                    .event_type = .focus_enter,
                    .target_id = new_focus,
                });
            }
            self.focus_entity = new_focus;
        }
    }

    pub fn clearEvents(self: *Self) void {
        self.event_head = 0;
        self.event_count = 0;
    }
};

test "EventDispatch: init" {
    const ed = EventDispatch.init();
    try testing.expectEqual(@as(u32, 0), ed.listener_count);
    try testing.expectEqual(@as(u32, 0), ed.event_count);
}

test "EventDispatch: push and pop event" {
    var ed = EventDispatch.init();
    ed.pushEvent(.{ .event_type = .click, .target_id = 1, .x = 100, .y = 200 });
    ed.pushEvent(.{ .event_type = .mouse_move, .target_id = 2 });

    const e1 = ed.popEvent();
    try testing.expect(e1 != null);
    try testing.expectEqual(EventType.click, e1.?.event_type);
    try testing.expectApproxEqAbs(@as(f32, 100), e1.?.x, 1e-6);

    const e2 = ed.popEvent();
    try testing.expect(e2 != null);
    try testing.expectEqual(EventType.mouse_move, e2.?.event_type);

    try testing.expect(ed.popEvent() == null);
}

test "EventDispatch: register and unregister" {
    var ed = EventDispatch.init();
    var dummy: u32 = 0;
    ed.register(1, .click, @ptrCast(&struct {
        fn handler(_: *anyopaque, _: UiEvent) void {}
    }.handler), &dummy);
    try testing.expectEqual(@as(u32, 1), ed.listener_count);
    ed.unregister(1, .click);
    try testing.expectEqual(@as(u32, 0), ed.listener_count);
}

test "EventDispatch: hover enter/exit" {
    var ed = EventDispatch.init();
    var ss = @import("style.zig").StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const e1 = cs.create(.container);
    const e2 = cs.create(.container);

    ed.updateHover(e1, &cs);
    try testing.expectEqual(e1, ed.hover_entity);

    ed.updateHover(e2, &cs);
    try testing.expectEqual(e2, ed.hover_entity);
    try testing.expect(ed.hover_entity != e1);
}

test "EventDispatch: focus" {
    var ed = EventDispatch.init();
    var ss = @import("style.zig").StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const e1 = cs.create(.container);
    ed.setFocus(e1, &cs);
    try testing.expectEqual(e1, ed.focus_entity);
}

test "EventDispatch: dispatch calls listener" {
    var ed = EventDispatch.init();
    var ss = @import("style.zig").StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const e1 = cs.create(.button);

    var called = false;

    const Ctx = struct {
        flag: *bool,
    };
    var ctx = Ctx{ .flag = &called };

    ed.register(e1, .click, @ptrCast(&struct {
        fn handler(c: *anyopaque, _: UiEvent) void {
            const casted: *Ctx = @ptrCast(@alignCast(c));
            casted.flag.* = true;
        }
    }.handler), &ctx);

    ed.dispatch(&cs, .{ .event_type = .click, .target_id = e1 });
    try testing.expect(called);
}

test "EventDispatch: dispatch bubbles to parent" {
    var ed = EventDispatch.init();
    var ss = @import("style.zig").StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const parent = cs.create(.container);
    const child = cs.create(.button);
    cs.addChild(parent, child);

    var parent_called = false;
    var child_called = false;

    const ParentCtx = struct {
        flag: *bool,
    };
    const ChildCtx = struct {
        flag: *bool,
    };
    var pctx = ParentCtx{ .flag = &parent_called };
    var cctx = ChildCtx{ .flag = &child_called };

    ed.register(child, .click, @ptrCast(&struct {
        fn handler(c: *anyopaque, _: UiEvent) void {
            const casted: *ChildCtx = @ptrCast(@alignCast(c));
            casted.flag.* = true;
        }
    }.handler), &cctx);

    ed.register(parent, .click, @ptrCast(&struct {
        fn handler(c: *anyopaque, _: UiEvent) void {
            const casted: *ParentCtx = @ptrCast(@alignCast(c));
            casted.flag.* = true;
        }
    }.handler), &pctx);

    ed.dispatch(&cs, .{ .event_type = .click, .target_id = child });
    try testing.expect(child_called);
    try testing.expect(parent_called);
}

test "EventDispatch: processQueue processes all events" {
    var ed = EventDispatch.init();
    var ss = @import("style.zig").StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const e1 = cs.create(.button);

    var count: u32 = 0;
    const CounterCtx = struct {
        count: *u32,
    };
    var cctx = CounterCtx{ .count = &count };

    ed.register(e1, .click, @ptrCast(&struct {
        fn handler(c: *anyopaque, _: UiEvent) void {
            const casted: *CounterCtx = @ptrCast(@alignCast(c));
            casted.count.* += 1;
        }
    }.handler), &cctx);

    ed.pushEvent(.{ .event_type = .click, .target_id = e1 });
    ed.pushEvent(.{ .event_type = .click, .target_id = e1 });
    ed.pushEvent(.{ .event_type = .click, .target_id = e1 });

    ed.processQueue(&cs);
    try testing.expectEqual(@as(u32, 3), count);
    try testing.expectEqual(@as(u32, 0), ed.event_count);
}

test "EventDispatch: hitTest delegates to layout" {
    var ed = EventDispatch.init();
    var ss = @import("style.zig").StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);

    const sid = ss.alloc();
    const lid = le.alloc(sid);
    le.nodes[lid].rect = .{ .x = 10, .y = 10, .w = 100, .h = 50 };

    const hit = ed.hitTest(&le, lid, 50, 30);
    try testing.expect(hit != null);
    try testing.expectEqual(lid, hit.?);

    const miss = ed.hitTest(&le, lid, 200, 200);
    try testing.expect(miss == null);
}

test "perf: push/pop 100K events" {
    var ed = EventDispatch.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        ed.pushEvent(.{ .event_type = .click, .target_id = i });
        _ = ed.popEvent();
    }
    try testing.expect(timer.read() < 100_000_000);
}
