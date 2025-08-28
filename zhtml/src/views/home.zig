const Layout = @import("layout.zig");

pub fn render() []const u8 {
    const content = \\<h1>Welcome to your Zig server!</h1>
                    \\<p>This is your home page rendered from Zig code.</p>;
    return Layout.render("Zig HTML Server", content);
}
