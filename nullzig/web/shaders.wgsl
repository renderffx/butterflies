struct Uniforms {
    resolution: vec2<f32>,
    time: f32,
    padding: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;

struct VertexInput {
    @location(0) position: vec2<f32>,
    @location(1) uv: vec2<f32>,
    @location(2) color: vec4<f32>,
    @location(3) params: f32,
};

struct VertexOutput {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
    @location(1) color: vec4<f32>,
    @location(2) rect: vec2<f32>,
    @location(3) corner_radius: f32,
};

fn sdfRoundedBox(p: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
    let q = abs(p) - b + vec2<f32>(r);
    return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

@vertex
fn vs_main(input: VertexInput) -> VertexOutput {
    var output: VertexOutput;
    let clip_pos = vec2<f32>(
        (input.position.x / uniforms.resolution.x) * 2.0 - 1.0,
        1.0 - (input.position.y / uniforms.resolution.y) * 2.0
    );
    output.position = vec4<f32>(clip_pos, 0.0, 1.0);
    output.uv = input.uv;
    output.color = input.color;
    output.rect = input.position;
    output.corner_radius = input.params;
    return output;
}

@fragment
fn fs_main(input: VertexOutput) -> @location(0) vec4<f32> {
    let radius = input.corner_radius;
    if (radius <= 0.001) {
        return input.color;
    }

    let dx = abs(dFdx(input.uv.x));
    let dy = abs(dFdy(input.uv.y));
    let size_px = vec2<f32>(1.0 / max(dx, 0.0001), 1.0 / max(dy, 0.0001));

    let local = (input.uv - vec2<f32>(0.5)) * size_px;

    let d = sdfRoundedBox(local, size_px * 0.5, radius);

    let aa = fwidth(d);
    let alpha = 1.0 - smoothstep(-aa, aa, d);
    return vec4<f32>(input.color.rgb, input.color.a * alpha);
}
