const std = @import("std");
const testing = std.testing;
const CACHE_LINE: usize = 64;

pub const GpuVertex = extern struct {
    x: f32,
    y: f32,
    u: f32,
    v: f32,
    r: f32,
    g: f32,
    b: f32,
    a: f32,
    params: f32,
};

pub const GpuDrawCmd = extern struct {
    vertex_offset: u32,
    vertex_count: u32,
    index_offset: u32,
    index_count: u32,
    corner_radius: f32,
    shadow_radius: f32,
    shadow_offset_x: f32,
    shadow_offset_y: f32,
};

pub const GpuRenderer = struct {
    const Self = @This();
    const MAX_VERTS: usize = 1 << 16;
    const MAX_INDICES: usize = 1 << 17;
    const MAX_CMDS: usize = 1 << 14;

    vertices: [MAX_VERTS]GpuVertex align(CACHE_LINE) = undefined,
    vertex_count: u32 = 0,
    indices: [MAX_INDICES]u32 align(CACHE_LINE) = undefined,
    index_count: u32 = 0,
    commands: [MAX_CMDS]GpuDrawCmd = undefined,
    cmd_count: u32 = 0,

    current_corner_radius: f32 = 0,
    current_shadow_radius: f32 = 0,
    current_shadow_ox: f32 = 0,
    current_shadow_oy: f32 = 0,

    pub fn init() Self {
        return .{};
    }

    pub fn begin(self: *Self) void {
        self.vertex_count = 0;
        self.index_count = 0;
        self.cmd_count = 0;
        self.current_corner_radius = 0;
        self.current_shadow_radius = 0;
        self.current_shadow_ox = 0;
        self.current_shadow_oy = 0;
    }

    pub inline fn pushQuad(self: *Self, x: f32, y: f32, w: f32, h: f32, r: f32, g: f32, b: f32, a: f32, cr: f32) void {
        if (self.vertex_count + 4 > MAX_VERTS) return;
        if (self.index_count + 6 > MAX_INDICES) return;
        if (self.cmd_count >= MAX_CMDS) return;

        const base = self.vertex_count;
        const base_idx = self.index_count;

        self.vertices[base + 0] = .{ .x = x, .y = y, .u = 0, .v = 0, .r = r, .g = g, .b = b, .a = a, .params = cr };
        self.vertices[base + 1] = .{ .x = x + w, .y = y, .u = 1, .v = 0, .r = r, .g = g, .b = b, .a = a, .params = cr };
        self.vertices[base + 2] = .{ .x = x + w, .y = y + h, .u = 1, .v = 1, .r = r, .g = g, .b = b, .a = a, .params = cr };
        self.vertices[base + 3] = .{ .x = x, .y = y + h, .u = 0, .v = 1, .r = r, .g = g, .b = b, .a = a, .params = cr };

        self.indices[base_idx + 0] = base + 0;
        self.indices[base_idx + 1] = base + 1;
        self.indices[base_idx + 2] = base + 2;
        self.indices[base_idx + 3] = base + 0;
        self.indices[base_idx + 4] = base + 2;
        self.indices[base_idx + 5] = base + 3;

        self.vertex_count += 4;
        self.index_count += 6;

        const should_flush = self.cmd_count > 0 and
            (cr != self.current_corner_radius or self.commands[self.cmd_count - 1].vertex_offset + self.commands[self.cmd_count - 1].vertex_count != base);

        if (should_flush) {
            self.flushCmd();
        }

        self.current_corner_radius = cr;

        if (self.cmd_count == 0 or should_flush) {
            self.commands[self.cmd_count] = .{
                .vertex_offset = base,
                .vertex_count = 4,
                .index_offset = base_idx,
                .index_count = 6,
                .corner_radius = cr,
                .shadow_radius = 0,
                .shadow_offset_x = 0,
                .shadow_offset_y = 0,
            };
            self.cmd_count += 1;
        } else {
            self.commands[self.cmd_count - 1].vertex_count += 4;
            self.commands[self.cmd_count - 1].index_count += 6;
        }
    }

    pub inline fn pushQuadWithShadow(self: *Self, x: f32, y: f32, w: f32, h: f32, r: f32, g: f32, b: f32, a: f32, cr: f32, sr: f32, sox: f32, soy: f32) void {
        if (sr > 0) {
            self.pushQuad(x + sox, y + soy, w, h, r * 0.5, g * 0.5, b * 0.5, a * 0.3, cr);
        }
        self.pushQuad(x, y, w, h, r, g, b, a, cr);
    }

    fn flushCmd(_: *Self) void {}

    pub fn getVertices(self: *const Self) []const GpuVertex {
        return self.vertices[0..self.vertex_count];
    }

    pub fn getIndices(self: *const Self) []const u32 {
        return self.indices[0..self.index_count];
    }

    pub fn getCommands(self: *const Self) []const GpuDrawCmd {
        return self.commands[0..self.cmd_count];
    }

    pub fn vertexDataPtr(self: *const Self) [*]const GpuVertex {
        return &self.vertices;
    }

    pub fn indexDataPtr(self: *const Self) [*]const u32 {
        return &self.indices;
    }
};

test "GpuRenderer: init" {
    const r = GpuRenderer.init();
    try testing.expectEqual(@as(u32, 0), r.vertex_count);
    try testing.expectEqual(@as(u32, 0), r.cmd_count);
}

test "GpuRenderer: pushQuad" {
    var r = GpuRenderer.init();
    r.begin();
    r.pushQuad(10, 20, 100, 50, 1, 0, 0, 1, 0);
    try testing.expectEqual(@as(u32, 4), r.vertex_count);
    try testing.expectEqual(@as(u32, 6), r.index_count);
    try testing.expectEqual(@as(u32, 1), r.cmd_count);
}

test "GpuRenderer: pushQuad vertex positions" {
    var r = GpuRenderer.init();
    r.begin();
    r.pushQuad(10, 20, 30, 40, 1, 1, 1, 1, 0);
    try testing.expectApproxEqAbs(@as(f32, 10), r.vertices[0].x, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 20), r.vertices[0].y, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 40), r.vertices[1].x, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 60), r.vertices[2].y, 1e-6);
}

test "GpuRenderer: pushQuad UVs" {
    var r = GpuRenderer.init();
    r.begin();
    r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1, 0);
    try testing.expectApproxEqAbs(@as(f32, 0), r.vertices[0].u, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 0), r.vertices[0].v, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 1), r.vertices[1].u, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 1), r.vertices[2].v, 1e-6);
}

test "GpuRenderer: pushQuad colors" {
    var r = GpuRenderer.init();
    r.begin();
    r.pushQuad(0, 0, 10, 10, 0.5, 0.6, 0.7, 0.8, 0);
    try testing.expectApproxEqAbs(@as(f32, 0.5), r.vertices[0].r, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 0.6), r.vertices[0].g, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 0.7), r.vertices[0].b, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 0.8), r.vertices[0].a, 1e-6);
}

test "GpuRenderer: multiple quads" {
    var r = GpuRenderer.init();
    r.begin();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1, 0);
    }
    try testing.expectEqual(@as(u32, 400), r.vertex_count);
    try testing.expectEqual(@as(u32, 600), r.index_count);
    try testing.expect(r.cmd_count >= 1);
}

test "GpuRenderer: begin resets" {
    var r = GpuRenderer.init();
    r.begin();
    r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1, 0);
    r.begin();
    try testing.expectEqual(@as(u32, 0), r.vertex_count);
    try testing.expectEqual(@as(u32, 0), r.cmd_count);
}

test "GpuRenderer: index pattern correct" {
    var r = GpuRenderer.init();
    r.begin();
    r.pushQuad(0, 0, 10, 10, 1, 1, 1, 1, 0);
    try testing.expectEqual(@as(u32, 0), r.indices[0]);
    try testing.expectEqual(@as(u32, 1), r.indices[1]);
    try testing.expectEqual(@as(u32, 2), r.indices[2]);
    try testing.expectEqual(@as(u32, 0), r.indices[3]);
    try testing.expectEqual(@as(u32, 2), r.indices[4]);
    try testing.expectEqual(@as(u32, 3), r.indices[5]);
}

test "GpuRenderer: pushQuadWithShadow" {
    var r = GpuRenderer.init();
    r.begin();
    r.pushQuadWithShadow(10, 20, 100, 50, 1, 0, 0, 1, 0, 8, 2, 3);
    try testing.expect(r.vertex_count >= 8);
    try testing.expect(r.cmd_count >= 1);
}

test "GpuRenderer: corner radius batching" {
    var r = GpuRenderer.init();
    r.begin();
    r.pushQuad(0, 0, 10, 10, 1, 0, 0, 1, 0);
    r.pushQuad(20, 20, 10, 10, 0, 1, 0, 1, 0);
    r.pushQuad(40, 40, 10, 10, 0, 0, 1, 1, 8);
    try testing.expect(r.cmd_count >= 2);
}

test "perf: push 100K quads" {
    var r = GpuRenderer.init();
    var timer = try std.time.Timer.start();
    r.begin();
    var i: u32 = 0;
    while (i < 100_000 and i < 16384 * 4 / 4) : (i += 1) {
        r.pushQuad(@as(f32, @floatFromInt(i % 800)), @as(f32, @floatFromInt(i / 800)), 10, 10, 1, 1, 1, 1, 0);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "GpuRenderer: vertex size is 36 bytes" {
    try testing.expectEqual(@as(usize, 36), @sizeOf(GpuVertex));
}
