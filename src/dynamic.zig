const std = @import("std");
const builtin = @import("builtin");

pub const Report = struct {
    ops: u64,
    payload_bytes: u64,
    displacement_bytes: u64,

    /// Varpi (ϖ): The Rheosimpliciality Metric.
    ///
    /// Measures the "Structural Viscosity" or "Geometric Torsion" of the access pattern.
    /// It is the ratio of Physical Displacement to Logical Payload.
    ///
    /// * 0.0:  Hyper-Efficient (Registers). No memory bus traffic.
    /// * 1.0:  Massless (Coherent). The structure matches the hardware atom (Cache Line).
    /// * >1.0: Massive (Twisted). High resistance; sparse reads or misalignment.
    pub fn varpi(self: Report) f64 {
        if (self.payload_bytes == 0) return 0.0;
        const metric = @as(f64, @floatFromInt(self.displacement_bytes)) /
                       @as(f64, @floatFromInt(self.payload_bytes));
        return metric;
    }

    pub fn format(
        self: Report,
        comptime fmt: []const u8,
        options: std.fmt.FormatOptions,
        writer: anytype,
    ) !void {
        _ = fmt;
        _ = options;

        try writer.print(
            \\
            \\[ friction report ]
            \\-------------------
            \\Ops:           {d}
            \\Payload:       {d} bytes
            \\Displacement:  {d} bytes
            \\
            \\Varpi (ϖ):     {d:.4}x (Overhead. "1.0" is ideal.)
            \\
            , .{
                self.ops,
                self.payload_bytes,
                self.displacement_bytes,
                self.varpi(),
            });
    }
};

pub const Config = struct {
    granularity: usize = default_granularity,

    /// Minimum size of a memory read/write operation.
    /// Accessing 1 byte physically transfers `granularity` bytes.
    ///
    /// * 64 bytes: Standard x86_64 and most ARM (Zen 5, Neoverse).
    /// * 128 bytes: Apple Silicon (M-Series).
    pub const default_granularity = blk: {
        // ARM64?
        if (builtin.cpu.arch == .aarch64) {
            // Check if the CPU model name starts with "apple"
            // (e.g. "apple_m1", "apple_m2", "apple_a14")
            const cpu_name = builtin.cpu.model.name;
            if (std.mem.startsWith(u8, cpu_name, "apple")) {
                break :blk 128;
            }
        }

        // Default for all other current platforms.
        break :blk 64;
    };
};

pub fn Tracker(comptime config: Config) type {
    return struct {
        const Self = @This();

        last_addr: usize = 0,
        total_ops: u64 = 0,
        total_payload: u64 = 0,
        total_displacement: u64 = 0,

        pub fn init() Self {
            return Self{};
        }

        /// Log a memory interaction.
        /// Tracks the movement of the read head (Seek) and the physical transfer (Scan).
        pub inline fn track(self: *Self, addr: usize, size: usize) void {
            self.total_ops += 1;
            self.total_payload += size;

            // Seek Distance (Movement to the start)
            const seek_dist = if (addr > self.last_addr)
                addr - self.last_addr
                else
                    self.last_addr - addr;

                // Quantized Scan Cost
                // How many physical "atoms" (cache lines) does this read touch?
                const start_chunk = addr / config.granularity;
                const end_chunk = (addr + size - 1) / config.granularity;
                const chunks_touched = (end_chunk - start_chunk) + 1;

                const physical_scan_dist = chunks_touched * config.granularity;

                // Total Displacement = Seek + Physical Scan.
                self.total_displacement += seek_dist + physical_scan_dist;

                // The head ends up at the end of the logical read.
                self.last_addr = addr + size;
        }

        pub fn report(self: Self) Report {
            return .{
                .ops = self.total_ops,
                .payload_bytes = self.total_payload,
                .displacement_bytes = self.total_displacement,
            };
        }
    };
}
