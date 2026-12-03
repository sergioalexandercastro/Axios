// Zig 0.14.x. Requiere SQLite: libsqlite3-dev (Linux), brew install sqlite (macOS),
// o colocar el amalgamation en vendor/sqlite3.c y vendor/sqlite3.h (cualquier SO, sin instalar nada).
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    enlazarSqlite(b, mod);

    const exe = b.addExecutable(.{ .name = "axios", .root_module = mod });
    b.installArtifact(exe);

    const run = b.addRunArtifact(exe);
    if (b.args) |args| run.addArgs(args);
    b.step("run", "Ejecuta el traductor").dependOn(&run.step);

    const tmod = b.createModule(.{
        .root_source_file = b.path("src/pruebas.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    enlazarSqlite(b, tmod);
    const t = b.addTest(.{ .root_module = tmod });
    b.step("test", "Ejecuta las pruebas").dependOn(&b.addRunArtifact(t).step);
}

fn enlazarSqlite(b: *std.Build, mod: *std.Build.Module) void {
    const vendored = if (std.fs.cwd().access("vendor/sqlite3.c", .{})) |_| true else |_| false;
    if (vendored) {
        mod.addIncludePath(b.path("vendor"));
        mod.addCSourceFile(.{ .file = b.path("vendor/sqlite3.c"), .flags = &.{"-DSQLITE_OMIT_LOAD_EXTENSION"} });
    } else {
        mod.linkSystemLibrary("sqlite3", .{});
    }
}
