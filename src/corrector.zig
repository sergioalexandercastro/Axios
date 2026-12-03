//! Fase 3 — Corrector: distancia de Levenshtein (propia) contra el vocabulario español del sistema.
//! Nunca toca una palabra que ya es válida. Si hay empate entre candidatos, no adivina.
const std = @import("std");
const u = @import("util.zig");
const Ctx = @import("ctx.zig").Ctx;
const Norm = @import("norm.zig").Norm;
const Token = @import("lexer.zig").Token;
const morfo = @import("morfo.zig");

pub const Vocab = std.StringHashMap(void);

pub fn construirVocabulario(cx: *const Ctx) Vocab {
    var v = Vocab.init(u.alloc());
    for (cx.lex) |e| {
        v.put(e.es, {}) catch {};
        var it = std.mem.tokenizeScalar(u8, e.es, ' ');
        while (it.next()) |p| v.put(p, {}) catch {};
        if (u.eq(e.clase, "noun")) {
            // plurales: inverso de la tabla plural_es (plural -> singular)
            for (cx.plural) |p| {
                if (!std.mem.endsWith(u8, e.es, p.anade)) continue;
                v.put(u.fmt("{s}{s}", .{ e.es[0 .. e.es.len - p.anade.len], p.fin }), {}) catch {};
            }
        }
    }
    for (morfo.formas(cx)) |f| v.put(f, {}) catch {};
    for (cx.fun) |f| v.put(f.palabra, {}) catch {};
    for (cx.nums) |n| if (u.eq(n.lengua, "es")) v.put(n.palabra, {}) catch {};
    return v;
}

pub fn levenshtein(a: []const u8, b: []const u8) u32 {
    const al = u.alloc();
    var prev = al.alloc(u32, b.len + 1) catch @panic("sin memoria");
    var cur = al.alloc(u32, b.len + 1) catch @panic("sin memoria");
    for (prev, 0..) |_, j| prev[j] = @intCast(j);
    for (a, 0..) |ca, i| {
        cur[0] = @intCast(i + 1);
        for (b, 0..) |cb, j| {
            const sust: u32 = if (ca == cb) 0 else 1;
            cur[j + 1] = @min(@min(prev[j + 1] + 1, cur[j] + 1), prev[j] + sust);
        }
        const t = prev;
        prev = cur;
        cur = t;
    }
    return prev[b.len];
}

pub const Cambio = struct {
    original: []const u8,
    corregida: []const u8,
    dist: u32,
};

pub const Configuracion = struct {
    largo_corto: u32,
    dist_corta: u32,
    dist_larga: u32,
};

pub const Resultado = struct {
    texto: []const u8,
    normalizado: Norm,
    cambios: []Cambio,
    dudosas: []const []const u8,
    configuracion_valida: bool,
    motivo_configuracion: []const u8 = "",
};

pub fn obtenerConfiguracion(
    cx: *const Ctx,
) ?Configuracion {
    const largo_corto = cx.reglaIntEstricta(
        "es",
        "corrector.largo_corto",
    ) orelse return null;

    const dist_corta = cx.reglaIntEstricta(
        "es",
        "corrector.dist_corta",
    ) orelse return null;

    const dist_larga = cx.reglaIntEstricta(
        "es",
        "corrector.dist_larga",
    ) orelse return null;

    if (largo_corto == 0) return null;

    return .{
        .largo_corto = largo_corto,
        .dist_corta = dist_corta,
        .dist_larga = dist_larga,
    };
}

const Acumulador = struct {
    texto: u.List(u8) = .{},
    orig: u.List(usize) = .{},
    mayus: u.List(bool) = .{},
    acento: u.List(bool) = .{},

    fn agregar(
        self: *Acumulador,
        ch: u8,
        posicion: usize,
        mayuscula: bool,
        tilde: bool,
    ) void {
        self.texto.add(ch);
        self.orig.add(posicion);
        self.mayus.add(mayuscula);
        self.acento.add(tilde);
    }

    fn copiar(
        self: *Acumulador,
        n: Norm,
        inicio: usize,
        fin: usize,
    ) void {
        for (inicio..fin) |i| {
            self.agregar(
                n.texto[i],
                n.orig[i],
                n.mayus[i],
                n.acento[i],
            );
        }
    }

    fn sustituir(
        self: *Acumulador,
        t: Token,
        palabra: []const u8,
    ) void {
        for (palabra, 0..) |ch, i| {
            self.agregar(
                ch,
                t.orig,
                i == 0 and t.mayus,
                i == 0 and t.acento,
            );
        }
    }

    fn finalizar(
        self: *Acumulador,
        pregunta: bool,
    ) Norm {
        return .{
            .texto = self.texto.slice(),
            .orig = self.orig.slice(),
            .mayus = self.mayus.slice(),
            .acento = self.acento.slice(),
            .pregunta = pregunta,
        };
    }
};

fn candidatoIndividual(
    palabra: []const u8,
) bool {
    if (palabra.len == 0) return false;

    for (palabra) |ch| {
        if (!std.ascii.isAlphabetic(ch)) {
            return false;
        }
    }

    return true;
}

pub fn corregir(
    cx: *const Ctx,
    vocab: *const Vocab,
    n: Norm,
    toks: []const Token,
) Resultado {
    const config = obtenerConfiguracion(cx);

    var out: Acumulador = .{};
    var cambios: u.List(Cambio) = .{};
    var dudosas: u.List([]const u8) = .{};

    var pos: usize = 0;
    var fin_compuesto: usize = 0;

    for (toks, 0..) |t, i| {
        if (t.clase != .palabra) continue;

        var palabra: []const u8 = t.lexema;

        // Proteger expresiones compuestas reconocidas.
        if (i >= fin_compuesto and
            i + 1 < toks.len and
            toks[i + 1].clase == .palabra and
            cx.compuesto(
                t.lexema,
                toks[i + 1].lexema,
            ) != null)
        {
            fin_compuesto = i + 2;
        }

        const desconocida =
            i >= fin_compuesto and
            !vocab.contains(t.lexema);

        if (desconocida) {
            if (config) |cfg| {
                if (t.lexema.len <= 2) {
                    dudosas.add(
                        u.fmt(
                            "{s} (palabra desconocida demasiado corta)",
                            .{t.lexema},
                        ),
                    );
                } else {
                    const max: u32 =
                        if (t.lexema.len <= cfg.largo_corto)
                            cfg.dist_corta
                        else
                            cfg.dist_larga;

                    var mejor: u32 =
                        std.math.maxInt(u32);

                    var cand: []const u8 = "";
                    var cuantos: usize = 0;

                    var it = vocab.keyIterator();

                    while (it.next()) |k| {
                        const w = k.*;

                        // Una palabra no se sustituye
                        // por una expresion compuesta.
                        if (!candidatoIndividual(w)) {
                            continue;
                        }

                        const dl =
                            if (w.len > t.lexema.len)
                                w.len - t.lexema.len
                            else
                                t.lexema.len - w.len;

                        if (dl > max) continue;

                        const d = levenshtein(
                            t.lexema,
                            w,
                        );

                        if (d > max) continue;

                        if (d < mejor) {
                            mejor = d;
                            cand = w;
                            cuantos = 1;
                        } else if (d == mejor) {
                            cuantos += 1;
                        }
                    }

                    if (cuantos == 1) {
                        palabra = cand;

                        cambios.add(.{
                            .original = t.lexema,
                            .corregida = cand,
                            .dist = mejor,
                        });
                    } else if (cuantos > 1) {
                        dudosas.add(
                            u.fmt(
                                "{s} (empate entre {d} candidatos a distancia {d})",
                                .{
                                    t.lexema,
                                    cuantos,
                                    mejor,
                                },
                            ),
                        );
                    } else {
                        dudosas.add(
                            u.fmt(
                                "{s} (sin candidato dentro del umbral)",
                                .{t.lexema},
                            ),
                        );
                    }
                }
            } else {
                dudosas.add(
                    u.fmt(
                        "{s} (correccion automatica desactivada)",
                        .{t.lexema},
                    ),
                );
            }
        }

        // Conservar espacios, numeros, signos y
        // cualquier contenido anterior al token.
        out.copiar(n, pos, t.ini);

        if (u.eq(palabra, t.lexema)) {
            // Palabra sin cambios: metadatos exactos.
            out.copiar(n, t.ini, t.fin);
        } else {
            // Palabra corregida: conservar procedencia
            // y atributos del token original.
            out.sustituir(t, palabra);
        }

        pos = t.fin;
    }

    // Conservar todo el contenido restante.
    out.copiar(n, pos, n.texto.len);

    const normalizado = out.finalizar(n.pregunta);

    return .{
        .texto = normalizado.texto,
        .normalizado = normalizado,
        .cambios = cambios.slice(),
        .dudosas = dudosas.slice(),
        .configuracion_valida = config != null,
        .motivo_configuracion = if (config == null)
            "reglas externas del corrector ausentes o invalidas"
        else
            "",
    };
}
