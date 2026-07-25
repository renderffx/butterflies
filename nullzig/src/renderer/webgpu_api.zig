const std = @import("std");
const testing = std.testing;

pub const DeviceType = enum(u8) { discrete, integrated, cpu, virtual };
pub const BufferUsage = packed struct(u32) {
    map_read: bool = false,
    map_write: bool = false,
    copy_src: bool = false,
    copy_dst: bool = false,
    index: bool = false,
    vertex: bool = false,
    uniform: bool = false,
    storage: bool = false,
    indirect: bool = false,
    query_resolve: bool = false,
    _padding: u22 = 0,
};

pub const ShaderStage = packed struct(u32) {
    vertex: bool = false,
    fragment: bool = false,
    compute: bool = false,
    _padding: u29 = 0,
};

pub const VertexFormat = enum(u8) {
    float32x1,
    float32x2,
    float32x3,
    float32x4,
    uint32x1,
    uint32x2,
    uint32x3,
    uint32x4,
    sint32x1,
    sint32x2,
    sint32x3,
    sint32x4,
    float16x2,
    float16x4,
    unorm8x2,
    unorm8x4,
    snorm8x2,
    snorm8x4,
    unorm16x2,
    unorm16x4,
};

pub const VertexAttribute = struct {
    format: VertexFormat = .float32x2,
    offset: u32 = 0,
    shader_location: u32 = 0,
};

pub const VertexBufferLayout = struct {
    stride: u32 = 0,
    step_mode: enum(u8) { vertex, instance } = .vertex,
    attributes: [16]VertexAttribute = undefined,
    attribute_count: u8 = 0,
};

pub const CompareFunction = enum(u8) { never, less, less_equal, greater, greater_equal, equal, not_equal, always };
pub const BlendFactor = enum(u8) { zero, one, src_color, one_minus_src_color, src_alpha, one_minus_src_alpha, dst_alpha, one_minus_dst_alpha };
pub const PrimitiveTopology = enum(u8) { point_list, line_list, line_strip, triangle_list, triangle_strip };
pub const IndexFormat = enum(u8) { uint16, uint32 };
pub const FilterMode = enum(u8) { nearest, linear };
pub const MipmapMode = enum(u8) { nearest, linear };
pub const AddressMode = enum(u8) { clamp_to_edge, repeat, mirror_repeat };
pub const TextureFormat = enum(u8) { rgba8_unorm, rgba8_srgb, bgra8_unorm, rgba16_float, depth24_plus, depth32_float };
pub const LoadOp = enum(u8) { clear, load, undefined };
pub const StoreOp = enum(u8) { store, discard, undefined };

pub const Color = extern struct { r: f64 = 0, g: f64 = 0, b: f64 = 0, a: f64 = 1 };

pub const Rect2D = struct { x: i32 = 0, y: i32 = 0, w: u32 = 0, h: u32 = 0 };

pub const BufferHandle = u32;
pub const TextureHandle = u32;
pub const SamplerHandle = u32;
pub const PipelineHandle = u32;
pub const BindGroupHandle = u32;
pub const ShaderHandle = u32;
pub const RenderPassHandle = u32;

pub const BufferDescriptor = struct {
    label: [64]u8 = undefined,
    label_len: u8 = 0,
    size: u64 = 0,
    usage: BufferUsage = .{},
    mapped_at_creation: bool = false,
};

pub const TextureDescriptor = struct {
    label: [64]u8 = undefined,
    label_len: u8 = 0,
    width: u32 = 1,
    height: u32 = 1,
    depth_or_array_layers: u32 = 1,
    mip_level_count: u32 = 1,
    sample_count: u32 = 1,
    format: TextureFormat = .rgba8_unorm,
    usage: struct { copy_dst: bool = false, texture_binding: bool = false, render_attachment: bool = false } = .{},
};

pub const SamplerDescriptor = struct {
    mag_filter: FilterMode = .nearest,
    min_filter: FilterMode = .nearest,
    mipmap_filter: MipmapMode = .nearest,
    address_mode_u: AddressMode = .clamp_to_edge,
    address_mode_v: AddressMode = .clamp_to_edge,
    address_mode_w: AddressMode = .clamp_to_edge,
};

pub const ColorTargetState = struct {
    format: TextureFormat = .rgba8_unorm,
    blend_enabled: bool = false,
    src_blend: BlendFactor = .src_alpha,
    dst_blend: BlendFactor = .one_minus_src_alpha,
    write_mask: u8 = 0xF,
};

pub const DepthStencilState = struct {
    format: TextureFormat = .depth24_plus,
    depth_write_enabled: bool = false,
    depth_compare: CompareFunction = .always,
};

pub const RenderPipelineDescriptor = struct {
    vertex_shader: ShaderHandle = 0,
    fragment_shader: ShaderHandle = 0,
    vertex_layout: VertexBufferLayout = .{},
    targets: [8]ColorTargetState = undefined,
    target_count: u8 = 1,
    depth_stencil: ?DepthStencilState = null,
    primitive_topology: PrimitiveTopology = .triangle_list,
    index_format: IndexFormat = .uint32,
    cull_mode: enum(u8) { none, front, back, front_and_back } = .back,
};

pub const ComputePipelineDescriptor = struct {
    compute_shader: ShaderHandle = 0,
    workgroup_size: [3]u32 = .{ 64, 1, 1 },
};

pub const RenderPassAttachment = struct {
    texture: TextureHandle = 0,
    load_op: LoadOp = .clear,
    store_op: StoreOp = .store,
    clear_value: Color = .{},
};

pub const DeviceLimits = struct {
    max_texture_dimension_1d: u32 = 8192,
    max_texture_dimension_2d: u32 = 8192,
    max_texture_dimension_3d: u32 = 2048,
    max_texture_array_layers: u32 = 256,
    max_bind_groups: u32 = 4,
    max_uniform_buffer_binding_size: u64 = 65536,
    max_storage_buffer_binding_size: u64 = 128 * 1024 * 1024,
    max_vertex_buffers: u32 = 8,
    max_vertex_attributes: u32 = 16,
    max_vertex_buffer_array_stride: u32 = 2048,
    max_compute_workgroup_size: [3]u32 = .{ 256, 256, 64 },
    max_compute_invocations_per_workgroup: u32 = 256,
    max_compute_workgroups_per_dimension: u32 = 65535,
    max_storage_buffers_per_shader_stage: u32 = 8,
    max_textures_per_shader_stage: u32 = 16,
    max_samplers_per_shader_stage: u32 = 16,
};

pub const DeviceInfo = struct {
    device_type: DeviceType = .discrete,
    name: [256]u8 = undefined,
    name_len: u8 = 0,
    vendor: u32 = 0,
    driver_version: u32 = 0,
    limits: DeviceLimits = .{},
};

pub const QueueSubmit = struct {
    command_buffers: [64]u32 = undefined,
    command_count: u8 = 0,
};

pub const GpuDevice = struct {
    const Self = @This();

    info: DeviceInfo = .{},
    buffers: [4096]BufferInfo = undefined,
    buffer_count: u32 = 0,
    textures: [4096]TextureInfo = undefined,
    texture_count: u32 = 0,
    samplers: [1024]SamplerInfo = undefined,
    sampler_count: u32 = 0,
    render_pipelines: [1024]RenderPipelineDescriptor = undefined,
    render_pipeline_count: u32 = 0,
    compute_pipelines: [256]ComputePipelineDescriptor = undefined,
    compute_pipeline_count: u32 = 0,
    shaders: [512]ShaderInfo = undefined,
    shader_count: u32 = 0,
    queue_submits: u64 = 0,
    total_gpu_bytes: u64 = 0,

    const BufferInfo = struct {
        handle: BufferHandle = 0,
        size: u64 = 0,
        usage: BufferUsage = .{},
        mapped: bool = false,
    };

    const TextureInfo = struct {
        handle: TextureHandle = 0,
        width: u32 = 0,
        height: u32 = 0,
        format: TextureFormat = .rgba8_unorm,
    };

    const SamplerInfo = struct {
        handle: SamplerHandle = 0,
    };

    const ShaderInfo = struct {
        handle: ShaderHandle = 0,
        stage: ShaderStage = .{},
        byte_size: u32 = 0,
    };

    pub fn init() Self {
        return .{};
    }

    pub fn createBuffer(self: *Self, desc: BufferDescriptor) ?BufferHandle {
        if (self.buffer_count >= 4096) return null;
        const handle = self.buffer_count;
        self.buffers[self.buffer_count] = .{
            .handle = handle,
            .size = desc.size,
            .usage = desc.usage,
            .mapped = desc.mapped_at_creation,
        };
        self.buffer_count += 1;
        self.total_gpu_bytes +|= desc.size;
        return handle;
    }

    pub fn destroyBuffer(self: *Self, handle: BufferHandle) void {
        if (handle < self.buffer_count) {
            const buf_size = self.buffers[handle].size;
            self.total_gpu_bytes -|= buf_size;
            if (handle != self.buffer_count - 1) {
                self.buffers[handle] = self.buffers[self.buffer_count - 1];
                self.buffers[handle].handle = handle;
            }
            self.buffer_count -|= 1;
        }
    }

    pub fn createTexture(self: *Self, desc: TextureDescriptor) ?TextureHandle {
        if (self.texture_count >= 4096) return null;
        const handle = self.texture_count;
        const byte_size = @as(u64, desc.width) * desc.height * desc.depth_or_array_layers * 4;
        self.textures[self.texture_count] = .{
            .handle = handle,
            .width = desc.width,
            .height = desc.height,
            .format = desc.format,
        };
        self.texture_count += 1;
        self.total_gpu_bytes +|= byte_size;
        return handle;
    }

    pub fn destroyTexture(self: *Self, handle: TextureHandle) void {
        if (handle < self.texture_count) {
            const t = self.textures[handle];
            const byte_size = @as(u64, t.width) * t.height * 4;
            self.total_gpu_bytes -|= byte_size;
            if (handle != self.texture_count - 1) {
                self.textures[handle] = self.textures[self.texture_count - 1];
                self.textures[handle].handle = handle;
            }
            self.texture_count -|= 1;
        }
    }

    pub fn createSampler(self: *Self, _: SamplerDescriptor) ?SamplerHandle {
        if (self.sampler_count >= 1024) return null;
        const handle = self.sampler_count;
        self.samplers[self.sampler_count] = .{ .handle = handle };
        self.sampler_count += 1;
        return handle;
    }

    pub fn createShader(self: *Self, stage: ShaderStage, byte_size: u32) ?ShaderHandle {
        if (self.shader_count >= 512) return null;
        const handle = self.shader_count;
        self.shaders[self.shader_count] = .{
            .handle = handle,
            .stage = stage,
            .byte_size = byte_size,
        };
        self.shader_count += 1;
        return handle;
    }

    pub fn createRenderPipeline(self: *Self, desc: RenderPipelineDescriptor) ?PipelineHandle {
        if (self.render_pipeline_count >= 1024) return null;
        const handle = self.render_pipeline_count;
        self.render_pipelines[self.render_pipeline_count] = desc;
        self.render_pipeline_count += 1;
        return handle;
    }

    pub fn createComputePipeline(self: *Self, desc: ComputePipelineDescriptor) ?PipelineHandle {
        if (self.compute_pipeline_count >= 256) return null;
        const handle = self.compute_pipeline_count;
        self.compute_pipelines[self.compute_pipeline_count] = desc;
        self.compute_pipeline_count += 1;
        return handle;
    }

    pub fn submitQueue(self: *Self, submit: QueueSubmit) void {
        self.queue_submits +|= 1;
        _ = submit;
    }

    pub fn memoryUsed(self: *const Self) u64 {
        return self.total_gpu_bytes;
    }
};

// ====================== TESTS ======================

test "GpuDevice: init" {
    var dev = GpuDevice.init();
    try testing.expectEqual(@as(u32, 0), dev.buffer_count);
    try testing.expectEqual(@as(u64, 0), dev.memoryUsed());
}

test "GpuDevice: create buffer" {
    var dev = GpuDevice.init();
    const buf = dev.createBuffer(.{ .size = 1024, .usage = .{ .vertex = true } });
    try testing.expect(buf != null);
    try testing.expectEqual(@as(u32, 1), dev.buffer_count);
    try testing.expectEqual(@as(u64, 1024), dev.memoryUsed());
}

test "GpuDevice: destroy buffer" {
    var dev = GpuDevice.init();
    const buf = dev.createBuffer(.{ .size = 1024 }).?;
    dev.destroyBuffer(buf);
    try testing.expectEqual(@as(u32, 0), dev.buffer_count);
    try testing.expectEqual(@as(u64, 0), dev.memoryUsed());
}

test "GpuDevice: create texture" {
    var dev = GpuDevice.init();
    const tex = dev.createTexture(.{ .width = 512, .height = 512 });
    try testing.expect(tex != null);
    try testing.expectEqual(@as(u32, 512), dev.textures[0].width);
}

test "GpuDevice: create sampler" {
    var dev = GpuDevice.init();
    const samp = dev.createSampler(.{ .mag_filter = .linear });
    try testing.expect(samp != null);
    try testing.expectEqual(@as(u32, 1), dev.sampler_count);
}

test "GpuDevice: create shader" {
    var dev = GpuDevice.init();
    const sh = dev.createShader(.{ .vertex = true }, 4096);
    try testing.expect(sh != null);
    try testing.expectEqual(@as(u32, 4096), dev.shaders[0].byte_size);
}

test "GpuDevice: create render pipeline" {
    var dev = GpuDevice.init();
    const pipe = dev.createRenderPipeline(.{});
    try testing.expect(pipe != null);
    try testing.expectEqual(@as(u32, 1), dev.render_pipeline_count);
}

test "GpuDevice: create compute pipeline" {
    var dev = GpuDevice.init();
    const pipe = dev.createComputePipeline(.{ .workgroup_size = .{ 128, 1, 1 } });
    try testing.expect(pipe != null);
    try testing.expectEqual(@as(u32, 1), dev.compute_pipeline_count);
}

test "GpuDevice: queue submit" {
    var dev = GpuDevice.init();
    dev.submitQueue(.{});
    try testing.expectEqual(@as(u64, 1), dev.queue_submits);
}

test "GpuDevice: limits" {
    const dev = GpuDevice.init();
    try testing.expectEqual(@as(u32, 8192), dev.info.limits.max_texture_dimension_2d);
    try testing.expectEqual(@as(u32, 256), dev.info.limits.max_compute_invocations_per_workgroup);
}

test "GpuDevice: buffer overflow" {
    var dev = GpuDevice.init();
    var i: u32 = 0;
    while (i < 4096) : (i += 1) {
        _ = dev.createBuffer(.{ .size = 64 });
    }
    try testing.expect(dev.createBuffer(.{ .size = 64 }) == null);
}

// ====================== PERF ======================

test "perf: create+destroy 100K buffers" {
    var dev = GpuDevice.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const b = dev.createBuffer(.{ .size = 256 }).?;
        dev.destroyBuffer(b);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: create 4K textures" {
    var dev = GpuDevice.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 4096) : (i += 1) {
        _ = dev.createTexture(.{ .width = 256, .height = 256 });
    }
    try testing.expect(timer.read() < 200_000_000);
}

// ====================== WASM / WebGPU COMPAT ======================

pub const WasmGpuBridge = struct {
    const Self = @This();

    device: GpuDevice = .{},
    command_queue: [64]CommandBuffer = undefined,
    command_count: u32 = 0,

    pub const CommandType = enum(u8) {
        create_buffer,
        create_texture,
        create_render_pipeline,
        create_compute_pipeline,
        write_buffer,
        copy_buffer_to_texture,
        begin_render_pass,
        end_render_pass,
        set_pipeline,
        set_bind_group,
        draw,
        draw_indexed,
        dispatch_workgroups,
        submit,
    };

    pub const CommandBuffer = struct {
        cmd_type: CommandType = .submit,
        data: [64]u8 = undefined,
    };

    pub fn init() Self {
        return .{ .device = GpuDevice.init() };
    }

    pub fn queueCreateBuffer(self: *Self, desc: BufferDescriptor) ?BufferHandle {
        return self.device.createBuffer(desc);
    }

    pub fn queueWriteBuffer(self: *Self, handle: BufferHandle, data: []const u8) void {
        if (self.command_count < 64) {
            self.command_queue[self.command_count] = .{
                .cmd_type = .write_buffer,
            };
            _ = handle;
            _ = data;
            self.command_count += 1;
        }
    }

    pub fn queueSubmit(self: *Self) void {
        self.device.submitQueue(.{});
        self.command_count = 0;
    }

    pub fn flushCommands(self: *Self) u32 {
        const count = self.command_count;
        self.command_count = 0;
        return count;
    }
};

test "WasmGpuBridge: init" {
    const bridge = WasmGpuBridge.init();
    try testing.expectEqual(@as(u32, 0), bridge.command_count);
}

test "WasmGpuBridge: queue operations" {
    var bridge = WasmGpuBridge.init();
    const buf = bridge.queueCreateBuffer(.{ .size = 4096 });
    try testing.expect(buf != null);
    bridge.queueWriteBuffer(buf.?, &[_]u8{ 1, 2, 3, 4 });
    try testing.expectEqual(@as(u32, 1), bridge.command_count);
    bridge.queueSubmit();
    try testing.expectEqual(@as(u32, 0), bridge.command_count);
}
