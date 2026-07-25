const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub const BenchResult = struct {
    name: [128]u8 = undefined,
    name_len: u8 = 0,
    iterations: u64 = 0,
    total_ns: u64 = 0,
    min_ns: u64 = std.math.maxInt(u64),
    max_ns: u64 = 0,
    mean_ns: f64 = 0,
    median_ns: f64 = 0,
    stddev_ns: f64 = 0,
    p95_ns: f64 = 0,
    p99_ns: f64 = 0,
    ops_per_sec: f64 = 0,
    bytes_per_sec: f64 = 0,
    throughput_label: [32]u8 = undefined,
    throughput_label_len: u8 = 0,
};

pub const BenchConfig = struct {
    warmup_iterations: u32 = 1000,
    measurement_iterations: u32 = 10000,
    batch_size: u32 = 1,
    target_time_ns: u64 = 2_000_000_000,
    operation_size_bytes: u64 = 1,
};

pub fn Benchmark(comptime max_samples: usize) type {
    return struct {
        const Self = @This();

        samples: [max_samples]u64 align(CACHE_LINE) = undefined,
        sample_count: u32 = 0,

        pub fn init() Self {
            return .{};
        }

        pub fn startSample(_: *Self) u64 {
            return @as(u64, @truncate(@as(u128, @bitCast(std.time.nanoTimestamp()))));
        }

        pub fn endSample(self: *Self, start: u64) void {
            const end: u64 = @as(u64, @truncate(@as(u128, @bitCast(std.time.nanoTimestamp()))));
            if (self.sample_count < max_samples) {
                self.samples[self.sample_count] = end -| start;
                self.sample_count += 1;
            }
        }

        pub fn analyze(self: *const Self, name: []const u8, config: BenchConfig) BenchResult {
            var result = BenchResult{};
            const len: u8 = @intCast(@min(name.len, 128));
            @memcpy(result.name[0..len], name[0..len]);
            result.name_len = len;
            result.iterations = self.sample_count;

            if (self.sample_count == 0) return result;

            var total: u64 = 0;
            var min: u64 = std.math.maxInt(u64);
            var max: u64 = 0;
            var i: u32 = 0;
            while (i < self.sample_count) : (i += 1) {
                const s = self.samples[i];
                total +|= s;
                min = @min(min, s);
                max = @max(max, s);
            }
            result.total_ns = total;
            result.min_ns = min;
            result.max_ns = max;
            result.mean_ns = @as(f64, @floatFromInt(total)) / @as(f64, @floatFromInt(self.sample_count));

            var sorted: [max_samples]u64 = undefined;
            @memcpy(sorted[0..self.sample_count], self.samples[0..self.sample_count]);
            std.mem.sort(u64, sorted[0..self.sample_count], {}, std.sort.asc(u64));

            const mid = self.sample_count / 2;
            if (self.sample_count % 2 == 0) {
                result.median_ns = (@as(f64, @floatFromInt(sorted[mid - 1])) + @as(f64, @floatFromInt(sorted[mid]))) / 2.0;
            } else {
                result.median_ns = @as(f64, @floatFromInt(sorted[mid]));
            }

            var variance_sum: f64 = 0;
            i = 0;
            while (i < self.sample_count) : (i += 1) {
                const diff = @as(f64, @floatFromInt(self.samples[i])) - result.mean_ns;
                variance_sum += diff * diff;
            }
            result.stddev_ns = @sqrt(variance_sum / @as(f64, @floatFromInt(self.sample_count)));

            const p95_idx = @min(self.sample_count - 1, self.sample_count * 95 / 100);
            const p99_idx = @min(self.sample_count - 1, self.sample_count * 99 / 100);
            result.p95_ns = @as(f64, @floatFromInt(sorted[p95_idx]));
            result.p99_ns = @as(f64, @floatFromInt(sorted[p99_idx]));

            if (result.mean_ns > 0) {
                result.ops_per_sec = 1_000_000_000.0 / result.mean_ns;
            }

            const total_bytes = @as(f64, @floatFromInt(self.sample_count * config.operation_size_bytes));
            const total_seconds = @as(f64, @floatFromInt(total)) / 1_000_000_000.0;
            if (total_seconds > 0) {
                result.bytes_per_sec = total_bytes / total_seconds;
            }

            return result;
        }

        pub fn clear(self: *Self) void {
            self.sample_count = 0;
        }
    };
}

pub const BenchRunner = struct {
    const Self = @This();

    results: [64]BenchResult align(CACHE_LINE) = undefined,
    result_count: u32 = 0,

    pub fn init() Self {
        return .{};
    }

    pub fn addResult(self: *Self, result: BenchResult) void {
        if (self.result_count < 64) {
            self.results[self.result_count] = result;
            self.result_count += 1;
        }
    }

    pub fn printReport(self: *const Self, writer: anytype) !void {
        try writer.print("\n", .{});
        try writer.print("╔══════════════════════════════════════════════════════════════════════════╗\n", .{});
        try writer.print("║                    BUTTERFLIES BENCHMARK REPORT                             ║\n", .{});
        try writer.print("╠══════════════════════════════════════════════════════════════════════════╣\n", .{});

        var i: u32 = 0;
        while (i < self.result_count) : (i += 1) {
            const r = &self.results[i];
            try writer.print("║                                                                          ║\n", .{});
            try writer.print("║  {s}", .{r.name[0..r.name_len]});
            var pad: u32 = r.name_len;
            while (pad < 70) : (pad += 1) {
                try writer.print(" ", .{});
            }
            try writer.print("║\n", .{});
            try writer.print("║    Iterations:  {d}\n", .{r.iterations});
            try writer.print("║    Total:       {d:.2}ms\n", .{@as(f64, @floatFromInt(r.total_ns)) / 1_000_000.0});
            try writer.print("║    Mean:        {d:.1}ns\n", .{r.mean_ns});
            try writer.print("║    Median:      {d:.1}ns\n", .{r.median_ns});
            try writer.print("║    StdDev:      {d:.1}ns\n", .{r.stddev_ns});
            try writer.print("║    Min:         {d}ns\n", .{r.min_ns});
            try writer.print("║    Max:         {d}ns\n", .{r.max_ns});
            try writer.print("║    P95:         {d:.1}ns\n", .{r.p95_ns});
            try writer.print("║    P99:         {d:.1}ns\n", .{r.p99_ns});
            try writer.print("║    Throughput:  {d:.1}M ops/sec\n", .{r.ops_per_sec / 1_000_000.0});
            if (r.bytes_per_sec > 0) {
                try writer.print("║    Bandwidth:   {d:.2} GB/s\n", .{r.bytes_per_sec / (1024.0 * 1024.0 * 1024.0)});
            }
        }

        try writer.print("║                                                                          ║\n", .{});
        try writer.print("╚══════════════════════════════════════════════════════════════════════════╝\n", .{});
        try writer.print("\n", .{});
    }
};

pub fn measureThroughput(comptime T: type, comptime count: u64, func: *const fn () T) BenchResult {
    var bench = Benchmark(1024).init();
    var i: u32 = 0;
    while (i < 1000) : (i += 1) {
        const start = bench.startSample();
        var j: u64 = 0;
        while (j < count) : (j += 1) {
            std.mem.doNotOptimizeAway(func());
        }
        bench.endSample(start);
    }
    return bench.analyze("throughput", .{ .operation_size_bytes = @sizeOf(T) * count });
}

test "Benchmark: init" {
    const bench = Benchmark(1024).init();
    try testing.expectEqual(@as(u32, 0), bench.sample_count);
}

test "Benchmark: record samples" {
    var bench = Benchmark(1024).init();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        const start = bench.startSample();
        bench.endSample(start);
    }
    try testing.expectEqual(@as(u32, 100), bench.sample_count);
}

test "Benchmark: analyze basic" {
    var bench = Benchmark(1024).init();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        const start = bench.startSample();
        var j: u32 = 0;
        while (j < 100) : (j += 1) {
            std.mem.doNotOptimizeAway(j);
        }
        bench.endSample(start);
    }
    const result = bench.analyze("test_bench", .{});
    try testing.expect(result.mean_ns > 0);
    try testing.expect(result.median_ns > 0);
    try testing.expect(result.iterations == 100);
    try testing.expect(result.ops_per_sec > 0);
}

test "Benchmark: percentiles" {
    var bench = Benchmark(1024).init();
    var i: u32 = 0;
    while (i < 1000) : (i += 1) {
        const start = bench.startSample();
        bench.endSample(start + @as(u64, i));
    }
    const result = bench.analyze("percentiles", .{});
    try testing.expect(result.p95_ns >= result.median_ns);
    try testing.expect(result.p99_ns >= result.p95_ns);
    try testing.expect(result.min_ns <= result.max_ns);
}

test "Benchmark: clear" {
    var bench = Benchmark(1024).init();
    var i: u32 = 0;
    while (i < 50) : (i += 1) {
        const s = bench.startSample();
        bench.endSample(s);
    }
    bench.clear();
    try testing.expectEqual(@as(u32, 0), bench.sample_count);
}

test "BenchRunner: report" {
    var runner = BenchRunner.init();
    var bench = Benchmark(1024).init();
    var i: u32 = 0;
    while (i < 10) : (i += 1) {
        const s = bench.startSample();
        bench.endSample(s);
    }
    runner.addResult(bench.analyze("test", .{}));
    try testing.expectEqual(@as(u32, 1), runner.result_count);
}

test "Benchmark: stddev" {
    var bench = Benchmark(1024).init();
    var i: u32 = 0;
    while (i < 200) : (i += 1) {
        const start = bench.startSample();
        var j: u32 = 0;
        while (j < i % 50) : (j += 1) {
            std.mem.doNotOptimizeAway(j);
        }
        bench.endSample(start);
    }
    const result = bench.analyze("stddev_test", .{});
    try testing.expect(result.stddev_ns >= 0);
    try testing.expect(result.mean_ns > 0);
}

test "Benchmark: all stats populated" {
    var bench = Benchmark(1024).init();
    var i: u32 = 0;
    while (i < 500) : (i += 1) {
        const start = bench.startSample();
        var j: u32 = 0;
        while (j < 100) : (j += 1) {
            std.mem.doNotOptimizeAway(j);
        }
        bench.endSample(start);
    }
    const result = bench.analyze("full_stats", .{ .operation_size_bytes = 64 });
    try testing.expect(result.iterations == 500);
    try testing.expect(result.total_ns > 0);
    try testing.expect(result.mean_ns > 0);
    try testing.expect(result.median_ns > 0);
    try testing.expect(result.stddev_ns >= 0);
    try testing.expect(result.p95_ns > 0);
    try testing.expect(result.p99_ns > 0);
    try testing.expect(result.ops_per_sec > 0);
    try testing.expect(result.bytes_per_sec > 0);
}

test "Benchmark: empty analysis" {
    var bench = Benchmark(1024).init();
    const result = bench.analyze("empty", .{});
    try testing.expectEqual(@as(u64, 0), result.iterations);
    try testing.expectEqual(@as(f64, 0), result.mean_ns);
}

test "perf: Benchmark sample 100K" {
    var bench = Benchmark(200_000).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const s = bench.startSample();
        bench.endSample(s);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: analyze 100K samples" {
    var bench = Benchmark(200_000).init();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const s = bench.startSample();
        bench.endSample(s);
    }
    var timer = try std.time.Timer.start();
    _ = bench.analyze("big_analyze", .{});
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: BenchRunner 64 reports" {
    var runner = BenchRunner.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 64) : (i += 1) {
        var bench = Benchmark(1024).init();
        var j: u32 = 0;
        while (j < 100) : (j += 1) {
            const s = bench.startSample();
            bench.endSample(s);
        }
        runner.addResult(bench.analyze("bench", .{}));
    }
    try testing.expectEqual(@as(u32, 64), runner.result_count);
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: percentile computation 100K" {
    var bench = Benchmark(200_000).init();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const s = bench.startSample();
        bench.endSample(s + @as(u64, i % 1000));
    }
    var timer = try std.time.Timer.start();
    const result = bench.analyze("pct", .{});
    try testing.expect(timer.read() < 200_000_000);
    try testing.expect(result.p95_ns >= result.median_ns);
    try testing.expect(result.p99_ns >= result.p95_ns);
}
