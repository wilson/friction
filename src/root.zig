//! friction: A library for measuring the geometric resistance of memory access.

const std = @import("std");
pub const dynamic = @import("dynamic.zig");

// Re-export core types for easy access
pub const Tracker = dynamic.Tracker;
pub const Config = dynamic.Config;
pub const Report = dynamic.Report;

test {
    // Ensure `zig build test` checks the library code itself, not just the specs.
    _ = dynamic;
    std.testing.refAllDecls(@This());
}
