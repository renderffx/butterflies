const std = @import("std");
const Server = @import("server.zig");

pub fn main() !void {
    std.log.info("Starting zhtml server...", .{});
    if (Server.startServer()) |err| {
        std.log.err("Server failed: {s}", .{err});
        return err;
    }
}
