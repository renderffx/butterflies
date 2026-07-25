const std = @import("std");
const testing = std.testing;
const math = std.math;

pub fn Vec2(comptime T: type) type {
    return extern struct {
        const Self = @This();
        const V = @Vector(2, T);
        x: T align(@alignOf(T)) = 0,
        y: T = 0,

        pub inline fn splat(v: T) Self {
            const vec: V = @splat(v);
            return vecToSelf(vec);
        }

        pub inline fn init(x: T, y: T) Self {
            return .{ .x = x, .y = y };
        }

        pub inline fn toVec(self: Self) V {
            return .{ self.x, self.y };
        }

        pub inline fn vecToSelf(v: V) Self {
            return .{ .x = v[0], .y = v[1] };
        }

        pub inline fn add(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() + b.toVec());
        }

        pub inline fn sub(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() - b.toVec());
        }

        pub inline fn mul(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() * b.toVec());
        }

        pub inline fn scale(a: Self, s: T) Self {
            return vecToSelf(a.toVec() * @as(V, @splat(s)));
        }

        pub inline fn dot(a: Self, b: Self) T {
            const prod = a.toVec() * b.toVec();
            return prod[0] + prod[1];
        }

        pub inline fn lenSq(a: Self) T {
            return a.dot(a);
        }

        pub inline fn len(a: Self) T {
            return @sqrt(a.lenSq());
        }

        pub inline fn normalize(a: Self) Self {
            const l = a.len();
            if (l == 0) return a;
            return a.scale(1.0 / l);
        }

        pub inline fn lerp(a: Self, b: Self, t: T) Self {
            const av = a.toVec();
            const bv = b.toVec();
            const diff = bv - av;
            return vecToSelf(av + diff * @as(V, @splat(t)));
        }

        pub inline fn dist(a: Self, b: Self) T {
            return a.sub(b).len();
        }

        pub inline fn distSq(a: Self, b: Self) T {
            return a.sub(b).lenSq();
        }

        pub inline fn min(a: Self, b: Self) Self {
            return vecToSelf(@min(a.toVec(), b.toVec()));
        }

        pub inline fn max(a: Self, b: Self) Self {
            return vecToSelf(@max(a.toVec(), b.toVec()));
        }

        pub inline fn clamp(v: Self, lo: Self, hi: Self) Self {
            return max(lo, min(hi, v));
        }

        pub inline fn negate(a: Self) Self {
            return vecToSelf(-a.toVec());
        }

        pub inline fn eq(a: Self, b: Self) bool {
            const cmp = a.toVec() == b.toVec();
            return cmp[0] and cmp[1];
        }

        pub fn zero() Self {
            return .{};
        }

        pub fn one() Self {
            return splat(1);
        }
    };
}

pub fn Vec3(comptime T: type) type {
    return extern struct {
        const Self = @This();
        const V = @Vector(3, T);
        x: T align(@alignOf(T)) = 0,
        y: T = 0,
        z: T = 0,

        pub inline fn splat(v: T) Self {
            const vec: V = @splat(v);
            return vecToSelf(vec);
        }

        pub inline fn init(x: T, y: T, z: T) Self {
            return .{ .x = x, .y = y, .z = z };
        }

        pub inline fn toVec(self: Self) V {
            return .{ self.x, self.y, self.z };
        }

        pub inline fn vecToSelf(v: V) Self {
            return .{ .x = v[0], .y = v[1], .z = v[2] };
        }

        pub inline fn add(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() + b.toVec());
        }

        pub inline fn sub(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() - b.toVec());
        }

        pub inline fn mul(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() * b.toVec());
        }

        pub inline fn scale(a: Self, s: T) Self {
            return vecToSelf(a.toVec() * @as(V, @splat(s)));
        }

        pub inline fn dot(a: Self, b: Self) T {
            const prod = a.toVec() * b.toVec();
            return prod[0] + prod[1] + prod[2];
        }

        pub inline fn cross(a: Self, b: Self) Self {
            return .{
                .x = a.y * b.z - a.z * b.y,
                .y = a.z * b.x - a.x * b.z,
                .z = a.x * b.y - a.y * b.x,
            };
        }

        pub inline fn lenSq(a: Self) T {
            return a.dot(a);
        }

        pub inline fn len(a: Self) T {
            return @sqrt(a.lenSq());
        }

        pub inline fn normalize(a: Self) Self {
            const l = a.len();
            if (l == 0) return a;
            return a.scale(1.0 / l);
        }

        pub inline fn lerp(a: Self, b: Self, t: T) Self {
            const av = a.toVec();
            const bv = b.toVec();
            const diff = bv - av;
            return vecToSelf(av + diff * @as(V, @splat(t)));
        }

        pub inline fn dist(a: Self, b: Self) T {
            return a.sub(b).len();
        }

        pub inline fn distSq(a: Self, b: Self) T {
            return a.sub(b).lenSq();
        }

        pub inline fn min(a: Self, b: Self) Self {
            return vecToSelf(@min(a.toVec(), b.toVec()));
        }

        pub inline fn max(a: Self, b: Self) Self {
            return vecToSelf(@max(a.toVec(), b.toVec()));
        }

        pub inline fn clamp(v: Self, lo: Self, hi: Self) Self {
            return max(lo, min(hi, v));
        }

        pub inline fn negate(a: Self) Self {
            return vecToSelf(-a.toVec());
        }

        pub inline fn eq(a: Self, b: Self) bool {
            const cmp = a.toVec() == b.toVec();
            return cmp[0] and cmp[1] and cmp[2];
        }

        pub fn zero() Self {
            return .{};
        }

        pub fn one() Self {
            return splat(1);
        }
    };
}

pub fn Vec4(comptime T: type) type {
    return extern struct {
        const Self = @This();
        const V = @Vector(4, T);
        x: T align(@alignOf(T)) = 0,
        y: T = 0,
        z: T = 0,
        w: T = 0,

        pub inline fn splat(v: T) Self {
            const vec: V = @splat(v);
            return vecToSelf(vec);
        }

        pub inline fn init(x: T, y: T, z: T, w: T) Self {
            return .{ .x = x, .y = y, .z = z, .w = w };
        }

        pub inline fn toVec(self: Self) V {
            return .{ self.x, self.y, self.z, self.w };
        }

        pub inline fn vecToSelf(v: V) Self {
            return .{ .x = v[0], .y = v[1], .z = v[2], .w = v[3] };
        }

        pub inline fn add(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() + b.toVec());
        }

        pub inline fn sub(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() - b.toVec());
        }

        pub inline fn mul(a: Self, b: Self) Self {
            return vecToSelf(a.toVec() * b.toVec());
        }

        pub inline fn scale(a: Self, s: T) Self {
            return vecToSelf(a.toVec() * @as(V, @splat(s)));
        }

        pub inline fn dot(a: Self, b: Self) T {
            const prod = a.toVec() * b.toVec();
            return prod[0] + prod[1] + prod[2] + prod[3];
        }

        pub inline fn lenSq(a: Self) T {
            return a.dot(a);
        }

        pub inline fn len(a: Self) T {
            return @sqrt(a.lenSq());
        }

        pub inline fn normalize(a: Self) Self {
            const l = a.len();
            if (l == 0) return a;
            return a.scale(1.0 / l);
        }

        pub inline fn lerp(a: Self, b: Self, t: T) Self {
            const av = a.toVec();
            const bv = b.toVec();
            const diff = bv - av;
            return vecToSelf(av + diff * @as(V, @splat(t)));
        }

        pub inline fn dist(a: Self, b: Self) T {
            return a.sub(b).len();
        }

        pub inline fn distSq(a: Self, b: Self) T {
            return a.sub(b).lenSq();
        }

        pub inline fn min(a: Self, b: Self) Self {
            return vecToSelf(@min(a.toVec(), b.toVec()));
        }

        pub inline fn max(a: Self, b: Self) Self {
            return vecToSelf(@max(a.toVec(), b.toVec()));
        }

        pub inline fn clamp(v: Self, lo: Self, hi: Self) Self {
            return max(lo, min(hi, v));
        }

        pub inline fn negate(a: Self) Self {
            return vecToSelf(-a.toVec());
        }

        pub inline fn eq(a: Self, b: Self) bool {
            const cmp = a.toVec() == b.toVec();
            return cmp[0] and cmp[1] and cmp[2] and cmp[3];
        }

        pub fn zero() Self {
            return .{};
        }

        pub fn one() Self {
            return splat(1);
        }
    };
}

pub fn Mat4(comptime T: type) type {
    return extern struct {
        const Self = @This();
        const V = Vec4(T);
        const SV = @Vector(4, T);

        cols: [4]V = .{
            V{ .x = 1, .y = 0, .z = 0, .w = 0 },
            V{ .x = 0, .y = 1, .z = 0, .w = 0 },
            V{ .x = 0, .y = 0, .z = 1, .w = 0 },
            V{ .x = 0, .y = 0, .z = 0, .w = 1 },
        },

        pub fn identity() Self {
            return .{};
        }

        pub fn translation(tx: T, ty: T, tz: T) Self {
            return .{
                .cols = .{
                    V{ .x = 1, .y = 0, .z = 0, .w = 0 },
                    V{ .x = 0, .y = 1, .z = 0, .w = 0 },
                    V{ .x = 0, .y = 0, .z = 1, .w = 0 },
                    V{ .x = tx, .y = ty, .z = tz, .w = 1 },
                },
            };
        }

        pub fn scaling(sx: T, sy: T, sz: T) Self {
            return .{
                .cols = .{
                    V{ .x = sx, .y = 0, .z = 0, .w = 0 },
                    V{ .x = 0, .y = sy, .z = 0, .w = 0 },
                    V{ .x = 0, .y = 0, .z = sz, .w = 0 },
                    V{ .x = 0, .y = 0, .z = 0, .w = 1 },
                },
            };
        }

        pub fn rotationZ(angle_rad: T) Self {
            const c = @cos(angle_rad);
            const s = @sin(angle_rad);
            return .{
                .cols = .{
                    V{ .x = c, .y = s, .z = 0, .w = 0 },
                    V{ .x = -s, .y = c, .z = 0, .w = 0 },
                    V{ .x = 0, .y = 0, .z = 1, .w = 0 },
                    V{ .x = 0, .y = 0, .z = 0, .w = 1 },
                },
            };
        }

        pub fn mul(a: Self, b: Self) Self {
            var result: Self = .{ .cols = .{ V{}, V{}, V{}, V{} } };
            comptime var c: usize = 0;
            inline while (c < 4) : (c += 1) {
                const bc = b.cols[c].toVec();
                const r0 = @as(SV, @splat(bc[0]));
                const r1 = @as(SV, @splat(bc[1]));
                const r2 = @as(SV, @splat(bc[2]));
                const r3 = @as(SV, @splat(bc[3]));
                const col0 = a.cols[0].toVec();
                const col1 = a.cols[1].toVec();
                const col2 = a.cols[2].toVec();
                const col3 = a.cols[3].toVec();
                const res = col0 * r0 + col1 * r1 + col2 * r2 + col3 * r3;
                result.cols[c] = V.vecToSelf(res);
            }
            return result;
        }

        pub inline fn mulVec(self: Self, v: V) V {
            const vv = v.toVec();
            const c0 = self.cols[0].toVec();
            const c1 = self.cols[1].toVec();
            const c2 = self.cols[2].toVec();
            const c3 = self.cols[3].toVec();
            const res = c0 * @as(SV, @splat(vv[0])) +
                c1 * @as(SV, @splat(vv[1])) +
                c2 * @as(SV, @splat(vv[2])) +
                c3 * @as(SV, @splat(vv[3]));
            return V.vecToSelf(res);
        }

        pub fn col(self: Self, i: usize) V {
            return self.cols[i];
        }

        pub fn transpose(self: Self) Self {
            return .{
                .cols = .{
                    V{ .x = self.cols[0].x, .y = self.cols[1].x, .z = self.cols[2].x, .w = self.cols[3].x },
                    V{ .x = self.cols[0].y, .y = self.cols[1].y, .z = self.cols[2].y, .w = self.cols[3].y },
                    V{ .x = self.cols[0].z, .y = self.cols[1].z, .z = self.cols[2].z, .w = self.cols[3].z },
                    V{ .x = self.cols[0].w, .y = self.cols[1].w, .z = self.cols[2].w, .w = self.cols[3].w },
                },
            };
        }

        pub fn ortho(l: T, r: T, b: T, t: T, near: T, far: T) Self {
            const rl = r - l;
            const tb = t - b;
            const fn_ = far - near;
            return .{
                .cols = .{
                    V{ .x = 2.0 / rl, .y = 0, .z = 0, .w = 0 },
                    V{ .x = 0, .y = 2.0 / tb, .z = 0, .w = 0 },
                    V{ .x = 0, .y = 0, .z = -2.0 / fn_, .w = 0 },
                    V{ .x = -(r + l) / rl, .y = -(t + b) / tb, .z = -(far + near) / fn_, .w = 1 },
                },
            };
        }

        pub fn perspective(fov_y_rad: T, aspect: T, near: T, far: T) Self {
            const f = 1.0 / @tan(fov_y_rad / 2.0);
            const nf = 1.0 / (near - far);
            return .{
                .cols = .{
                    V{ .x = f / aspect, .y = 0, .z = 0, .w = 0 },
                    V{ .x = 0, .y = f, .z = 0, .w = 0 },
                    V{ .x = 0, .y = 0, .z = (far + near) * nf, .w = -1 },
                    V{ .x = 0, .y = 0, .z = 2.0 * far * near * nf, .w = 0 },
                },
            };
        }

        pub fn lookAt(eye: Vec3(T), target: Vec3(T), up: Vec3(T)) Self {
            const f = target.sub(eye).normalize();
            const r = f.cross(up).normalize();
            const u = r.cross(f);
            return .{
                .cols = .{
                    V{ .x = r.x, .y = u.x, .z = -f.x, .w = 0 },
                    V{ .x = r.y, .y = u.y, .z = -f.y, .w = 0 },
                    V{ .x = r.z, .y = u.z, .z = -f.z, .w = 0 },
                    V{ .x = -r.dot(eye), .y = -u.dot(eye), .z = f.dot(eye), .w = 1 },
                },
            };
        }
    };
}

pub const Rect = struct {
    x: f32 = 0,
    y: f32 = 0,
    w: f32 = 0,
    h: f32 = 0,

    pub inline fn left(self: Rect) f32 {
        return self.x;
    }

    pub inline fn right(self: Rect) f32 {
        return self.x + self.w;
    }

    pub inline fn top(self: Rect) f32 {
        return self.y;
    }

    pub inline fn bottom(self: Rect) f32 {
        return self.y + self.h;
    }

    pub inline fn contains(self: Rect, px: f32, py: f32) bool {
        return px >= self.x and px <= self.x + self.w and py >= self.y and py <= self.y + self.h;
    }

    pub inline fn intersects(a: Rect, b: Rect) bool {
        return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y;
    }

    pub fn intersection(a: Rect, b: Rect) Rect {
        const ix = @max(a.x, b.x);
        const iy = @max(a.y, b.y);
        const ir = @min(a.right(), b.right());
        const ib = @min(a.bottom(), b.bottom());
        if (ir <= ix or ib <= iy) return .{};
        return .{ .x = ix, .y = iy, .w = ir - ix, .h = ib - iy };
    }

    pub inline fn area(self: Rect) f32 {
        return self.w * self.h;
    }

    pub inline fn center(self: Rect) Vec2(f32) {
        return .{ .x = self.x + self.w * 0.5, .y = self.y + self.h * 0.5 };
    }
};

pub fn clamp(val: anytype, lo: @TypeOf(val), hi: @TypeOf(val)) @TypeOf(val) {
    if (val < lo) return lo;
    if (val > hi) return hi;
    return val;
}

pub fn lerp(a: anytype, b: @TypeOf(a), t: @TypeOf(a)) @TypeOf(a) {
    return a + (b - a) * t;
}

pub fn smoothstep(edge0: anytype, edge1: @TypeOf(edge0), x: @TypeOf(edge0)) @TypeOf(edge0) {
    const t = clamp((x - edge0) / (edge1 - edge0), @as(@TypeOf(edge0), 0), @as(@TypeOf(edge0), 1));
    return t * t * (3.0 - 2.0 * t);
}

// ====================== TESTS: Vec2 ======================

test "Vec2: init" {
    const v = Vec2(f32).init(3.0, 4.0);
    try testing.expectEqual(@as(f32, 3.0), v.x);
    try testing.expectEqual(@as(f32, 4.0), v.y);
}

test "Vec2: splat" {
    const v = Vec2(f32).splat(5.0);
    try testing.expectEqual(@as(f32, 5.0), v.x);
    try testing.expectEqual(@as(f32, 5.0), v.y);
}

test "Vec2: add" {
    const a = Vec2(f32).init(1.0, 2.0);
    const b = Vec2(f32).init(3.0, 4.0);
    const r = a.add(b);
    try testing.expectEqual(@as(f32, 4.0), r.x);
    try testing.expectEqual(@as(f32, 6.0), r.y);
}

test "Vec2: sub" {
    const a = Vec2(f32).init(5.0, 7.0);
    const b = Vec2(f32).init(2.0, 3.0);
    const r = a.sub(b);
    try testing.expectEqual(@as(f32, 3.0), r.x);
    try testing.expectEqual(@as(f32, 4.0), r.y);
}

test "Vec2: mul" {
    const a = Vec2(f32).init(2.0, 3.0);
    const b = Vec2(f32).init(4.0, 5.0);
    const r = a.mul(b);
    try testing.expectEqual(@as(f32, 8.0), r.x);
    try testing.expectEqual(@as(f32, 15.0), r.y);
}

test "Vec2: scale" {
    const a = Vec2(f32).init(2.0, 3.0);
    const r = a.scale(4.0);
    try testing.expectEqual(@as(f32, 8.0), r.x);
    try testing.expectEqual(@as(f32, 12.0), r.y);
}

test "Vec2: dot" {
    const a = Vec2(f32).init(1.0, 2.0);
    const b = Vec2(f32).init(3.0, 4.0);
    try testing.expectEqual(@as(f32, 11.0), a.dot(b));
}

test "Vec2: lenSq" {
    const v = Vec2(f32).init(3.0, 4.0);
    try testing.expectEqual(@as(f32, 25.0), v.lenSq());
}

test "Vec2: len" {
    const v = Vec2(f32).init(3.0, 4.0);
    try testing.expectEqual(@as(f32, 5.0), v.len());
}

test "Vec2: normalize" {
    const v = Vec2(f32).init(3.0, 4.0);
    const n = v.normalize();
    try testing.expectEqual(@as(f32, 0.6), n.x);
    try testing.expectEqual(@as(f32, 0.8), n.y);
}

test "Vec2: normalize zero" {
    const v = Vec2(f32).zero();
    const n = v.normalize();
    try testing.expectEqual(@as(f32, 0.0), n.x);
}

test "Vec2: lerp" {
    const a = Vec2(f32).init(0.0, 0.0);
    const b = Vec2(f32).init(10.0, 20.0);
    const r = a.lerp(b, 0.25);
    try testing.expectEqual(@as(f32, 2.5), r.x);
    try testing.expectEqual(@as(f32, 5.0), r.y);
}

test "Vec2: dist" {
    const a = Vec2(f32).init(0.0, 0.0);
    const b = Vec2(f32).init(3.0, 4.0);
    try testing.expectEqual(@as(f32, 5.0), a.dist(b));
}

test "Vec2: min/max" {
    const a = Vec2(f32).init(1.0, 5.0);
    const b = Vec2(f32).init(3.0, 2.0);
    const mn = a.min(b);
    const mx = a.max(b);
    try testing.expectEqual(@as(f32, 1.0), mn.x);
    try testing.expectEqual(@as(f32, 2.0), mn.y);
    try testing.expectEqual(@as(f32, 3.0), mx.x);
    try testing.expectEqual(@as(f32, 5.0), mx.y);
}

test "Vec2: clamp" {
    const v = Vec2(f32).init(15.0, -5.0);
    const lo = Vec2(f32).init(0.0, 0.0);
    const hi = Vec2(f32).init(10.0, 10.0);
    const r = v.clamp(lo, hi);
    try testing.expectEqual(@as(f32, 10.0), r.x);
    try testing.expectEqual(@as(f32, 0.0), r.y);
}

test "Vec2: negate" {
    const v = Vec2(f32).init(3.0, -4.0);
    const n = v.negate();
    try testing.expectEqual(@as(f32, -3.0), n.x);
    try testing.expectEqual(@as(f32, 4.0), n.y);
}

test "Vec2: eq" {
    const a = Vec2(f32).init(1.0, 2.0);
    const b = Vec2(f32).init(1.0, 2.0);
    const c = Vec2(f32).init(1.0, 3.0);
    try testing.expect(a.eq(b));
    try testing.expect(!a.eq(c));
}

// ====================== TESTS: Vec3 ======================

test "Vec3: init" {
    const v = Vec3(f32).init(1.0, 2.0, 3.0);
    try testing.expectEqual(@as(f32, 1.0), v.x);
    try testing.expectEqual(@as(f32, 2.0), v.y);
    try testing.expectEqual(@as(f32, 3.0), v.z);
}

test "Vec3: add" {
    const a = Vec3(f32).init(1.0, 2.0, 3.0);
    const b = Vec3(f32).init(4.0, 5.0, 6.0);
    const r = a.add(b);
    try testing.expectEqual(@as(f32, 5.0), r.x);
    try testing.expectEqual(@as(f32, 7.0), r.y);
    try testing.expectEqual(@as(f32, 9.0), r.z);
}

test "Vec3: cross" {
    const a = Vec3(f32).init(1.0, 0.0, 0.0);
    const b = Vec3(f32).init(0.0, 1.0, 0.0);
    const c = a.cross(b);
    try testing.expectEqual(@as(f32, 0.0), c.x);
    try testing.expectEqual(@as(f32, 0.0), c.y);
    try testing.expectEqual(@as(f32, 1.0), c.z);
}

test "Vec3: normalize" {
    const v = Vec3(f32).init(0.0, 3.0, 4.0);
    const n = v.normalize();
    try testing.expectEqual(@as(f32, 0.0), n.x);
    try testing.expectEqual(@as(f32, 0.6), n.y);
    try testing.expectEqual(@as(f32, 0.8), n.z);
}

test "Vec3: dot" {
    const a = Vec3(f32).init(1.0, 2.0, 3.0);
    const b = Vec3(f32).init(4.0, 5.0, 6.0);
    try testing.expectEqual(@as(f32, 32.0), a.dot(b));
}

test "Vec3: lerp" {
    const a = Vec3(f32).init(0.0, 0.0, 0.0);
    const b = Vec3(f32).init(10.0, 20.0, 30.0);
    const r = a.lerp(b, 0.5);
    try testing.expectEqual(@as(f32, 5.0), r.x);
    try testing.expectEqual(@as(f32, 10.0), r.y);
    try testing.expectEqual(@as(f32, 15.0), r.z);
}

// ====================== TESTS: Vec4 ======================

test "Vec4: init" {
    const v = Vec4(f32).init(1.0, 2.0, 3.0, 4.0);
    try testing.expectEqual(@as(f32, 1.0), v.x);
    try testing.expectEqual(@as(f32, 4.0), v.w);
}

test "Vec4: dot" {
    const a = Vec4(f32).init(1.0, 2.0, 3.0, 4.0);
    const b = Vec4(f32).init(5.0, 6.0, 7.0, 8.0);
    try testing.expectEqual(@as(f32, 70.0), a.dot(b));
}

test "Vec4: normalize" {
    const v = Vec4(f32).init(0.0, 0.0, 0.0, 2.0);
    const n = v.normalize();
    try testing.expectEqual(@as(f32, 0.0), n.x);
    try testing.expectEqual(@as(f32, 1.0), n.w);
}

test "Vec4: dist" {
    const a = Vec4(f32).init(0.0, 0.0, 0.0, 0.0);
    const b = Vec4(f32).init(1.0, 0.0, 0.0, 0.0);
    try testing.expectEqual(@as(f32, 1.0), a.dist(b));
}

test "Vec4: distSq" {
    const a = Vec4(f32).init(0.0, 0.0, 0.0, 0.0);
    const b = Vec4(f32).init(3.0, 4.0, 0.0, 0.0);
    try testing.expectEqual(@as(f32, 25.0), a.distSq(b));
}

test "Vec4: min/max" {
    const a = Vec4(f32).init(1.0, 5.0, 3.0, 9.0);
    const b = Vec4(f32).init(4.0, 2.0, 6.0, 1.0);
    const mn = a.min(b);
    const mx = a.max(b);
    try testing.expectEqual(@as(f32, 1.0), mn.x);
    try testing.expectEqual(@as(f32, 2.0), mn.y);
    try testing.expectEqual(@as(f32, 3.0), mn.z);
    try testing.expectEqual(@as(f32, 1.0), mn.w);
    try testing.expectEqual(@as(f32, 4.0), mx.x);
    try testing.expectEqual(@as(f32, 5.0), mx.y);
    try testing.expectEqual(@as(f32, 6.0), mx.z);
    try testing.expectEqual(@as(f32, 9.0), mx.w);
}

test "Vec4: clamp" {
    const v = Vec4(f32).init(15.0, -5.0, 7.0, 0.5);
    const lo = Vec4(f32).init(0.0, 0.0, 0.0, 0.0);
    const hi = Vec4(f32).init(10.0, 10.0, 10.0, 10.0);
    const r = v.clamp(lo, hi);
    try testing.expectEqual(@as(f32, 10.0), r.x);
    try testing.expectEqual(@as(f32, 0.0), r.y);
    try testing.expectEqual(@as(f32, 7.0), r.z);
    try testing.expectEqual(@as(f32, 0.5), r.w);
}

test "Vec4: negate" {
    const v = Vec4(f32).init(3.0, -4.0, 5.0, -6.0);
    const n = v.negate();
    try testing.expectEqual(@as(f32, -3.0), n.x);
    try testing.expectEqual(@as(f32, 4.0), n.y);
    try testing.expectEqual(@as(f32, -5.0), n.z);
    try testing.expectEqual(@as(f32, 6.0), n.w);
}

test "Vec4: eq" {
    const a = Vec4(f32).init(1.0, 2.0, 3.0, 4.0);
    const b = Vec4(f32).init(1.0, 2.0, 3.0, 4.0);
    const c = Vec4(f32).init(1.0, 2.0, 3.0, 5.0);
    try testing.expect(a.eq(b));
    try testing.expect(!a.eq(c));
}

// ====================== TESTS: Mat4 ======================

test "Mat4: identity" {
    const m = Mat4(f32).identity();
    try testing.expectEqual(@as(f32, 1.0), m.cols[0].x);
    try testing.expectEqual(@as(f32, 1.0), m.cols[1].y);
    try testing.expectEqual(@as(f32, 1.0), m.cols[2].z);
    try testing.expectEqual(@as(f32, 1.0), m.cols[3].w);
    try testing.expectEqual(@as(f32, 0.0), m.cols[0].y);
}

test "Mat4: translation" {
    const m = Mat4(f32).translation(5.0, 10.0, 15.0);
    const v = Vec4(f32).init(1.0, 1.0, 1.0, 1.0);
    const r = m.mulVec(v);
    try testing.expectEqual(@as(f32, 6.0), r.x);
    try testing.expectEqual(@as(f32, 11.0), r.y);
    try testing.expectEqual(@as(f32, 16.0), r.z);
    try testing.expectEqual(@as(f32, 1.0), r.w);
}

test "Mat4: scaling" {
    const m = Mat4(f32).scaling(2.0, 3.0, 4.0);
    const v = Vec4(f32).init(1.0, 1.0, 1.0, 1.0);
    const r = m.mulVec(v);
    try testing.expectEqual(@as(f32, 2.0), r.x);
    try testing.expectEqual(@as(f32, 3.0), r.y);
    try testing.expectEqual(@as(f32, 4.0), r.z);
}

test "Mat4: mul identity" {
    const a = Mat4(f32).identity();
    const b = Mat4(f32).translation(5.0, 6.0, 7.0);
    const r = a.mul(b);
    const v = Vec4(f32).init(1.0, 1.0, 1.0, 1.0);
    const rv = r.mulVec(v);
    try testing.expectEqual(@as(f32, 6.0), rv.x);
    try testing.expectEqual(@as(f32, 7.0), rv.y);
    try testing.expectEqual(@as(f32, 8.0), rv.z);
}

test "Mat4: transpose" {
    var m = Mat4(f32).identity();
    m.cols[0].y = 5.0;
    const t = m.transpose();
    try testing.expectEqual(@as(f32, 5.0), t.cols[1].x);
}

test "Mat4: ortho" {
    const m = Mat4(f32).ortho(0, 800, 0, 600, -1, 1);
    try testing.expect(@abs(m.cols[0].x - 0.0025) < 1e-6);
    try testing.expect(@abs(m.cols[1].y - 0.00333333) < 1e-5);
}

test "Mat4: perspective" {
    const m = Mat4(f32).perspective(std.math.pi / 3.0, 800.0 / 600.0, 0.1, 100.0);
    try testing.expect(m.cols[2].z < 0);
    try testing.expect(m.cols[3].z < 0);
}

// ====================== TESTS: Rect ======================

test "Rect: contains" {
    const r = Rect{ .x = 10, .y = 10, .w = 100, .h = 50 };
    try testing.expect(r.contains(50, 30));
    try testing.expect(!r.contains(5, 5));
    try testing.expect(!r.contains(200, 200));
}

test "Rect: intersects" {
    const a = Rect{ .x = 0, .y = 0, .w = 100, .h = 100 };
    const b = Rect{ .x = 50, .y = 50, .w = 100, .h = 100 };
    const c = Rect{ .x = 200, .y = 200, .w = 10, .h = 10 };
    try testing.expect(a.intersects(b));
    try testing.expect(!a.intersects(c));
}

test "Rect: intersection" {
    const a = Rect{ .x = 0, .y = 0, .w = 100, .h = 100 };
    const b = Rect{ .x = 50, .y = 50, .w = 100, .h = 100 };
    const ix = a.intersection(b);
    try testing.expectEqual(@as(f32, 50.0), ix.x);
    try testing.expectEqual(@as(f32, 50.0), ix.y);
    try testing.expectEqual(@as(f32, 50.0), ix.w);
    try testing.expectEqual(@as(f32, 50.0), ix.h);
}

test "Rect: intersection empty" {
    const a = Rect{ .x = 0, .y = 0, .w = 10, .h = 10 };
    const b = Rect{ .x = 100, .y = 100, .w = 10, .h = 10 };
    const ix = a.intersection(b);
    try testing.expectEqual(@as(f32, 0.0), ix.w);
}

test "Rect: area" {
    const r = Rect{ .x = 0, .y = 0, .w = 10, .h = 20 };
    try testing.expectEqual(@as(f32, 200.0), r.area());
}

test "Rect: center" {
    const r = Rect{ .x = 10, .y = 20, .w = 30, .h = 40 };
    const c = r.center();
    try testing.expectEqual(@as(f32, 25.0), c.x);
    try testing.expectEqual(@as(f32, 40.0), c.y);
}

// ====================== TESTS: math utils ======================

test "clamp" {
    try testing.expectEqual(@as(i32, 5), clamp(@as(i32, 5), 0, 10));
    try testing.expectEqual(@as(i32, 0), clamp(@as(i32, -5), 0, 10));
    try testing.expectEqual(@as(i32, 10), clamp(@as(i32, 15), 0, 10));
}

test "lerp" {
    try testing.expectEqual(@as(f32, 5.0), lerp(@as(f32, 0.0), @as(f32, 10.0), @as(f32, 0.5)));
    try testing.expectEqual(@as(f32, 0.0), lerp(@as(f32, 0.0), @as(f32, 10.0), @as(f32, 0.0)));
    try testing.expectEqual(@as(f32, 10.0), lerp(@as(f32, 0.0), @as(f32, 10.0), @as(f32, 1.0)));
}

test "smoothstep" {
    const r = smoothstep(@as(f32, 0.0), @as(f32, 1.0), @as(f32, 0.5));
    try testing.expect(r > 0.4 and r < 0.6);
}

// ====================== PERF ======================

test "perf: Vec2 operations 1M" {
    var a = Vec2(f32).init(1.0, 2.0);
    var b = Vec2(f32).init(3.0, 4.0);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        a = a.add(b);
        b = a.mul(b.scale(0.5));
        _ = a.dot(b);
    }
    try testing.expect(timer.read() < 500_000_000);
}

test "perf: Mat4 multiply 100K" {
    const a = Mat4(f32).translation(1.0, 2.0, 3.0);
    const b = Mat4(f32).rotationZ(0.5);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    var result = a;
    while (i < 100_000) : (i += 1) {
        result = result.mul(b);
    }
    try testing.expect(timer.read() < 500_000_000);
    std.mem.doNotOptimizeAway(result);
}

test "perf: Rect intersection 1M" {
    const a = Rect{ .x = 0, .y = 0, .w = 100, .h = 100 };
    var b = Rect{ .x = 50, .y = 50, .w = 100, .h = 100 };
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        b.x = @floatFromInt(i % 200);
        _ = a.intersection(b);
    }
    try testing.expect(timer.read() < 200_000_000);
}
