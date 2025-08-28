const std = @import("std");

pub fn isMethodEqual(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

pub fn isPathEqual(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

/// Resolves file extension to MIME type string for static files (basic)
pub fn getMimeType(ext: []const u8) []const u8 {
    return switch (ext) {
        "html" => "text/html",
        "css" => "text/css",
        "js" => "application/javascript",
        "json" => "application/json",
        "png" => "image/png",
        "jpg", "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "svg" => "image/svg+xml",
        else => "application/octet-stream",
    };
}

/// Simple logger helper (info level)
pub fn logInfo(msg: []const u8) void {
    const stdout = std.io.getStdOut().writer();
    _ = stdout.print("[INFO] {s}\n", .{msg});
}
