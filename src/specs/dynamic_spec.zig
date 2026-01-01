const std = @import("std");
const builtin = @import("builtin");
const friction = @import("friction");
const spec = @import("spec_helpers.zig");

// Platform detection
test "Varpi: Platform-Specific Defaults" {
    const detected = friction.Config.default_granularity;

    // We expect 128 if it's Apple Silicon (Mac OR Linux), otherwise 64.
    var expected: usize = 64;

    if (builtin.cpu.arch == .aarch64) {
        // All relevant CPUs currently have an "apple" prefix.
        const cpu_name = builtin.cpu.model.name;
        if (std.mem.startsWith(u8, cpu_name, "apple")) {
            expected = 128;
        }
    }

    try spec.expect(expected, detected);
}

// Idealized scenario, not a real computer.
// Verifies the math works without quantization (Granularity = 1)
test "Varpi: Continuous Tape Model (Linear Scan)" {
    var tracker = friction.Tracker(.{ .granularity = 1 }).init();
    tracker.last_addr = 100;

    // Read 100..110
    // Seek: 0. Scan: 10. Disp: 10.
    tracker.track(100, 10);

    const r = tracker.report();
    try spec.expect(@as(f64, 1.0), r.varpi());
}

test "Varpi: Granularity Mismatch (Over-fetching)" {
    // Config: The hardware fetches 20 bytes at a time.
    var tracker = friction.Tracker(.{ .granularity = 20 }).init();

    // Setup: Head is already aligned at 100.
    tracker.last_addr = 100;

    // Action: Read 10 bytes (Address 100..110).
    // This fits entirely inside Chunk 5 (Bytes 100-119).
    tracker.track(100, 10);

    const r = tracker.report();

    // Payload = 10.
    try spec.expect(@as(u64, 10), r.payload_bytes);

    // Displacement = 20.
    // We touched 1 chunk of size 20.
    // Disp: 0 (Seek) + 20 (Physical Scan) = 20.
    try spec.expect(@as(u64, 20), r.displacement_bytes);

    // Varpi = 20 / 10 = 2.0.
    // Twice the cost of the first test.
    try spec.expect(@as(f64, 2.0), r.varpi());
}

// Standard Model (Granularity = 64)
// This simulates a standard x86/Server ARM environment.
test "Varpi: Simple Wasteful Read (Standard Read Penalty)" {
    var tracker = friction.Tracker(.{ .granularity = 64 }).init();
    tracker.last_addr = 0;

    // Read 1 byte.
    // Logic: Touches 1 cache line (64 bytes).
    // Disp: 0 (Seek) + 64 (Scan) = 64.
    tracker.track(0, 1);

    const r = tracker.report();
    // Varpi = 64 / 1 = 64.0
    try spec.expect(@as(f64, 64.0), r.varpi());
}

test "Varpi: Misaligned Wasteful Read (Alignment Penalty)" {
    var tracker = friction.Tracker(.{ .granularity = 64 }).init();
    tracker.last_addr = 60;

    // Read 8 bytes at 60 (Range 60..68)
    // This crosses the 64-byte boundary.
    // Touches Chunk 0 and Chunk 1.
    // Scan Dist: 2 * 64 = 128.
    tracker.track(60, 8);

    const r = tracker.report();

    try spec.expect(@as(u64, 8), r.payload_bytes);
    try spec.expect(@as(u64, 128), r.displacement_bytes);
    // Varpi = (64 * 2) / 8 = 16.0
    try spec.expect(@as(f64, 16.0), r.varpi());
}

test "Varpi: Sequential Read" {
    var tracker = friction.Tracker(.{ .granularity = 64 }).init();
    tracker.last_addr = 0;

    // Read 128 bytes aligned (2 full lines).
    // Scan Dist: 2 * 64 = 128.
    tracker.track(0, 128);

    const r = tracker.report();
    // Varpi = 128 / 128 = 1.0
    try spec.expect(@as(f64, 1.0), r.varpi());
}

test "Varpi: Linked List Thrashing" {
    var tracker = friction.Tracker(.{ .granularity = 64 }).init();
    tracker.last_addr = 0;

    // Simulating pointer-chasing where nodes are 8 bytes, but scattered.
    // Node A at 0.
    // Seek: 0. Scan: 64 (touches 1 line). Disp: 64.
    // Head -> 8.
    tracker.track(0, 8);
    // Node B at 1000.
    // Seek: |1000 - 8| = 992.
    // Scan: 64 (touches 1 line).
    // Disp: 992 + 64 = 1056.
    // Head -> 1008.
    tracker.track(1000, 8);

    const r = tracker.report();
    const expected_displacement = 64 + 992 + 64; // 1120

    try spec.expect(@as(u64, 16), r.payload_bytes);
    try spec.expect(@as(u64, expected_displacement), r.displacement_bytes);

    // Varpi = expected_displacement / payload_bytes
    try spec.expect(@as(f64, 70.0), r.varpi());
}
