const std = @import("std");

pub const ContentType = enum {
    html,
    plain,
    json,

    pub fn toMime(self: ContentType) []const u8 {
        return switch (self) {
            .html => "text/html",
            .plain => "text/plain",
            .json => "application/json",
        };
    }
};

/// Sends an HTTP 200 OK response with body and proper Content-Type.
pub fn ok(writer: anytype, body: []const u8, content_type: ContentType) !void {
    var buf: [256]u8 = undefined;
    const header = try std.fmt.bufPrint(&buf,
        \\HTTP/1.1 200 OK\r
        \\Content-Type: {s}\r
        \\Content-Length: {}\r
        \\Connection: close\r
        \\Server: zhtml\r
        \\Access-Control-Allow-Origin: *\r
        \\\r
        ,
        .{ content_type.toMime(), body.len }
    );

    try writer.writeAll(header);
    try writer.writeAll(body);
}

/// Sends a 404 Not Found response.
pub fn notFound(writer: anytype) !void {
    const msg = "404 Not Found";
    return error(writer, 404, msg, ContentType.plain);
}

/// Sends a generic HTTP error response with a status code.
pub fn error(writer: anytype, status_code: u16, msg: []const u8, content_type: ContentType) !void {
    var buf: [256]u8 = undefined;
    const header = try std.fmt.bufPrint(&buf,
        "HTTP/1.1 {d} {s}\r\nContent-Type: {s}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
        .{ status_code, msg, content_type.toMime(), msg.len }
    );

    try writer.writeAll(header);
    try writer.writeAll(msg);
}
