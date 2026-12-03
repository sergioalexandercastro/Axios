//! Fase 1 — Normalizador: minúsculas, tildes, ñ, signos y números escritos en letras.
//! Conserva, por cada byte de salida, su posición original, si era mayúscula y si traía tilde,
//! para que las fases siguientes puedan señalar posiciones y desambiguar (tú/tu, él/el).
const std = @import("std");
const u = @import("util.zig");
const Ctx = @import("ctx.zig").Ctx;

pub const Norm = struct {
    texto: []const u8,
    orig: []const usize,
    mayus: []const bool,
    acento: []const bool,
    pregunta: bool, // el original traía ¿ o ?
};

const Acc = struct {
    t: u.List(u8) = .{},
    o: u.List(usize) = .{},
    m: u.List(bool) = .{},
    a: u.List(bool) = .{},
    fn push(s: *Acc, ch: u8, orig: usize, may: bool, acc: bool) void {
        s.t.add(ch);
        s.o.add(orig);
        s.m.add(may);
        s.a.add(acc);
    }
    fn fin(s: *Acc, preg: bool) Norm {
        return .{ .texto = s.t.slice(), .orig = s.o.slice(), .mayus = s.m.slice(), .acento = s.a.slice(), .pregunta = preg };
    }
};

pub fn normalizar(cx: *const Ctx, original: []const u8) Norm {
    return numerosEnLetras(cx, base(original));
}

/// Texto plano normalizado (minúsculas, sin tildes, espacios simples). Se usa al cargar el léxico.
pub fn plano(texto: []const u8) []const u8 {
    var it = std.mem.tokenizeScalar(u8, base(texto).texto, ' ');
    var l: u.List([]const u8) = .{};
    while (it.next()) |w| l.add(w);
    return u.unir(l.slice());
}

/// Primera etapa: solo caracteres (sin números en letras).
pub fn base(original: []const u8) Norm {
    var s: Acc = .{};
    var preg = false;
    var i: usize = 0;
    while (i < original.len) {
        const ch = original[i];
        if (ch == 0xC3 and
            i + 1 < original.len and
            (original[i + 1] & 0xC0) == 0x80)
        {
            const b = original[i + 1];
            const m: ?struct { c: u8, may: bool, acc: bool } = switch (b) {
                0xA1 => .{ .c = 'a', .may = false, .acc = true },
                0xA9 => .{ .c = 'e', .may = false, .acc = true },
                0xAD => .{ .c = 'i', .may = false, .acc = true },
                0xB3 => .{ .c = 'o', .may = false, .acc = true },
                0xBA => .{ .c = 'u', .may = false, .acc = true },
                0xBC => .{ .c = 'u', .may = false, .acc = false },
                0xB1 => .{ .c = 'n', .may = false, .acc = false },
                0x81 => .{ .c = 'a', .may = true, .acc = true },
                0x89 => .{ .c = 'e', .may = true, .acc = true },
                0x8D => .{ .c = 'i', .may = true, .acc = true },
                0x93 => .{ .c = 'o', .may = true, .acc = true },
                0x9A => .{ .c = 'u', .may = true, .acc = true },
                0x9C => .{ .c = 'u', .may = true, .acc = false },
                0x91 => .{ .c = 'n', .may = true, .acc = false },
                else => null,
            };
            if (m) |x| s.push(x.c, i, x.may, x.acc) else s.push(' ', i, false, false);
            i += 2;
            continue;
        }
        if (ch == 0xC2 and i + 1 < original.len and (original[i + 1] == 0xBF or original[i + 1] == 0xA1)) {
            if (original[i + 1] == 0xBF) preg = true;
            s.push(' ', i, false, false);
            i += 2;
            continue;
        }
        if (ch >= 0x80) { // cualquier otro símbolo no español: separador
            s.push(' ', i, false, false);
            i += 1;
            continue;
        }
        if (std.ascii.isAlphabetic(ch)) {
            s.push(std.ascii.toLower(ch), i, std.ascii.isUpper(ch), false);
        } else if (std.ascii.isDigit(ch)) {
            s.push(ch, i, false, false);
        } else if (ch == '?') {
            preg = true;
            s.push('?', i, false, false);
        } else if (ch == '.' and i > 0 and i + 3 < original.len and std.ascii.isDigit(original[i - 1]) and
            std.ascii.isDigit(original[i + 1]) and std.ascii.isDigit(original[i + 2]) and
            std.ascii.isDigit(original[i + 3]) and (i + 4 >= original.len or !std.ascii.isDigit(original[i + 4])))
        {
            // separador de miles: 1.500 -> 1500
        } else {
            s.push(' ', i, false, false);
        }
        i += 1;
    }
    return s.fin(preg);
}

const Pal = struct { ini: usize, fin: usize };

fn palabras(texto: []const u8) []Pal {
    var l: u.List(Pal) = .{};
    var i: usize = 0;

    while (i < texto.len) {
        // Los espacios separan las palabras.
        while (i < texto.len and texto[i] == ' ') {
            i += 1;
        }

        if (i >= texto.len) break;

        const ini = i;

        // El signo de interrogacion constituye
        // un elemento independiente.
        if (texto[i] == '?') {
            i += 1;

            l.add(.{
                .ini = ini,
                .fin = i,
            });

            continue;
        }

        // Una palabra termina al encontrar
        // un espacio o un signo de interrogacion.
        while (i < texto.len and
            texto[i] != ' ' and
            texto[i] != '?')
        {
            i += 1;
        }

        l.add(.{
            .ini = ini,
            .fin = i,
        });
    }

    return l.slice();
}

fn esNum(cx: *const Ctx, w: []const u8) bool {
    return cx.numEs(w) != null;
}

/// Valor de una secuencia de palabras numéricas ("dos mil quince" -> 2015). null si no es válida.
/// Convierte palabras numéricas mediante aritmética comprobada.
pub fn valorLetras(
    cx: *const Ctx,
    ws: []const []const u8,
) ?u32 {
    var total: u32 = 0;
    var cur: u32 = 0;
    var hay_numero = false;

    for (ws) |w| {
        if (u.eq(w, "y")) continue;

        const v = cx.numEs(w) orelse return null;
        hay_numero = true;

        if (v == 1000) {
            const factor: u32 = if (cur == 0) 1 else cur;

            const producto = std.math.mul(
                u32,
                factor,
                1000,
            ) catch return null;

            total = std.math.add(
                u32,
                total,
                producto,
            ) catch return null;

            cur = 0;
        } else {
            cur = std.math.add(
                u32,
                cur,
                v,
            ) catch return null;
        }
    }

    if (!hay_numero) return null;

    return std.math.add(
        u32,
        total,
        cur,
    ) catch null;
}

/// Convierte numeros escritos en letras sobre un texto
/// previamente normalizado, conservando su procedencia.
pub fn numerosEnLetras(cx: *const Ctx, n: Norm) Norm {
    const ps = palabras(n.texto);
    var s: Acc = .{};
    var pos: usize = 0; // byte actual de n.texto ya copiado
    var i: usize = 0;
    while (i < ps.len) {
        const w = n.texto[ps[i].ini..ps[i].fin];
        if (esNum(cx, w)) {
            // extiende la corrida: palabras numéricas y "y" entre decena y unidad
            var j = i + 1;
            while (j < ps.len) : (j += 1) {
                const wj = n.texto[ps[j].ini..ps[j].fin];
                if (esNum(cx, wj)) continue;
                if (u.eq(wj, "y") and j + 1 < ps.len) {
                    const prev = cx.numEs(n.texto[ps[j - 1].ini..ps[j - 1].fin]) orelse 0;
                    const next = cx.numEs(n.texto[ps[j + 1].ini..ps[j + 1].fin]) orelse 0;
                    if (prev >= 30 and prev < 100 and prev % 10 == 0 and next >= 1 and next <= 9) continue;
                }
                break;
            }
            var ws: u.List([]const u8) = .{};
            for (ps[i..j]) |p| ws.add(n.texto[p.ini..p.fin]);
            const solo_articulo = (j - i == 1) and (u.eq(w, "un") or u.eq(w, "una"));
            if (!solo_articulo) {
                while (pos < ps[i].ini) : (pos += 1) {
                    s.push(
                        n.texto[pos],
                        n.orig[pos],
                        n.mayus[pos],
                        n.acento[pos],
                    );
                }

                if (valorLetras(cx, ws.slice())) |v| {
                    for (u.fmt("{d}", .{v})) |d| {
                        s.push(
                            d,
                            n.orig[ps[i].ini],
                            false,
                            false,
                        );
                    }
                } else {
                    // Representación decimal fuera de la capacidad de u32.
                    // Permite que el parser rechace la cantidad completa.
                    for ("4294967296") |d| {
                        s.push(
                            d,
                            n.orig[ps[i].ini],
                            false,
                            false,
                        );
                    }
                }

                pos = ps[j - 1].fin;
                i = j;
                continue;
            }
        }
        i += 1;
    }
    while (pos < n.texto.len) : (pos += 1) s.push(n.texto[pos], n.orig[pos], n.mayus[pos], n.acento[pos]);
    return s.fin(n.pregunta);
}
