const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Expose the module by name.
    _ = b.addModule("friction", .{
        .root_source_file = b.path("src/root.zig"),
    });

    // Define the tests.
    // (We could point to a separate "specs runner" in future.)
    // (For now, just run the individual spec files.)

    // This creates an anonymous module for the "runner".
    // The module is captured so we can pass it to the test context.
    const friction_mod = b.addModule("friction", .{
        .root_source_file = b.path("src/root.zig"),
    });
    const lib_unit_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/specs/dynamic_spec.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    // This allows @import("friction") to work inside the spec file.
    lib_unit_tests.root_module.addImport("friction", friction_mod);

    // Declare the "test" step
    const run_lib_unit_tests = b.addRunArtifact(lib_unit_tests);
    const test_step = b.step("test", "Run library specs");
    test_step.dependOn(&run_lib_unit_tests.step);
}
