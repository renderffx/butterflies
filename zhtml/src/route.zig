const std = @import("std");
const Response = @import("response.zig");
const Home = @import("../views/home.zig");

pub fn route(req: std.http.Request, writer: anytype) !void {
    const path = req.target;
    const method = req.method;

    if (std.mem.eql(u8, method, "GET")) {
        if (std.mem.eql(u8, path, "/")) {
            // Serve home page
            try Response.ok(writer, Home.render(), .html);
            return;
        }

        // Add more routes here, e.g.:
        // if (std.mem.eql(u8, path, "/about")) { ... }

        // Serve static files from /public (optional — implement later)
    }

    // Fallback: 404 Not Found
    try Response.notFound(writer);
}
