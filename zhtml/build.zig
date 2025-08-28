const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = std.build.standardTargetOptions(b, .{});
    const optimize = std.build.standardOptimizeOption(b, .{});

    const exe = b.addExecutable(.{
        .name = "zhtml",
        .root_source_file = b.root_source_file("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    exe.install();

    b.default_step.dependOn(&exe.step);
}
