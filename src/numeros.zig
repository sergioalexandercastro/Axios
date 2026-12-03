//! Números en las lenguas alienígenas: cifras encadenadas con guiones.
//! Las bases, los dígitos y el límite numérico proceden del conocimiento vigente.

const std = @import("std");
const u = @import("util.zig");
const Ctx = @import("ctx.zig").Ctx;

/// Convierte una cantidad decimal a la representación de una lengua.
pub fn aLengua(
    cx: *const Ctx,
    lengua: []const u8,
    valor: u32,
) ?[]const u8 {
    const base = cx.baseNumerica(lengua) orelse return null;
    const maximo = cx.numeroMaximo() orelse return null;

    if (valor > maximo) return null;

    var ds: u.List(u32) = .{};
    var v = valor;

    if (v == 0) ds.add(0);

    while (v > 0) {
        ds.add(v % base);
        v /= base;
    }

    var pal: u.List([]const u8) = .{};
    var i = ds.slice().len;

    while (i > 0) {
        i -= 1;

        const d = ds.slice()[i];
        const w = cx.digito(lengua, d) orelse return null;

        if (w.len == 0) return null;

        if (std.mem.indexOfScalar(u8, w, '-') != null)
            return null;

        for (w) |c| {
            if (std.ascii.isWhitespace(c)) return null;
        }

        // El dígito debe poder interpretarse sin cambiar su valor.
        const recuperado = cx.valorDigito(lengua, w) orelse
            return null;

        if (recuperado != d) return null;

        pal.add(w);
    }

    return std.mem.join(
        u.alloc(),
        "-",
        pal.slice(),
    ) catch null;
}

/// Interpreta una cantidad alienígena sin desbordamientos.
pub fn deLengua(
    cx: *const Ctx,
    lengua: []const u8,
    texto: []const u8,
) ?u32 {
    const base = cx.baseNumerica(lengua) orelse return null;
    const maximo = cx.numeroMaximo() orelse return null;

    if (texto.len == 0) return null;

    var v: u32 = 0;
    var n: usize = 0;

    var it = std.mem.splitScalar(u8, texto, '-');

    while (it.next()) |p| {
        if (p.len == 0) return null;

        for (p) |c| {
            if (std.ascii.isWhitespace(c)) return null;
        }

        const d = cx.valorDigito(lengua, p) orelse return null;

        if (d >= base) return null;

        // No se permiten ceros a la izquierda.
        if (n == 0 and d == 0 and
            std.mem.indexOfScalar(u8, texto, '-') != null)
        {
            return null;
        }

        // Operaciones comprobadas para evitar desbordamientos.
        const producto = std.math.mul(u32, v, base) catch
            return null;

        v = std.math.add(u32, producto, d) catch
            return null;

        // Una cantidad superior al máximo no es traducible.
        if (v > maximo) return null;

        n += 1;
    }

    return if (n == 0) null else v;
}
