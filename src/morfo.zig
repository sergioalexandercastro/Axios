//! Fase 4 — Morfología verbal del español: raíz, persona, número y tiempo.
//! Las terminaciones y las formas irregulares vienen de la tabla `morfologia` (BD).
const std = @import("std");
const u = @import("util.zig");
const Ctx = @import("ctx.zig").Ctx;
const Tiempo = @import("ir.zig").Tiempo;

pub const Analisis = struct {
    lema: []const u8,
    raiz: []const u8,
    tiempo: Tiempo,
    persona: u8,
    plural: bool,
    acento: bool,
};

/// Obtiene la raiz lexica a partir del infinitivo.
/// No representa necesariamente la variante irregular
/// utilizada en una conjugacion concreta.
pub fn raizInfinitivo(lema: []const u8) []const u8 {
    if (lema.len < 2) return lema;

    const terminacion = lema[lema.len - 2 ..];

    if (u.eq(terminacion, "ar") or
        u.eq(terminacion, "er") or
        u.eq(terminacion, "ir"))
    {
        return lema[0 .. lema.len - 2];
    }

    return lema;
}

fn tiempoDe(s: []const u8) ?Tiempo {
    if (u.eq(s, "pres")) return .presente;
    if (u.eq(s, "pret")) return .pasado;
    if (u.eq(s, "fut")) return .futuro;

    return null;
}

fn existe(l: []const Analisis, a: Analisis) bool {
    for (l) |x| {
        if (u.eq(x.lema, a.lema) and x.tiempo == a.tiempo and x.persona == a.persona and x.plural == a.plural) return true;
    }
    return false;
}

/// Todas las lecturas posibles de la forma `w` (ya normalizada). `con_tilde`: el original traía tilde.
/// Las lecturas se ordenan para que la más coherente con la ortografía vaya primero.
pub fn analizar(
    cx: *const Ctx,
    w: []const u8,
    con_tilde: bool,
) []Analisis {
    var res: u.List(Analisis) = .{};

    for (cx.morfo) |m| {
        // No interpretar reglas temporales desconocidas.
        const tiempo = tiempoDe(m.tiempo) orelse continue;

        if (m.persona < 1 or m.persona > 3) {
            continue;
        }

        if (m.irregular) {
            if (!u.eq(m.forma, w)) continue;

            const a = Analisis{
                .lema = m.lema,
                .raiz = raizInfinitivo(m.lema),
                .tiempo = tiempo,
                .persona = m.persona,
                .plural = m.plural,
                .acento = m.acento,
            };

            if (!existe(res.slice(), a)) {
                res.add(a);
            }
        } else {
            if (w.len <= m.forma.len) continue;

            if (!std.mem.endsWith(
                u8,
                w,
                m.forma,
            )) continue;

            const stem = w[0 .. w.len - m.forma.len];

            const inf = u.fmt(
                "{s}{s}",
                .{ stem, m.lema },
            );

            if (!cx.esClase(inf, "verb")) continue;

            // La forma irregular sustituye la regular.
            if (tieneIrregular(cx, inf, m)) continue;

            const a = Analisis{
                .lema = inf,
                .raiz = raizInfinitivo(inf),
                .tiempo = tiempo,
                .persona = m.persona,
                .plural = m.plural,
                .acento = m.acento,
            };

            if (!existe(res.slice(), a)) {
                res.add(a);
            }
        }
    }

    // Priorizar las interpretaciones compatibles
    // con la ortografia original.
    var ord: u.List(Analisis) = .{};

    for (res.slice()) |a| {
        if (a.acento == con_tilde) {
            ord.add(a);
        }
    }

    for (res.slice()) |a| {
        if (a.acento != con_tilde) {
            ord.add(a);
        }
    }

    return ord.slice();
}

pub fn esInfinitivo(cx: *const Ctx, w: []const u8) bool {
    return cx.esClase(w, "verb");
}

fn tieneIrregular(cx: *const Ctx, lema: []const u8, reg: anytype) bool {
    for (cx.morfo) |x| {
        if (!x.irregular or !u.eq(x.lema, lema)) continue;
        if (u.eq(x.tiempo, reg.tiempo) and x.persona == reg.persona and x.plural == reg.plural) return true;
    }
    return false;
}

/// Todas las formas conjugadas conocidas de los verbos del léxico (para el vocabulario del corrector).
pub fn formas(cx: *const Ctx) []const []const u8 {
    var r: u.List([]const u8) = .{};
    for (cx.lex) |e| {
        if (!u.eq(e.clase, "verb")) continue;
        r.add(e.es);
        for (cx.morfo) |m| {
            if (m.irregular) continue;
            if (!std.mem.endsWith(u8, e.es, m.lema)) continue;
            // si el verbo tiene una forma irregular para esa misma casilla (tiempo/persona/número),
            // la forma regular ("queren") no existe: no se admite en el vocabulario del corrector
            if (tieneIrregular(cx, e.es, m)) continue;
            r.add(u.fmt("{s}{s}", .{ e.es[0 .. e.es.len - m.lema.len], m.forma }));
        }
    }
    for (cx.morfo) |m| if (m.irregular) r.add(m.forma);
    return r.slice();
}
