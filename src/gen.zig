//! Fase 7 — Generadores de Kethari y de Ozh. Aplican las reglas del manual que están en la BD:
//! las plantillas de orden (orden.afirmativa / orden.pregunta), los afijos y las partículas.
//! Ninguna palabra sale si no está en el léxico (condición 3: no se inventa nada).
const std = @import("std");
const u = @import("util.zig");
const Ctx = @import("ctx.zig").Ctx;
const Lex = @import("ctx.zig").Lex;
const ir = @import("ir.zig");
const numeros = @import("numeros.zig");

pub const Gen = struct { ok: bool, texto: []const u8, motivo: []const u8 };

fn falla(motivo: []const u8) Gen {
    return .{ .ok = false, .texto = "", .motivo = motivo };
}

fn pal(e: Lex, lengua: []const u8) []const u8 {
    return if (u.eq(lengua, "kethari")) e.keth else e.ozh;
}

const Ctxg = struct {
    cx: *Ctx,
    lengua: []const u8,
    motivo: []const u8 = "",

    fn buscar(self: *Ctxg, es: []const u8, sentido: ?[]const u8) ?Lex {
        const e = self.cx.elegir(es, sentido);
        if (e == null and self.motivo.len == 0) self.motivo = u.fmt("'{s}' no está en el léxico: no se inventa", .{es});
        if (e) |x| if (pal(x, self.lengua).len == 0) {
            if (self.motivo.len == 0) self.motivo = u.fmt("el manual no tiene palabra en {s} para '{s}': no se inventa", .{ self.lengua, es });
            return null;
        };
        return e;
    }

    fn regla(self: *Ctxg, clave: []const u8) ?[]const u8 {
        const r = self.cx.regla(self.lengua, clave);
        if (r == null and self.motivo.len == 0) self.motivo = u.fmt("falta la regla {s}.{s} en la base de datos", .{ self.lengua, clave });
        return r;
    }

    fn numero(self: *Ctxg, v: u32) ?[]const u8 {
        const r = numeros.aLengua(self.cx, self.lengua, v);
        if (r == null and self.motivo.len == 0) self.motivo = u.fmt("{s} no puede escribir la cantidad {d} (faltan dígitos en su sistema numérico)", .{ self.lengua, v });
        return r;
    }

    /// Sintagma nominal. `sin_cantidad`: en Ozh "cuántos" no se escribe dentro del sintagma.
    fn np(self: *Ctxg, n: ir.NP, cuantos_en_np: bool) ?[]const u8 {
        const kethari = u.eq(self.lengua, "kethari");
        if (n.pron) |p| {
            const e = self.buscar(p, n.hint) orelse return null;
            return pal(e, self.lengua);
        }
        const nom = self.buscar(n.nombre.?, n.hint) orelse return null;
        var cant: []const u8 = "";
        if (n.num) |v| cant = self.numero(v) orelse return null;
        if (n.cuantos and cuantos_en_np) {
            const q = self.buscar("cuantos", null) orelse return null;
            cant = pal(q, self.lengua);
        }
        var sust = pal(nom, self.lengua);
        if (kethari and (n.plural or n.cuantos)) {
            const suf = self.regla("sufijo.plural") orelse return null;
            sust = u.fmt("{s}{s}", .{ sust, suf });
        }
        const numero_antes = self.cx.posicion(
            self.lengua,
            "numero.posicion",
        ) orelse {
            self.motivo = u.fmt(
                "regla ausente o inválida: {s}.numero.posicion",
                .{self.lengua},
            );
            return null;
        };

        const core = if (numero_antes)
            u.unir(&.{ cant, sust })
        else
            u.unir(&.{ sust, cant });
        if (n.poseedor) |ps| {
            const pe = self.buscar(
                ps,
                self.cx.regla("es", u.fmt("sentido.{s}", .{ps})),
            ) orelse return null;

            const pw = pal(pe, self.lengua);

            const posesion_antes = self.cx.posicion(
                self.lengua,
                "posesion",
            ) orelse {
                self.motivo = u.fmt(
                    "regla ausente o inválida: {s}.posesion",
                    .{self.lengua},
                );
                return null;
            };

            return if (posesion_antes)
                u.unir(&.{ pw, core })
            else
                u.unir(&.{ core, pw });
        }

        return core;
    }
};

pub fn generar(cx: *Ctx, lengua: []const u8, r: ir.IR) Gen {
    var g = Ctxg{ .cx = cx, .lengua = lengua };
    const kethari = u.eq(lengua, "kethari");
    const plantilla = cx.plantillaOrden(
        lengua,
        r.pregunta,
    ) orelse return falla(u.fmt(
        "plantilla gramatical ausente o inválida en {s}: {s}",
        .{
            lengua,
            if (r.pregunta)
                "orden.pregunta"
            else
                "orden.afirmativa",
        },
    ));
    const verbo = g.buscar(r.verbo, null) orelse return falla(g.motivo);
    var vw: []const u8 = pal(verbo, lengua);
    var tiempo_marca: []const u8 = ""; // Ozh: palabra al principio
    var particula: []const u8 = "";
    var neg_palabra: []const u8 = "";

    if (kethari) {
        if (r.neg) vw = u.fmt("{s}{s}", .{ g.regla("prefijo.negacion") orelse return falla(g.motivo), vw });
        switch (r.tiempo) {
            .pasado => vw = u.fmt("{s}{s}", .{ vw, g.regla("sufijo.pasado") orelse return falla(g.motivo) }),
            .futuro => vw = u.fmt("{s}{s}", .{ vw, g.regla("sufijo.futuro") orelse return falla(g.motivo) }),
            .presente => {},
        }
        if (r.pregunta) particula = g.regla("particula.pregunta") orelse return falla(g.motivo);
    } else {
        if (r.neg) neg_palabra = g.regla("palabra.negacion") orelse return falla(g.motivo);
        if (r.pregunta) vw = u.fmt("{s}{s}", .{ g.regla("prefijo.pregunta") orelse return falla(g.motivo), vw });
        switch (r.tiempo) {
            .pasado => tiempo_marca = g.regla("marca.pasado") orelse return falla(g.motivo),
            .futuro => tiempo_marca = g.regla("marca.futuro") orelse return falla(g.motivo),
            .presente => {},
        }
        particula = g.regla(u.fmt("particula.{s}", .{@tagName(r.tiempo)})) orelse return falla(g.motivo);
    }

    // casillas S, O, I
    var s_txt: []const u8 = "";
    var o_txt: []const u8 = "";
    var i_txt: []const u8 = "";
    if (r.sujeto) |n| {
        if (!(kethari and n.cuantos)) s_txt = g.np(n, false) orelse return falla(g.motivo);
    }
    if (r.objeto) |n| {
        if (!(kethari and n.cuantos)) o_txt = g.np(n, false) orelse return falla(g.motivo);
    }
    if (r.interr) |it| {
        const e = g.buscar(it.palabra, null) orelse return falla(g.motivo);
        i_txt = pal(e, lengua);
        if (kethari and it.rol != .adv) {
            const n = if (it.rol == .sujeto) r.sujeto else r.objeto;
            if (n) |nn| {
                if (nn.cuantos) i_txt = g.np(nn, true) orelse return falla(g.motivo);
            }
        }
    }

    var out: u.List([]const u8) = .{};
    var it = std.mem.tokenizeScalar(u8, plantilla, ' ');
    while (it.next()) |c| {
        if (u.eq(c, "S")) out.add(s_txt) else if (u.eq(c, "O")) out.add(o_txt) else if (u.eq(c, "V")) out.add(vw) else if (u.eq(c, "I")) out.add(i_txt) else if (u.eq(c, "P")) out.add(particula) else if (u.eq(c, "T")) out.add(tiempo_marca) else if (u.eq(c, "N")) out.add(neg_palabra) else return falla(u.fmt("casilla desconocida '{s}' en la plantilla de orden de {s}", .{ c, lengua }));
    }
    return .{ .ok = true, .texto = u.unir(out.slice()), .motivo = "" };
}
