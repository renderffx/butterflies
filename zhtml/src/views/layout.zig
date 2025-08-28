pub fn render(title: []const u8, body: []const u8) []const u8 {
    return \\<!DOCTYPE html>
        \\<html lang="en">
        \\<head>
        \\  <meta charset="UTF-8" />
        \\  <meta name="viewport" content="width=device-width, initial-scale=1" />
        \\  <title>{s}</title>
        \\  <link rel="stylesheet" href="/style.css" />
        \\  <link rel="icon" href="/favicon.ico" />
        \\</head>
        \\<body>
        \\  <main style="max-width: 700px; margin: 2rem auto; font-family: system-ui, sans-serif;">
        \\    {s}
        \\  </main>
        \\  <footer style="text-align: center; font-size: 0.8rem; margin-top: 2rem; color: #666;">
        \\    &copy; 2025 Zig Server
        \\  </footer>
        \\</body>
        \\</html>
    ;
}
