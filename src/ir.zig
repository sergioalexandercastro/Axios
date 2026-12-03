//! Fase 6 — Representación intermedia: describe la pregunta sin depender de ninguna lengua.
//! Solo contiene claves del español (lemas, pronombres); las lenguas alienígenas las buscan en la BD.
const std = @import("std");
const u = @import("util.zig");

pub const Tiempo = enum { presente, pasado, futuro };
pub const Rol = enum { adv, sujeto, objeto };

pub const Interr = struct {
    palabra: []const u8, // cuando | donde | que | quien | cuantos
    rol: Rol,
};

pub const NP = struct {
    pron: ?[]const u8 = null, // clave del pronombre (yo, tu, usted, nosotros...)
    nombre: ?[]const u8 = null, // lema del sustantivo
    hint: ?[]const u8 = null, // sentido pedido (suelo / planeta / excl / incl)
    plural: bool = false,
    num: ?u32 = null,
    poseedor: ?[]const u8 = null, // clave de pronombre
    determinante_negativo: bool = false,
    cuantos: bool = false, // el sintagma es "¿cuántos <nombre>?"
};

pub const IR = struct {
    pregunta: bool,
    interr: ?Interr = null,
    neg: bool = false,

    tiempo: Tiempo,

    // Informacion morfologica del verbo principal.
    verbo: []const u8,
    raiz: []const u8 = "",
    persona: ?u8 = null,
    plural_verbal: ?bool = null,

    // Indica si se reconocio una construccion
    // de futuro perifrastico.
    futuro_perifrastico: bool = false,

    sujeto: ?NP = null,
    objeto: ?NP = null,
    avisos: []const []const u8 = &.{},
};

pub fn npTexto(n: ?NP) []const u8 {
    const x = n orelse return "-";

    var p: u.List([]const u8) = .{};

    if (x.pron) |s| {
        p.add(u.fmt("pron={s}", .{s}));
    }

    if (x.nombre) |s| {
        p.add(u.fmt("nombre={s}", .{s}));
    }

    if (x.hint) |s| {
        p.add(u.fmt("sentido={s}", .{s}));
    }

    if (x.plural) {
        p.add("plural");
    }

    if (x.num) |v| {
        p.add(u.fmt("num={d}", .{v}));
    }

    if (x.cuantos) {
        p.add("cuantos");
    }

    if (x.poseedor) |s| {
        p.add(u.fmt("poseedor={s}", .{s}));
    }

    if (x.determinante_negativo) {
        p.add("determinante_negativo");
    }

    return u.fmt(
        "(np {s})",
        .{u.unir(p.slice())},
    );
}

pub fn arbol(ir: IR) []const u8 {
    const it = if (ir.interr) |i|
        u.fmt("{s}:{s}", .{
            i.palabra,
            @tagName(i.rol),
        })
    else
        "-";

    const persona = if (ir.persona) |p|
        u.fmt("{d}", .{p})
    else
        "-";

    const numero = if (ir.plural_verbal) |p|
        if (p) "plural" else "singular"
    else
        "-";

    return u.fmt(
        "(oracion tipo={s} interr={s} neg={s} " ++
            "tiempo={s} verbo={s} raiz={s} " ++
            "persona={s} numero={s} " ++
            "futuro_perifrastico={s} " ++
            "sujeto={s} objeto={s})",
        .{
            if (ir.pregunta) "pregunta" else "afirmacion",
            it,
            if (ir.neg) "si" else "no",
            @tagName(ir.tiempo),
            ir.verbo,
            if (ir.raiz.len > 0) ir.raiz else "-",
            persona,
            numero,
            if (ir.futuro_perifrastico) "si" else "no",
            npTexto(ir.sujeto),
            npTexto(ir.objeto),
        },
    );
}
