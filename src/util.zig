//! Utilidades comunes. Toda la memoria sale de un arena global: el programa es
//! una herramienta de línea de comandos de vida corta, así que nada se libera.
const std = @import("std");

var arena_inst: std.heap.ArenaAllocator = undefined;
var arena_ready = false;

pub fn alloc() std.mem.Allocator {
    if (!arena_ready) {
        arena_inst = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        arena_ready = true;
    }
    return arena_inst.allocator();
}

pub fn reiniciarArena() void {
    if (arena_ready) _ = arena_inst.reset(.retain_capacity);
}

pub fn eq(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

pub fn dup(s: []const u8) []const u8 {
    return alloc().dupe(u8, s) catch @panic("sin memoria");
}

pub fn fmt(comptime f: []const u8, args: anytype) []const u8 {
    return std.fmt.allocPrint(alloc(), f, args) catch @panic("sin memoria");
}

/// Única función que toca la salida estándar (si cambia la versión de Zig, se ajusta aquí).
pub fn print(comptime f: []const u8, args: anytype) void {
    std.io.getStdOut().writeAll(fmt(f, args)) catch {};
}

pub fn trim(s: []const u8) []const u8 {
    return std.mem.trim(u8, s, " \t\r\n");
}

/// Lista dinámica mínima sobre el arena.
pub fn List(comptime T: type) type {
    return struct {
        const Self = @This();
        items: std.ArrayListUnmanaged(T) = .{},

        pub fn add(self: *Self, v: T) void {
            self.items.append(alloc(), v) catch @panic("sin memoria");
        }
        pub fn slice(self: *const Self) []T {
            return self.items.items;
        }
    };
}

/// Une palabras con espacios, ignorando las vacías.
pub fn unir(palabras: []const []const u8) []const u8 {
    var l: List(u8) = .{};
    for (palabras) |p| {
        if (p.len == 0) continue;
        if (l.items.items.len > 0) l.add(' ');
        for (p) |ch| l.add(ch);
    }
    return l.slice();
}

pub fn lee(path: []const u8) ![]const u8 {
    return std.fs.cwd().readFileAlloc(alloc(), path, 16 * 1024 * 1024);
}

pub fn contiene(lista: []const []const u8, x: []const u8) bool {
    for (lista) |y| if (eq(x, y)) return true;
    return false;
}
