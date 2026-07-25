# butterflies

a reactive ui framework that runs in the browser, written in zig, compiled to webassembly, rendered with webgpu.

you write zig code. it compiles to a small wasm binary. the browser loads it and renders everything through webgpu. no virtual dom. no diffing. no garbage collector. just raw speed.

<svg width="720" height="320" viewBox="0 0 720 320" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="g1" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" style="stop-color:#3b82f6;stop-opacity:0.15"/>
      <stop offset="100%" style="stop-color:#8b5cf6;stop-opacity:0.15"/>
    </linearGradient>
    <linearGradient id="g2" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" style="stop-color:#10b981;stop-opacity:0.15"/>
      <stop offset="100%" style="stop-color:#3b82f6;stop-opacity:0.15"/>
    </linearGradient>
  </defs>
  <rect x="0" y="0" width="720" height="320" rx="12" fill="#0f0f16"/>
  <text x="360" y="30" text-anchor="middle" fill="#888" font-family="monospace" font-size="11">how butterflies works</text>
  <rect x="30" y="50" width="200" height="80" rx="8" fill="url(#g1)" stroke="#3b82f6" stroke-width="1"/>
  <text x="130" y="80" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="12" font-weight="bold">zig source</text>
  <text x="130" y="100" text-anchor="middle" fill="#666" font-family="monospace" font-size="10">signals, widgets, math</text>
  <text x="130" y="115" text-anchor="middle" fill="#666" font-family="monospace" font-size="10">style, layout, effects</text>
  <rect x="260" y="50" width="200" height="80" rx="8" fill="url(#g2)" stroke="#10b981" stroke-width="1"/>
  <text x="360" y="80" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="12" font-weight="bold">wasm binary</text>
  <text x="360" y="100" text-anchor="middle" fill="#666" font-family="monospace" font-size="10">~2mb release small</text>
  <text x="360" y="115" text-anchor="middle" fill="#666" font-family="monospace" font-size="10">zero alloc runtime</text>
  <rect x="490" y="50" width="200" height="80" rx="8" fill="url(#g1)" stroke="#a855f7" stroke-width="1"/>
  <text x="590" y="80" text-anchor="middle" fill="#a855f7" font-family="monospace" font-size="12" font-weight="bold">browser</text>
  <text x="590" y="100" text-anchor="middle" fill="#666" font-family="monospace" font-size="10">webgpu canvas</text>
  <text x="590" y="115" text-anchor="middle" fill="#666" font-family="monospace" font-size="10">60fps rendering</text>
  <line x1="230" y1="90" x2="260" y2="90" stroke="#3b82f6" stroke-width="1.5" marker-end="url(#arrow)"/>
  <line x1="460" y1="90" x2="490" y2="90" stroke="#10b981" stroke-width="1.5"/>
  <defs><marker id="arrow" markerWidth="8" markerHeight="6" refX="8" refY="3" orient="auto"><path d="M0,0 L8,3 L0,6" fill="#3b82f6"/></marker></defs>
  <rect x="30" y="160" width="660" height="140" rx="8" fill="#1a1a28" stroke="#333" stroke-width="1"/>
  <text x="360" y="185" text-anchor="middle" fill="#888" font-family="monospace" font-size="11">the rendering pipeline</text>
  <rect x="50" y="200" width="110" height="50" rx="6" fill="#1e293b" stroke="#3b82f6" stroke-width="1"/>
  <text x="105" y="222" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="10">you call</text>
  <text x="105" y="238" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="10">app.begin()</text>
  <rect x="180" y="200" width="110" height="50" rx="6" fill="#1e293b" stroke="#10b981" stroke-width="1"/>
  <text x="235" y="222" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="10">layout engine</text>
  <text x="235" y="238" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="10">computes rects</text>
  <rect x="310" y="200" width="110" height="50" rx="6" fill="#1e293b" stroke="#f59e0b" stroke-width="1"/>
  <text x="365" y="222" text-anchor="middle" fill="#f59e0b" font-family="monospace" font-size="10">render tree</text>
  <text x="365" y="238" text-anchor="middle" fill="#f59e0b" font-family="monospace" font-size="10">flattened cmds</text>
  <rect x="440" y="200" width="110" height="50" rx="6" fill="#1e293b" stroke="#ec4899" stroke-width="1"/>
  <text x="495" y="222" text-anchor="middle" fill="#ec4899" font-family="monospace" font-size="10">gpu renderer</text>
  <text x="495" y="238" text-anchor="middle" fill="#ec4899" font-family="monospace" font-size="10">sdf quads</text>
  <rect x="570" y="200" width="110" height="50" rx="6" fill="#1e293b" stroke="#06b6d4" stroke-width="1"/>
  <text x="625" y="222" text-anchor="middle" fill="#06b6d4" font-family="monospace" font-size="10">webgpu</text>
  <text x="625" y="238" text-anchor="middle" fill="#06b6d4" font-family="monospace" font-size="10">single draw call</text>
  <line x1="160" y1="225" x2="180" y2="225" stroke="#555" stroke-width="1"/>
  <line x1="290" y1="225" x2="310" y2="225" stroke="#555" stroke-width="1"/>
  <line x1="420" y1="225" x2="440" y2="225" stroke="#555" stroke-width="1"/>
  <line x1="550" y1="225" x2="570" y2="225" stroke="#555" stroke-width="1"/>
</svg>

## what you get

the framework gives you a way to build user interfaces using zig. you describe your ui as a tree of widgets. each frame, the framework lays out the tree, figures out where everything goes, and sends it to the gpu in one batch.

here is what the kitchen sink example looks like when rendered:

<svg width="500" height="400" viewBox="0 0 500 400" xmlns="http://www.w3.org/2000/svg">
  <rect x="0" y="0" width="500" height="400" rx="10" fill="#0f0f16"/>
  <text x="20" y="28" fill="#ccc" font-family="monospace" font-size="13" font-weight="bold">butterflies kitchen sink</text>
  <text x="20" y="44" fill="#666" font-family="monospace" font-size="10">every widget and pattern in one place</text>
  <rect x="20" y="55" width="55" height="24" rx="4" fill="#3b82f6"/>
  <text x="47" y="71" text-anchor="middle" fill="#fff" font-family="monospace" font-size="10">home</text>
  <rect x="82" y="55" width="65" height="24" rx="4" fill="#232330"/>
  <text x="114" y="71" text-anchor="middle" fill="#aaa" font-family="monospace" font-size="10">settings</text>
  <rect x="154" y="55" width="55" height="24" rx="4" fill="#232330"/>
  <text x="181" y="71" text-anchor="middle" fill="#aaa" font-family="monospace" font-size="10">about</text>
  <rect x="20" y="90" width="105" height="70" rx="8" fill="#191923"/>
  <text x="30" y="110" fill="#888" font-family="monospace" font-size="9">cpu</text>
  <text x="30" y="130" fill="#fff" font-family="monospace" font-size="14" font-weight="bold">42.7%</text>
  <rect x="30" y="140" width="60" height="3" rx="1.5" fill="#3b82f6"/>
  <rect x="132" y="90" width="105" height="70" rx="8" fill="#191923"/>
  <text x="142" y="110" fill="#888" font-family="monospace" font-size="9">memory</text>
  <text x="142" y="130" fill="#fff" font-family="monospace" font-size="14" font-weight="bold">1.2gb</text>
  <rect x="142" y="140" width="60" height="3" rx="1.5" fill="#10b981"/>
  <rect x="244" y="90" width="105" height="70" rx="8" fill="#191923"/>
  <text x="254" y="110" fill="#888" font-family="monospace" font-size="9">latency</text>
  <text x="254" y="130" fill="#fff" font-family="monospace" font-size="14" font-weight="bold">0.8ms</text>
  <rect x="254" y="140" width="60" height="3" rx="1.5" fill="#f59e0b"/>
  <rect x="356" y="90" width="105" height="70" rx="8" fill="#191923"/>
  <text x="366" y="110" fill="#888" font-family="monospace" font-size="9">fps</text>
  <text x="366" y="130" fill="#fff" font-family="monospace" font-size="14" font-weight="bold">120</text>
  <rect x="366" y="140" width="60" height="3" rx="1.5" fill="#ef4444"/>
  <rect x="20" y="170" width="460" height="90" rx="8" fill="#191923"/>
  <text x="30" y="192" fill="#ccc" font-family="monospace" font-size="10">counter demo</text>
  <text x="30" y="210" fill="#888" font-family="monospace" font-size="10">current value: 42</text>
  <rect x="30" y="225" width="80" height="24" rx="4" fill="#3b82f6"/>
  <text x="70" y="241" text-anchor="middle" fill="#fff" font-family="monospace" font-size="9">minus one</text>
  <rect x="118" y="225" width="80" height="24" rx="4" fill="#3b82f6"/>
  <text x="158" y="241" text-anchor="middle" fill="#fff" font-family="monospace" font-size="9">plus one</text>
  <rect x="206" y="225" width="55" height="24" rx="4" fill="#b42828"/>
  <text x="233" y="241" text-anchor="middle" fill="#fff" font-family="monospace" font-size="9">reset</text>
  <rect x="20" y="270" width="460" height="70" rx="8" fill="#191923"/>
  <text x="30" y="292" fill="#ccc" font-family="monospace" font-size="10">progress bars</text>
  <rect x="30" y="305" width="350" height="8" rx="4" fill="#282830"/>
  <rect x="30" y="305" width="262" height="8" rx="4" fill="#3b82f6"/>
  <text x="30" y="330" fill="#888" font-family="monospace" font-size="10">brightness: 75%</text>
  <rect x="30" y="340" width="350" height="8" rx="4" fill="#282830"/>
  <rect x="30" y="340" width="227" height="8" rx="4" fill="#14532d"/>
  <rect x="30" y="355" width="350" height="8" rx="4" fill="#282830"/>
  <rect x="30" y="355" width="115" height="8" rx="4" fill="#531414"/>
  <rect x="20" y="380" width="460" height="10" rx="0" fill="transparent"/>
</svg>

## getting started

you need zig 0.13 and bun. that is it.

```bash
# install bun if you do not have it
curl -fsSL https://bun.sh/install | bash

# clone and enter the repo
git clone https://github.com/renderffx/road-track.git
cd road-track/butterflies

# install npm deps
bun install

# build the wasm binary
zig build wasm-browser

# start the dev server
bun run dev

# open http://localhost:8080
```

the first time you run `zig build wasm-browser` it will take a few seconds. after that it is fast because zig caches everything.

## how to write a widget

here is the simplest possible app. it shows a counter with plus and minus buttons.

```zig
const fwk = @import("root.zig");
const App = fwk.api.App;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;

var app: App = undefined;
var count: i32 = 0;

fn render() void {
    app.begin(.{
        .width = Length.px(400),
        .height = Length.px(300),
        .background = Color.rgb(18, 18, 24),
        .direction = .column,
        .padding = Rect.all(24),
    });

    app.text("count: {d}", .{count});
    app.spacer(0, 16);

    app.row(.{});
    if (app.button(.{}, "minus")) {
        if (count > 0) count -= 1;
    }
    app.spacer(8, 0);
    if (app.button(.{}, "plus")) {
        count +|= 1;
    }
    app.end();

    app.end();
}
```

that is it. you call `app.begin()` to open a container, add stuff inside it, then call `app.end()` to close it. buttons return true when clicked. text uses zig format strings. everything else is handled by the framework.

## the widget catalog

here is every widget you can use. each one works the same way: call it inside a begin/end block.

### text

displays text. uses zig format strings so you can embed values.

```zig
app.text("hello {s}", .{"world"});
app.text("score: {d}", .{42});
app.text("pi is {d:.2}", .{3.14159});
```

### button

a clickable button. returns true when the user clicks it.

```zig
if (app.button(.{}, "click me")) {
    // do something when clicked
}
```

you can style the button with background color, padding, border radius:

```zig
if (app.button(.{
    .background = Color.rgb(180, 40, 40),
    .border_radius = 8,
}, "danger")) {
    // handle danger action
}
```

### slider

a horizontal slider that modifies a value. you give it a pointer to a float and it updates it when the user drags.

```zig
var volume: f32 = 50;
app.slider(.{}, &volume, 0, 100, 300);
app.text("volume: {d:.0}%", .{volume});
```

the last number (300) is the pixel width of the slider track.

### toggle

a switch that flips a boolean. returns true when toggled.

```zig
var dark_mode: bool = true;
if (app.toggle(.{}, &dark_mode)) {
    // state changed
}
app.text("  dark mode", .{});
```

### progress bar

shows a fraction as a filled bar.

```zig
app.progressBar(.{}, 0.65, 400);  // 65% full, 400px wide
```

### dropdown

cycles through a list of options. each click moves to the next option.

```zig
var selected: u32 = 0;
const options = [_][]const u8{ "red", "green", "blue" };
app.dropdown(.{}, &selected, &options);
```

### input

a text input field. you pass it a buffer and a length pointer.

```zig
var buf: [128]u8 = undefined;
var len: u16 = 0;
app.input(.{}, &buf, &len);
```

### colored box

a simple colored rectangle. useful for swatches, dividers, indicators.

```zig
app.coloredBox(Color.rgb(255, 0, 0), 40, 40);  // red, 40x40
```

### spacer

invisible spacing between elements.

```zig
app.spacer(0, 16);  // 0 wide, 16 tall (vertical gap)
app.spacer(8, 0);   // 8 wide, 0 tall (horizontal gap)
```

### row and column

layout containers. row puts children side by side. column stacks them.

```zig
app.row(.{});
app.button(.{}, "left");
app.button(.{}, "right");
app.end();

app.column(.{});
app.text("top", .{});
app.text("bottom", .{});
app.end();
```

### scroll

a scrollable container.

```zig
app.scroll(.{
    .width = Length.px(300),
    .height = Length.px(200),
});
// lots of content here
app.end();
```

## styling

every widget accepts a `StyleProps` struct. you only need to set what you want. everything else uses defaults.

```zig
app.begin(.{
    .width = Length.px(200),
    .height = Length.px(100),
    .background = Color.rgb(25, 25, 35),
    .border_radius = 10,
    .padding = Rect.all(12),
    .direction = .column,
});
```

here is what each property does:

| property      | what it does    | example                                         |
| ------------- | --------------- | ----------------------------------------------- |
| width         | how wide        | `Length.px(200)` or `Length.pct(50)`            |
| height        | how tall        | `Length.px(100)` or `Length.pct(100)`           |
| background    | fill color      | `Color.rgb(25, 25, 35)`                         |
| color         | text color      | `Color.WHITE`                                   |
| border_radius | rounded corners | `border_radius = 10`                            |
| padding       | inner spacing   | `Rect.all(12)` or `Rect{ .top = 8, .left = 4 }` |
| margin        | outer spacing   | `Rect.all(8)`                                   |
| direction     | row or column   | `.direction = .row`                             |
| opacity       | transparency    | `opacity = 0.5`                                 |
| z_index       | layer order     | `z_index = 10`                                  |

### colors

you can make colors three ways:

```zig
Color.rgb(255, 128, 0)           // from red, green, blue
Color.rgba(255, 128, 0, 128)     // with alpha
Color.fromHex(0xFF8000)           // from hex code
```

### lengths

```zig
Length.px(200)     // 200 pixels
Length.pct(50)     // 50% of parent
Length.auto()      // fit content
Length.fill()      // fill remaining space
```

## the full pipeline

here is exactly what happens every frame, from your zig code to pixels on screen:

<svg width="700" height="350" viewBox="0 0 700 350" xmlns="http://www.w3.org/2000/svg">
  <rect x="0" y="0" width="700" height="350" rx="10" fill="#0f0f16"/>
  <text x="350" y="25" text-anchor="middle" fill="#888" font-family="monospace" font-size="11">what happens each frame</text>
  <rect x="20" y="45" width="160" height="90" rx="8" fill="#1a1a28" stroke="#3b82f6" stroke-width="1"/>
  <text x="100" y="68" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="10" font-weight="bold">step 1: describe</text>
  <text x="100" y="85" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">you call begin, text,</text>
  <text x="100" y="100" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">button, slider, end</text>
  <text x="100" y="115" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">this builds a tree</text>
  <rect x="200" y="45" width="160" height="90" rx="8" fill="#1a1a28" stroke="#10b981" stroke-width="1"/>
  <text x="280" y="68" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="10" font-weight="bold">step 2: layout</text>
  <text x="280" y="85" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">engine computes</text>
  <text x="280" y="100" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">x, y, width, height</text>
  <text x="280" y="115" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">for every node</text>
  <rect x="380" y="45" width="160" height="90" rx="8" fill="#1a1a28" stroke="#f59e0b" stroke-width="1"/>
  <text x="460" y="68" text-anchor="middle" fill="#f59e0b" font-family="monospace" font-size="10" font-weight="bold">step 3: flatten</text>
  <text x="460" y="85" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">tree becomes a</text>
  <text x="460" y="100" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">flat list of render</text>
  <text x="460" y="115" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">commands (quads)</text>
  <rect x="560" y="45" width="120" height="90" rx="8" fill="#1a1a28" stroke="#ec4899" stroke-width="1"/>
  <text x="620" y="68" text-anchor="middle" fill="#ec4899" font-family="monospace" font-size="10" font-weight="bold">step 4: draw</text>
  <text x="620" y="85" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">webgpu renders</text>
  <text x="620" y="100" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">all quads in a</text>
  <text x="620" y="115" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">single draw call</text>
  <line x1="180" y1="90" x2="200" y2="90" stroke="#555" stroke-width="1.5"/>
  <line x1="360" y1="90" x2="380" y2="90" stroke="#555" stroke-width="1.5"/>
  <line x1="540" y1="90" x2="560" y2="90" stroke="#555" stroke-width="1.5"/>
  <rect x="20" y="160" width="660" height="170" rx="8" fill="#1a1a28" stroke="#333" stroke-width="1"/>
  <text x="350" y="185" text-anchor="middle" fill="#888" font-family="monospace" font-size="11">inside the wasm binary</text>
  <rect x="40" y="200" width="120" height="50" rx="6" fill="#1e293b" stroke="#3b82f6" stroke-width="1"/>
  <text x="100" y="220" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="9">signal graph</text>
  <text x="100" y="238" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">dirty tracking</text>
  <rect x="180" y="200" width="120" height="50" rx="6" fill="#1e293b" stroke="#10b981" stroke-width="1"/>
  <text x="240" y="220" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="9">ecs registry</text>
  <text x="240" y="238" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">entity slots</text>
  <rect x="320" y="200" width="120" height="50" rx="6" fill="#1e293b" stroke="#f59e0b" stroke-width="1"/>
  <text x="380" y="220" text-anchor="middle" fill="#f59e0b" font-family="monospace" font-size="9">style store</text>
  <text x="380" y="238" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">2048 styles</text>
  <rect x="460" y="200" width="120" height="50" rx="6" fill="#1e293b" stroke="#ec4899" stroke-width="1"/>
  <text x="520" y="220" text-anchor="middle" fill="#ec4899" font-family="monospace" font-size="9">layout engine</text>
  <text x="520" y="238" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">flexbox subset</text>
  <rect x="600" y="200" width="60" height="50" rx="6" fill="#1e293b" stroke="#06b6d4" stroke-width="1"/>
  <text x="630" y="220" text-anchor="middle" fill="#06b6d4" font-family="monospace" font-size="9">math</text>
  <text x="630" y="238" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">simd</text>
  <rect x="40" y="265" width="620" height="40" rx="6" fill="#1e293b" stroke="#a855f7" stroke-width="1"/>
  <text x="350" y="290" text-anchor="middle" fill="#a855f7" font-family="monospace" font-size="9">memory: slab allocator (entities) + arena allocator (per frame) + string interning (fNV-1a)</text>
</svg>

## the kitchen sink example

the file `src/examples_kitchen_sink.zig` shows every feature in one app. it has:

- a tab bar that switches between three views
- metric cards showing live data
- a counter with increment, decrement, and reset
- progress bars that respond to a slider
- a dark mode toggle
- a dropdown selector
- a text input field
- color swatches

to run it, you point the main entry to `renderApp()` instead of the default example. or just read the source to see how each widget is used.

the test suite in that file verifies that every tab renders, every widget works, and the counter behaves correctly.

```
zig build test
```

this runs all the zig unit tests including the kitchen sink tests.

## memory model

butterflies does zero heap allocations at runtime. here is how:

<svg width="600" height="200" viewBox="0 0 600 200" xmlns="http://www.w3.org/2000/svg">
  <rect x="0" y="0" width="600" height="200" rx="10" fill="#0f0f16"/>
  <text x="300" y="25" text-anchor="middle" fill="#888" font-family="monospace" font-size="11">memory layout</text>
  <rect x="20" y="45" width="170" height="130" rx="8" fill="#1a1a28" stroke="#3b82f6" stroke-width="1"/>
  <text x="105" y="68" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="10" font-weight="bold">slab allocator</text>
  <text x="105" y="88" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">fixed size blocks</text>
  <text x="105" y="103" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">entities, styles,</text>
  <text x="105" y="118" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">layout nodes</text>
  <text x="105" y="140" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">alloc: O(1) pop from free list</text>
  <text x="105" y="155" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">free: O(1) push to free list</text>
  <rect x="215" y="45" width="170" height="130" rx="8" fill="#1a1a28" stroke="#10b981" stroke-width="1"/>
  <text x="300" y="68" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="10" font-weight="bold">arena allocator</text>
  <text x="300" y="88" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">bump pointer</text>
  <text x="300" y="103" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">per frame scratch</text>
  <text x="300" y="118" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">text buffers, temp</text>
  <text x="300" y="140" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">alloc: advance pointer</text>
  <text x="300" y="155" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">free: reset to start</text>
  <rect x="410" y="45" width="170" height="130" rx="8" fill="#1a1a28" stroke="#f59e0b" stroke-width="1"/>
  <text x="495" y="68" text-anchor="middle" fill="#f59e0b" font-family="monospace" font-size="10" font-weight="bold">string interning</text>
  <text x="495" y="88" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">fNV-1a hash</text>
  <text x="495" y="103" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">deduplicates strings</text>
  <text x="495" y="118" text-anchor="middle" fill="#999" font-family="monospace" font-size="9">one copy per unique str</text>
  <text x="495" y="140" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">lookup: O(1) hash map</text>
  <text x="495" y="155" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">store: grow-only pool</text>
</svg>

the slab allocator is the workhorse. it pre-allocates a fixed number of blocks (2048 styles, 1024 entities, 4096 effects). when you need a new entity, it pops from a free list. when you are done, it pushes back. no malloc, no free, no gc.

the arena allocator is used for temporary data that lives only one frame. text buffers, format strings, intermediate layout results. at the end of the frame, the arena resets to the beginning. everything is gone. ready for next frame.

string interning means if you use the same string in 100 places, it only exists once in memory. the fNV-1a hash gives you O(1) lookups.

## signals and reactivity

butterflies has a reactive signal graph. when a signal changes, anything that depends on it gets re-evaluated.

```zig
// signals are created through the wasm api
// nz_create_signal(0.0) -> returns an id
// nz_set_signal(id, new_value)
// nz_get_signal(id) -> reads the value

// the framework tracks which signals each effect reads
// when you call nz_set_signal, all dependent effects re-run
```

the signal system supports:

- automatic dependency tracking (reads during effect execution register dependencies)
- batch updates (multiple signal changes in one tick)
- version numbers (check if a signal changed since last read)
- overflow sentinel (0xFFFFFFFF means invalid/unset)

<svg width="500" height="160" viewBox="0 0 500 160" xmlns="http://www.w3.org/2000/svg">
  <rect x="0" y="0" width="500" height="160" rx="10" fill="#0f0f16"/>
  <text x="250" y="22" text-anchor="middle" fill="#888" font-family="monospace" font-size="11">signal dependency graph</text>
  <rect x="30" y="45" width="90" height="40" rx="6" fill="#1e293b" stroke="#3b82f6" stroke-width="1"/>
  <text x="75" y="70" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="10">signal A</text>
  <rect x="30" y="100" width="90" height="40" rx="6" fill="#1e293b" stroke="#3b82f6" stroke-width="1"/>
  <text x="75" y="125" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="10">signal B</text>
  <rect x="200" y="45" width="90" height="40" rx="6" fill="#1e293b" stroke="#10b981" stroke-width="1"/>
  <text x="245" y="70" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="10">effect 1</text>
  <rect x="200" y="100" width="90" height="40" rx="6" fill="#1e293b" stroke="#10b981" stroke-width="1"/>
  <text x="245" y="125" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="10">effect 2</text>
  <rect x="370" y="70" width="100" height="40" rx="6" fill="#1e293b" stroke="#f59e0b" stroke-width="1"/>
  <text x="420" y="95" text-anchor="middle" fill="#f59e0b" font-family="monospace" font-size="10">re-render</text>
  <line x1="120" y1="65" x2="200" y2="65" stroke="#555" stroke-width="1"/>
  <line x1="120" y1="120" x2="200" y2="120" stroke="#555" stroke-width="1"/>
  <line x1="120" y1="65" x2="200" y2="120" stroke="#555" stroke-width="1" stroke-dasharray="4"/>
  <line x1="290" y1="65" x2="370" y2="90" stroke="#555" stroke-width="1"/>
  <line x1="290" y1="120" x2="370" y2="90" stroke="#555" stroke-width="1"/>
</svg>

## testing

there are three levels of tests:

### zig unit tests

these test the framework internals. signals, memory, layout, math. they run fast and do not need a browser.

```bash
zig build test
```

### browser e2e tests

these use playwright to open a real browser, load the wasm, and verify it works.

```bash
bun run test:e2e
```

### the full suite

this runs everything: zig tests, browser tests, security checks, performance benchmarks, accessibility audits, visual regression, and bdd step definitions.

```bash
bun run nuclear
```

that one command builds, tests, measures coverage, runs mutation testing, and gives you a full quality report.

## project structure

```
butterflies/
  src/
    api.zig              the app struct with all widgets
    wasm_entry.zig       wasm exports (nz_init, nz_tick, etc)
    core/
      signal.zig         reactive signals
      effect.zig         effect system (4096 slots)
      batch.zig          batched updates
      ecs.zig            entity component system
      slot_map.zig       generational handles
      benchmark.zig      timing and stats
      profiler.zig       scoped profiling
      frame_scheduler.zig fixed timestep
    ui/
      style.zig          colors, lengths, styles (2048 slots)
      layout.zig         flexbox layout engine
      component.zig      element store
      render_tree.zig    tree flattening
      event_dispatch.zig input events
    renderer/
      webgpu.zig         gpu device management
      gpu_render.zig     sdf quad rendering
      webgpu_api.zig     webgpu bindings
    memory/
      slab.zig           slab allocator
      arena.zig          arena allocator
      string_intern.zig  fNV-1a string dedup
    math/
      simd.zig           vec2, vec3, vec4, mat4
    threading/
      lockfree_queue.zig spsc lock-free queue
      worker_pool.zig    thread pool
  web/
    index.html           entry page (csp hardened)
    framework.js         browser runtime
    shaders.wgsl         webgpu shaders
  tests/
    e2e.spec.js          playwright e2e
    security/            security tests
    performance/         perf regression
    accessibility/       a11y tests
    visual/              screenshot tests
    browser/             cdp browser tests
    utils/               test helpers
  scripts/
    quality-gate.js      full quality pipeline
    coverage.js          coverage analysis
    mutation-test.js     mutation testing
    qa-checklist.js      automated qa checks
```

## building for production

```bash
# builds with size budget (fails if > 2mb)
bun run build:prod:check

# the output is at:
# zig-out/wasm/butterflies-browser.wasm
```

for deployment, copy the `web/` folder and the wasm binary to any static host. there is an nginx config included if you want to serve it yourself.

```bash
# quick test with nginx
cp nginx.conf /etc/nginx/sites-available/butterflies.conf
ln -s /etc/nginx/sites-available/butterflies.conf /etc/nginx/sites-enabled/
nginx -t && systemctl reload nginx
```

## browser support

you need a browser with webgpu. that means chrome 113+, edge 113+, or opera 99+. firefox and safari do not support webgpu yet.

the framework itself (zig to wasm) works in any modern browser. only the rendering part needs webgpu.

## performance targets

the framework is designed for speed. here are the targets:

| metric                 | target                         |
| ---------------------- | ------------------------------ |
| average frame time     | less than 1ms                  |
| p99 frame time         | less than 5ms                  |
| wasm binary size       | less than 2mb                  |
| memory per frame       | zero allocations               |
| render calls per frame | 1 (batched)                    |
| layout computation     | sub-millisecond for 1000 nodes |

## how it renders

the renderer uses signed distance fields (sdf) to draw rounded rectangles. instead of rasterizing pixels, the gpu computes whether each pixel is inside or outside the shape. this means:

- one draw call for the entire ui
- resolution independent (looks sharp at any zoom)
- rounded corners for free (just a math formula)
- no texture atlas needed

the vertex shader receives position, uv, color, and corner radius for each quad. the fragment shader computes the sdf and outputs the pixel color. alpha blending handles overlap.

<svg width="400" height="180" viewBox="0 0 400 180" xmlns="http://www.w3.org/2000/svg">
  <rect x="0" y="0" width="400" height="180" rx="10" fill="#0f0f16"/>
  <text x="200" y="22" text-anchor="middle" fill="#888" font-family="monospace" font-size="11">sdf rendering of a rounded box</text>
  <rect x="40" y="50" width="140" height="80" rx="12" fill="#3b82f6" fill-opacity="0.3" stroke="#3b82f6" stroke-width="1.5"/>
  <text x="110" y="95" text-anchor="middle" fill="#3b82f6" font-family="monospace" font-size="10">rounded rect</text>
  <text x="110" y="110" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">border_radius = 12</text>
  <line x1="210" y1="90" x2="230" y2="90" stroke="#555" stroke-width="1"/>
  <rect x="240" y="50" width="140" height="80" rx="0" fill="#10b981" fill-opacity="0.3" stroke="#10b981" stroke-width="1.5"/>
  <text x="310" y="95" text-anchor="middle" fill="#10b981" font-family="monospace" font-size="10">sharp rect</text>
  <text x="310" y="110" text-anchor="middle" fill="#666" font-family="monospace" font-size="8">border_radius = 0</text>
  <text x="200" y="155" text-anchor="middle" fill="#666" font-family="monospace" font-size="9">the gpu computes distance to edge per pixel, no rasterization needed</text>
</svg>

## license

mit. do whatever you want with it.
