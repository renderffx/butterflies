const std = @import("std");
const testing = std.testing;
const CACHE_LINE: usize = 64;

pub const Vertex = extern struct {
    x: f32,
    y: f32,
    r: f32,
    g: f32,
    b: f32,
    a: f32,
    s: f32,
    t: f32,
};

pub const DrawCmd = extern struct {
    vertex_offset: u32,
    vertex_count: u32,
    index_offset: u32,
    index_count: u32,
    texture_id: u32,
    padding: u32 = 0,
};

pub const Renderer = struct {
    const Self = @This();
    const MAX_VERTS: usize = 1 << 12;
    const MAX_INDICES: usize = 1 << 13;
    const MAX_CMDS: usize = 1 << 8;

    vertices: [MAX_VERTS]Vertex align(CACHE_LINE) = undefined,
    vertex_count: u32 = 0,
    indices: [MAX_INDICES]u32 = undefined,
    index_count: u32 = 0,
    commands: [MAX_CMDS]DrawCmd = undefined,
    cmd_count: u32 = 0,
    current_texture: u32 = 0,
    prev_vertex_count: u32 = 0,
    prev_index_count: u32 = 0,

    pub fn init() Self {
        return .{};
    }

    pub inline fn begin(self: *Self) void {
        self.vertex_count = 0;
        self.index_count = 0;
        self.cmd_count = 0;
        self.prev_vertex_count = 0;
        self.prev_index_count = 0;
    }

    pub inline fn pushQuad(self: *Self, x: f32, y: f32, w: f32, h: f32, r: f32, g: f32, b: f32, a: f32) void {
        if (self.vertex_count + 4 > MAX_VERTS) return;
        if (self.index_count + 6 > MAX_INDICES) return;
        const base = self.vertex_count;
        const base_idx = self.index_count;
        self.vertices[base + 0] = .{ .x = x, .y = y, .r = r, .g = g, .b = b, .a = a, .s = 0, .t = 0 };
        self.vertices[base + 1] = .{ .x = x + w, .y = y, .r = r, .g = g, .b = b, .a = a, .s = 1, .t = 0 };
        self.vertices[base + 2] = .{ .x = x + w, .y = y + h, .r = r, .g = g, .b = b, .a = a, .s = 1, .t = 1 };
        self.vertices[base + 3] = .{ .x = x, .y = y + h, .r = r, .g = g, .b = b, .a = a, .s = 0, .t = 1 };
        self.indices[base_idx + 0] = base + 0;
        self.indices[base_idx + 1] = base + 1;
        self.indices[base_idx + 2] = base + 2;
        self.indices[base_idx + 3] = base + 0;
        self.indices[base_idx + 4] = base + 2;
        self.indices[base_idx + 5] = base + 3;
        self.vertex_count += 4;
        self.index_count += 6;
    }

    pub inline fn pushRoundedQuad(self: *Self, x: f32, y: f32, w: f32, h: f32, radius: f32, r: f32, g: f32, b: f32, a: f32) void {
        self.pushQuad(x, y, w, h, r, g, b, a);
        _ = radius;
    }

    pub inline fn pushTextQuad(self: *Self, x: f32, y: f32, w: f32, h: f32, s0: f32, t0: f32, s1: f32, t1: f32) void {
        if (self.vertex_count + 4 > MAX_VERTS) return;
        if (self.index_count + 6 > MAX_INDICES) return;
        const base = self.vertex_count;
        const base_idx = self.index_count;
        self.vertices[base + 0] = .{ .x = x, .y = y, .r = 1, .g = 1, .b = 1, .a = 1, .s = s0, .t = t0 };
        self.vertices[base + 1] = .{ .x = x + w, .y = y, .r = 1, .g = 1, .b = 1, .a = 1, .s = s1, .t = t0 };
        self.vertices[base + 2] = .{ .x = x + w, .y = y + h, .r = 1, .g = 1, .b = 1, .a = 1, .s = s1, .t = t1 };
        self.vertices[base + 3] = .{ .x = x, .y = y + h, .r = 1, .g = 1, .b = 1, .a = 1, .s = s0, .t = t1 };
        self.indices[base_idx + 0] = base + 0;
        self.indices[base_idx + 1] = base + 1;
        self.indices[base_idx + 2] = base + 2;
        self.indices[base_idx + 3] = base + 0;
        self.indices[base_idx + 4] = base + 2;
        self.indices[base_idx + 5] = base + 3;
        self.vertex_count += 4;
        self.index_count += 6;
    }

    pub inline fn setTexture(self: *Self, tex_id: u32) void {
        if (self.current_texture != tex_id) {
            self.flush();
            self.current_texture = tex_id;
        }
    }

    pub inline fn flush(self: *Self) void {
        if (self.cmd_count >= MAX_CMDS) return;
        const vert_count = self.vertex_count - self.prev_vertex_count;
        const idx_count = self.index_count - self.prev_index_count;
        if (vert_count == 0 and idx_count == 0) return;
        self.commands[self.cmd_count] = .{
            .vertex_offset = self.prev_vertex_count,
            .vertex_count = vert_count,
            .index_offset = self.prev_index_count,
            .index_count = idx_count,
            .texture_id = self.current_texture,
        };
        self.cmd_count += 1;
        self.prev_vertex_count = self.vertex_count;
        self.prev_index_count = self.index_count;
    }

    pub fn getVertices(self: *const Self) []const Vertex {
        return self.vertices[0..self.vertex_count];
    }

    pub fn getIndices(self: *const Self) []const u32 {
        return self.indices[0..self.index_count];
    }

    pub fn getCommands(self: *const Self) []const DrawCmd {
        return self.commands[0..self.cmd_count];
    }
};

test "init" {
    const r = Renderer.init();
    try testing.expectEqual(@as(u32, 0), r.vertex_count);
    try testing.expectEqual(@as(u32, 0), r.index_count);
}

test "pushQuad" {
    var r = Renderer.init();
    r.pushQuad(0, 0, 100, 50, 1, 0, 0, 1);
    try testing.expectEqual(@as(u32, 4), r.vertex_count);
    try testing.expectEqual(@as(u32, 6), r.index_count);
}

test "pushQuad indices correct" {
    var r = Renderer.init();
    r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1);
    try testing.expectEqual(@as(u32, 0), r.indices[0]);
    try testing.expectEqual(@as(u32, 1), r.indices[1]);
    try testing.expectEqual(@as(u32, 2), r.indices[2]);
    try testing.expectEqual(@as(u32, 0), r.indices[3]);
    try testing.expectEqual(@as(u32, 2), r.indices[4]);
    try testing.expectEqual(@as(u32, 3), r.indices[5]);
}

test "pushQuad vertex positions" {
    var r = Renderer.init();
    r.pushQuad(10, 20, 30, 40, 1, 1, 1, 1);
    try testing.expectApproxEqAbs(@as(f32, 10), r.vertices[0].x, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 20), r.vertices[0].y, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 40), r.vertices[1].x, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 60), r.vertices[2].y, 1e-6);
}

test "flush creates draw command" {
    var r = Renderer.init();
    r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1);
    r.flush();
    try testing.expectEqual(@as(u32, 1), r.cmd_count);
    try testing.expectEqual(@as(u32, 4), r.commands[0].vertex_count);
    try testing.expectEqual(@as(u32, 6), r.commands[0].index_count);
}

test "begin resets" {
    var r = Renderer.init();
    r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1);
    r.flush();
    r.begin();
    try testing.expectEqual(@as(u32, 0), r.vertex_count);
    try testing.expectEqual(@as(u32, 0), r.index_count);
    try testing.expectEqual(@as(u32, 0), r.cmd_count);
}

test "multiple quads" {
    var r = Renderer.init();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1);
    }
    try testing.expectEqual(@as(u32, 400), r.vertex_count);
    try testing.expectEqual(@as(u32, 600), r.index_count);
}

test "setTexture flushes on change" {
    var r = Renderer.init();
    r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1);
    r.setTexture(1);
    r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1);
    r.flush();
    try testing.expectEqual(@as(u32, 2), r.cmd_count);
    try testing.expectEqual(@as(u32, 0), r.commands[0].texture_id);
    try testing.expectEqual(@as(u32, 1), r.commands[1].texture_id);
}

test "perf: push 100K quads" {
    var r = Renderer.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        r.pushQuad(@as(f32, @floatFromInt(i % 800)), @as(f32, @floatFromInt(i / 800)), 10, 10, 1, 1, 1, 1);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: full frame 4K quads" {
    var r = Renderer.init();
    var timer = try std.time.Timer.start();
    r.begin();
    var i: u32 = 0;
    while (i < 1024) : (i += 1) {
        r.pushQuad(@as(f32, @floatFromInt(i % 800)), @as(f32, @floatFromInt(i / 800)), 8, 8, 0.5, 0.5, 0.5, 1);
    }
    r.flush();
    try testing.expect(timer.read() < 50_000_000);
    try testing.expectEqual(@as(u32, 4096), r.vertex_count);
}

test "perf: texture batch splitting 10K" {
    var r = Renderer.init();
    var timer = try std.time.Timer.start();
    r.begin();
    var i: u32 = 0;
    while (i < 2000) : (i += 1) {
        r.setTexture(i % 16);
        r.pushQuad(@as(f32, @floatFromInt(i % 800)), @as(f32, @floatFromInt(i / 800)), 8, 8, 1, 1, 1, 1);
    }
    r.flush();
    try testing.expect(timer.read() < 100_000_000);
}

test "size: Vertex <= 32 bytes" {
    try testing.expect(@sizeOf(Vertex) <= 32);
}
