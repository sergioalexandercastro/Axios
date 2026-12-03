//! Fases 5 y 6 — Analizador sintáctico descendente recursivo del español
//! y construcción de la representación intermedia.
//!
//! Gramática BNF. Las restricciones semánticas, prioridades y terminales
//! se documentan en la sección 2 de docs/MEMORIA.md.
//!
//! <texto> ::= <oracion> <signos_pregunta> FIN
//! <signos_pregunta> ::= PREGUNTA <signos_pregunta> | ε
//! <oracion> ::= <tiempo_opcional> <interrogacion_opcional>
//!               <clausula> <tiempo_opcional>
//! <tiempo_opcional> ::= ADV_TIEMPO | ε
//! <interrogacion_opcional> ::= <interrogativo>
//!                            | PREP <interrogativo> | ε
//! <interrogativo> ::= <int_adv> | <int_nom> | <sn_interrogativo>
//! <int_adv> ::= CUANDO | DONDE
//! <int_nom> ::= QUE | QUIEN
//! <sn_interrogativo> ::= <sn_nominal>
//! <clausula> ::= <sn> <gv> <objeto_opcional> | <gv> <post>
//! <post> ::= <objeto> <objeto_opcional> | ε
//! <objeto_opcional> ::= <objeto> | ε
//! <objeto> ::= <prep_opcional> <sn>
//! <prep_opcional> ::= PREP | ε
//! <gv> ::= <negacion_opcional> <cliticos> VERBO
//!        | <negacion_opcional> <cliticos>
//!          AUX_PERIFRASIS PREP_PERIFRASIS INFINITIVO
//! <negacion_opcional> ::= NEG | ε
//! <cliticos> ::= CLITICO <cliticos> | ε
//! <sn> ::= PRONOMBRE | <sn_nominal>
//! <sn_nominal> ::= <determinante_opcional>
//!                  <modificadores> SUSTANTIVO
//! <determinante_opcional> ::= ART | DET_NEG | ε
//! <modificadores> ::= <modificador> <modificador_opcional> | ε
//! <modificador_opcional> ::= <modificador> | ε
//! <modificador> ::= NUMERO | POSESIVO | CUANTOS
//!
//! La gramática se complementa con restricciones de concordancia,
//! transitividad, cantidades, desambiguación y compatibilidad temporal.
//! La concordancia y los componentes del futuro perifrástico se
//! recuperan mediante las reglas externas de datos/reglas_es.txt.
//! El auxiliar, la preposición y el tiempo requerido del auxiliar
//! se comprueban mediante el conocimiento lingüístico vigente.
//! El sintagma interrogativo de cantidad comienza con CUANTOS.
//! Las alternativas descartadas restauran el estado correspondiente.
//! Las entradas no reconocidas se retienen con un diagnóstico.
const std = @import("std");
const u = @import("util.zig");
const Ctx = @import("ctx.zig").Ctx;
const lexer = @import("lexer.zig");
const morfo = @import("morfo.zig");
const ir = @import("ir.zig");

pub const Tk = struct {
    lexema: []const u8,
    ini: usize,
    orig: usize,
    mayus: bool,
    acento: bool,
    clase: lexer.Clase,
    num: ?u32 = null,
    pron: ?[]const u8 = null,
    nombre: ?[]const u8 = null,
    plural: bool = false,
    verbos: []morfo.Analisis = &.{},
    interr: ?[]const u8 = null,
    art: bool = false,
    prep: bool = false,
    neg: bool = false,
    adverbio: ?ir.Tiempo = null,
    determinante_negativo: bool = false,
    clit: ?[]const u8 = null,
    poss: ?[]const u8 = null,
    conoce: bool = false,
};

// ---------------------------------------------------------------- clasificación de palabras
pub fn clasificar(cx: *const Ctx, toks: []const lexer.Token) []Tk {
    var r: u.List(Tk) = .{};
    var i: usize = 0;
    while (i < toks.len) : (i += 1) {
        const t = toks[i];
        var tk = Tk{ .lexema = t.lexema, .ini = t.ini, .orig = t.orig, .mayus = t.mayus, .acento = t.acento, .clase = t.clase };
        if (t.clase == .numero) {
            tk.num = std.fmt.parseInt(
                u32,
                t.lexema,
                10,
            ) catch null;

            tk.conoce = true;
        } else if (t.clase == .palabra) {
            // expresiones de varias palabras del léxico ("ser vivo")
            if (i + 1 < toks.len and toks[i + 1].clase == .palabra) {
                if (cx.compuesto(t.lexema, toks[i + 1].lexema)) |compuesto| {
                    tk.lexema = compuesto.lema;
                    tk.nombre = compuesto.lema;
                    tk.plural = compuesto.plural;
                    tk.conoce = true;
                    r.add(tk);
                    i += 1;
                    continue;
                }
            }
            const w = t.lexema;

            if (cx.esClase(w, "pron")) tk.pron = w;
            if (cx.esClase(w, "interr")) tk.interr = w;
            if (cx.funcional(w, "art") != null) tk.art = true;

            // Una forma con tilde que admite la categoria
            // de pronombre no debe consumirse como articulo.
            if (t.acento and tk.pron != null and tk.art) {
                tk.art = false;
            }
            if (cx.funcional(w, "prep") != null) tk.prep = true;
            if (cx.funcional(w, "neg") != null) tk.neg = true;
            if (cx.funcional(w, "detneg") != null) tk.determinante_negativo = true;
            if (cx.funcional(w, "adv")) |f| tk.adverbio = std.meta.stringToEnum(ir.Tiempo, f.valor);
            if (cx.funcional(w, "clit")) |f| tk.clit = f.valor;
            if (cx.funcional(w, "poss")) |f| tk.poss = f.valor;
            if (cx.numEs(w)) |v| tk.num = v;
            if (cx.esClase(w, "noun")) {
                tk.nombre = w;
            } else {
                for (cx.plural) |p| {
                    if (!std.mem.endsWith(u8, w, p.fin)) continue;
                    const sing = u.fmt("{s}{s}", .{ w[0 .. w.len - p.fin.len], p.anade });
                    if (cx.esClase(sing, "noun")) {
                        tk.nombre = sing;
                        tk.plural = true;
                        break;
                    }
                }
            }
            tk.verbos = morfo.analizar(cx, w, t.acento);
            tk.conoce = tk.pron != null or tk.interr != null or tk.art or tk.prep or tk.neg or tk.clit != null or
                tk.poss != null or tk.determinante_negativo or tk.adverbio != null or tk.num != null or tk.nombre != null or tk.verbos.len > 0 or morfo.esInfinitivo(cx, w) or
                u.eq(w, "y");
        } else if (t.clase == .pregunta) {
            tk.conoce = true;
        }
        r.add(tk);
    }
    return r.slice();
}

// ---------------------------------------------------------------- parser
pub const Resultado = union(enum) { ok: ir.IR, err: []const u8 };
const Err = error{Parse};

const Cl = struct {
    neg: bool = false,
    verbos: []const morfo.Analisis = &.{},
    lema: []const u8 = "",
    ir_a: bool = false,
    clits: []const []const u8 = &.{},
    suj: ?ir.NP = null,
    obj: ?ir.NP = null,
};

const P = struct {
    cx: *Ctx,
    tk: []const Tk,
    i: usize = 0,
    err: []const u8 = "",
    avisos: u.List([]const u8) = .{},
    hay_mayus: bool,

    fn cur(self: *P) ?Tk {
        if (self.i < self.tk.len and self.tk[self.i].clase != .pregunta) return self.tk[self.i];
        return null;
    }

    fn fail(self: *P, comptime f: []const u8, args: anytype) Err {
        if (self.err.len == 0) self.err = u.fmt(f, args);
        return Err.Parse;
    }

    fn donde(self: *P) []const u8 {
        if (self.i < self.tk.len) return u.fmt("'{s}' (posición {d})", .{ self.tk[self.i].lexema, self.tk[self.i].orig });
        return "el final de la pregunta";
    }

    fn esCuantos(self: *P, t: Tk) bool {
        const k = t.interr orelse return false;
        return u.eq(self.cx.canon(k, null), self.cx.canon("cuantos", null));
    }

    fn intransitivo(self: *P, lema: []const u8) bool {
        const lista = self.cx.reglaOr("es", "intransitivos", "");
        var it = std.mem.tokenizeScalar(u8, lista, ',');
        while (it.next()) |x| if (u.eq(x, lema)) return true;
        return false;
    }

    // ---- sintagmas
    fn pronNP(self: *P, key: []const u8) Err!ir.NP {
        var np = ir.NP{ .pron = key };
        if (self.cx.buscar(key).len > 1) {
            np.hint = self.cx.regla("es", u.fmt("sentido.{s}", .{key})) orelse
                return self.fail("'{s}' tiene varios sentidos y no hay regla para elegir", .{key});
            self.avisos.add(u.fmt("'{s}' interpretado como sentido '{s}' (regla es/sentido.{s})", .{ key, np.hint.?, key }));
        }
        return np;
    }

    fn nominal(self: *P) Err!ir.NP {
        const ini = self.i;
        errdefer self.i = ini;
        var np = ir.NP{};
        if (self.cur()) |t| {
            if (t.art or t.determinante_negativo) self.i += 1;
            np.determinante_negativo = t.determinante_negativo;
        }
        var k: usize = 0;
        while (k < 2) : (k += 1) {
            const t = self.cur() orelse break;

            if (t.clase == .numero and t.num == null) {
                return self.fail(
                    "cantidad numerica no representable en {s}",
                    .{self.donde()},
                );
            }

            if (t.poss != null and np.poseedor == null) {
                np.poseedor = t.poss;
                self.i += 1;
                if (t.lexema.len > 0 and (u.eq(t.lexema, "su") or u.eq(t.lexema, "sus")))
                    self.avisos.add("'su' es ambiguo (él/ella/ustedes): se interpretó como 'ustedes' (regla del manual en la BD)");
            } else if (t.num != null and np.num == null and !np.cuantos) {
                const maximo = self.cx.numeroMaximo() orelse
                    return self.fail(
                        "regla es.numero.maximo ausente o invalida",
                        .{},
                    );

                if (t.num.? > maximo) {
                    return self.fail(
                        "cantidad fuera de rango (máximo {d}) en {s}",
                        .{ maximo, self.donde() },
                    );
                }

                np.num = t.num;
                self.i += 1;
            } else if (self.esCuantos(t) and !np.cuantos and np.num == null) {
                np.cuantos = true;
                self.i += 1;
            } else break;
        }
        const t = self.cur() orelse return self.fail("se esperaba un sustantivo en {s}", .{self.donde()});
        const nom = t.nombre orelse return self.fail("se esperaba un sustantivo en {s}", .{self.donde()});
        np.nombre = nom;
        np.plural = t.plural or (np.num != null and np.num.? != 1);
        const cs = self.cx.buscar(nom);
        if (cs.len > 1 and !u.eq(cs[0].sentido, cs[1].sentido) and !(u.eq(cs[0].keth, cs[1].keth))) {
            // homógrafo (tierra): se decide por la mayúscula, según las reglas de la BD
            const sig = if (t.mayus and self.i > 0) "mayuscula" else if (!t.mayus and self.hay_mayus) "minuscula" else "";
            const h = if (sig.len > 0) self.cx.regla("es", u.fmt("sentido.{s}.{s}", .{ nom, sig })) else null;
            np.hint = h orelse return self.fail("'{s}' es ambigua (varios significados) y el texto no permite decidir; escríbala con mayúscula inicial si es el planeta", .{nom});
        }
        self.i += 1;
        return np;
    }

    fn sn(self: *P) Err!ir.NP {
        const error_anterior = self.err;
        const avisos_anteriores = self.avisos.items.items.len;

        // La tilde permite distinguir pronombres
        // de otras categorias con la misma forma normalizada.
        if (self.cur()) |t| {
            if (t.acento and t.pron != null) {
                const np = try self.pronNP(t.pron.?);
                self.i += 1;
                return np;
            }
        }

        // Intentar primero un sintagma nominal.
        if (self.nominal()) |n| {
            return n;
        } else |_| {}

        // Restaurar los diagnosticos de la alternativa fallida.
        self.err = error_anterior;
        self.avisos.items.items.len = avisos_anteriores;

        // Intentar reconocer un pronombre.
        const t = self.cur() orelse return self.fail(
            "se esperaba un sintagma nominal en {s}",
            .{self.donde()},
        );

        if (t.pron) |p| {
            const np = try self.pronNP(p);
            self.i += 1;
            return np;
        }

        return self.fail(
            "se esperaba un sustantivo o pronombre en {s}",
            .{self.donde()},
        );
    }

    const Obj = struct { np: ir.NP, a: bool };

    fn objeto(self: *P) Err!Obj {
        const ini = self.i;
        errdefer self.i = ini;
        var con_a = false;
        if (self.cur()) |t| {
            if (t.prep) {
                con_a = true;
                self.i += 1;
            }
        }
        return .{ .np = try self.sn(), .a = con_a };
    }

    /// Intenta reconocer un objeto opcional.
    /// Si no existe, restaura el estado anterior del parser.
    fn objetoOpcional(self: *P) ?Obj {
        const posicion_anterior = self.i;
        const error_anterior = self.err;
        const avisos_anteriores = self.avisos.items.items.len;

        const resultado = self.objeto() catch {
            self.i = posicion_anterior;
            self.err = error_anterior;

            self.avisos.items.items.len = avisos_anteriores;

            return null;
        };

        // Una alternativa interna fallida no debe dejar
        // errores pendientes si finalmente se reconocio el objeto.
        self.err = error_anterior;

        return resultado;
    }

    // ---- grupo verbal
    fn gv(self: *P) Err!Cl {
        const ini = self.i;
        errdefer self.i = ini;

        var c = Cl{};
        var cl: u.List([]const u8) = .{};

        // Negación.
        if (self.cur()) |t| {
            if (t.neg) {
                c.neg = true;
                self.i += 1;
            }
        }

        // Pronombres clíticos.
        while (self.cur()) |t| {
            if (t.clit == null or t.verbos.len > 0)
                break;

            cl.add(t.clit.?);
            self.i += 1;
        }

        c.clits = cl.slice();

        const t = self.cur() orelse
            return self.fail(
                "se esperaba un verbo en {s}",
                .{self.donde()},
            );

        if (t.verbos.len == 0)
            return self.fail(
                "se esperaba un verbo en {s}",
                .{self.donde()},
            );

        // Consultar el auxiliar definido en las reglas externas.
        const auxiliar = self.cx.regla(
            "es",
            "perifrasis.auxiliar",
        ) orelse return self.fail(
            "regla es.perifrasis.auxiliar ausente",
            .{},
        );

        // El auxiliar debe estar respaldado por el conocimiento
        // morfológico, aunque no tenga traducción léxica propia.
        var auxiliar_conocido = morfo.esInfinitivo(
            self.cx,
            auxiliar,
        );

        if (!auxiliar_conocido) {
            for (self.cx.morfo) |m| {
                if (m.irregular and u.eq(m.lema, auxiliar)) {
                    auxiliar_conocido = true;
                    break;
                }
            }
        }

        if (!auxiliar_conocido)
            return self.fail(
                "regla es.perifrasis.auxiliar invalida",
                .{},
            );

        var es_auxiliar = false;

        for (t.verbos) |v| {
            if (u.eq(v.lema, auxiliar)) {
                es_auxiliar = true;
                break;
            }
        }

        // Construcción perifrástica.
        if (es_auxiliar) {
            const preposicion = self.cx.regla(
                "es",
                "perifrasis.preposicion",
            ) orelse return self.fail(
                "regla es.perifrasis.preposicion ausente",
                .{},
            );

            if (self.cx.funcional(
                preposicion,
                "prep",
            ) == null)
                return self.fail(
                    "regla es.perifrasis.preposicion invalida",
                    .{},
                );

            const tiempo_texto = self.cx.regla(
                "es",
                "perifrasis.tiempo_auxiliar",
            ) orelse return self.fail(
                "regla es.perifrasis.tiempo_auxiliar ausente",
                .{},
            );

            const tiempo = std.meta.stringToEnum(
                ir.Tiempo,
                tiempo_texto,
            ) orelse return self.fail(
                "regla es.perifrasis.tiempo_auxiliar invalida",
                .{},
            );

            if (self.i + 2 >= self.tk.len)
                return self.fail(
                    "perifrasis verbal incompleta en {s}",
                    .{self.donde()},
                );

            const a = self.tk[self.i + 1];
            const b = self.tk[self.i + 2];

            if (!a.prep or !u.eq(a.lexema, preposicion)) {
                return self.fail(
                    "se esperaba la preposicion '{s}' en la perifrasis",
                    .{preposicion},
                );
            }

            if (!morfo.esInfinitivo(
                self.cx,
                b.lexema,
            ))
                return self.fail(
                    "se esperaba un infinitivo en la perifrasis",
                    .{},
                );

            var alternativas: u.List(morfo.Analisis) = .{};

            for (t.verbos) |v| {
                if (u.eq(v.lema, auxiliar) and
                    v.tiempo == tiempo)
                {
                    alternativas.add(v);
                }
            }

            if (alternativas.slice().len == 0)
                return self.fail(
                    "el auxiliar no tiene el tiempo requerido: {s}",
                    .{tiempo_texto},
                );

            c.verbos = alternativas.slice();
            c.lema = b.lexema;
            c.ir_a = true;

            self.i += 3;

            return c;
        }

        // Verbo conjugado sin construcción perifrástica.
        c.verbos = t.verbos;
        c.lema = t.verbos[0].lema;

        self.i += 1;

        return c;
    }

    // ---- cláusula
    fn clausula(self: *P) Err!Cl {
        const ini = self.i;
        const error_anterior = self.err;
        const avisos_anteriores = self.avisos.items.items.len;

        // Alternativa 1: sujeto + verbo + objeto opcional.
        if (self.sn()) |s| {
            if (self.gv()) |g0| {
                var g = g0;

                g.suj = s;

                // El sujeto y el verbo se reconocieron.
                // Descartar errores de alternativas internas.
                self.err = error_anterior;

                if (self.objetoOpcional()) |o| {
                    g.obj = o.np;
                }

                return g;
            } else |_| {}
        } else |_| {}

        // Restaurar el estado antes de intentar otra alternativa.
        self.i = ini;
        self.err = error_anterior;
        self.avisos.items.items.len = avisos_anteriores;

        // Alternativa 2: verbo antepuesto o sujeto omitido.
        var g = try self.gv();

        if (self.objetoOpcional()) |x| {
            if (x.a) {
                g.obj = x.np;
            } else if (x.np.pron != null or
                self.intransitivo(g.lema))
            {
                g.suj = x.np;
            } else {
                g.obj = x.np;
            }

            if (self.objetoOpcional()) |y| {
                if (g.suj != null and g.obj == null) {
                    g.obj = y.np;
                } else if (g.obj != null and
                    g.suj == null and
                    y.np.pron != null)
                {
                    g.suj = y.np;
                } else {
                    return self.fail(
                        "sobran palabras en {s}",
                        .{self.donde()},
                    );
                }
            }
        }

        return g;
    }
};

const Concordancia = struct {
    persona: u8,
    plural: bool,
};

fn leerConcordancia(
    cx: *const Ctx,
    clave: []const u8,
) ?Concordancia {
    const valor = cx.regla("es", clave) orelse
        return null;

    if (valor.len != 2)
        return null;

    if (valor[0] < '1' or valor[0] > '3')
        return null;

    if (valor[1] != 's' and valor[1] != 'p')
        return null;

    return .{
        .persona = valor[0] - '0',
        .plural = valor[1] == 'p',
    };
}

fn concuerda(
    a: morfo.Analisis,
    persona: u8,
    plural: bool,
) bool {
    return a.persona == persona and
        a.plural == plural;
}

pub fn parsear(cx: *Ctx, tk: []const Tk, hay_pregunta: bool, hay_mayus: bool) Resultado {
    var p = P{ .cx = cx, .tk = tk, .hay_mayus = hay_mayus };
    // palabras desconocidas: se retienen, no se adivinan
    var desconocidas: u.List([]const u8) = .{};
    for (tk) |t| if (!t.conoce) desconocidas.add(u.fmt("'{s}' (posición {d})", .{ t.lexema, t.orig }));
    if (desconocidas.items.items.len > 0)
        return .{ .err = u.fmt("palabras sin significado conocido en el manual: {s}", .{u.unir(joinComa(desconocidas.slice()))}) };

    const r = oracion(&p, hay_pregunta) catch return .{ .err = if (p.err.len > 0) p.err else "no se pudo analizar la oración" };
    return .{ .ok = r };
}

fn joinComa(items: []const []const u8) []const []const u8 {
    var r: u.List([]const u8) = .{};
    for (items, 0..) |x, i| r.add(if (i + 1 < items.len) u.fmt("{s},", .{x}) else x);
    return r.slice();
}

fn oracion(p: *P, hay_pregunta: bool) Err!ir.IR {
    const cx = p.cx;
    var pista: ?ir.Tiempo = null;
    if (p.cur()) |t| {
        if (t.adverbio) |tiempo| {
            pista = tiempo;
            p.i += 1;
        }
    }
    var inter: ?[]const u8 = null; // clave canónica del interrogativo
    var rol_fijo: ?ir.Rol = null;
    var np_int: ?ir.NP = null; // sintagma "cuántos X" antepuesto
    var tras_a = false;

    if (p.cur()) |t| {
        if (t.prep and p.i + 1 < p.tk.len and p.tk[p.i + 1].interr != null) {
            tras_a = true;
            p.i += 1;
        }
    }
    if (p.cur()) |t| {
        if (t.interr) |k| {
            const c = cx.canon(k, null);
            if (u.eq(c, cx.canon("cuando", null)) or u.eq(c, cx.canon("donde", null))) {
                inter = c;
                rol_fijo = .adv;
                p.i += 1;
            } else if (p.esCuantos(t)) {
                np_int = try p.nominal();
                inter = cx.canon("cuantos", null);
            } else {
                inter = c;
                p.i += 1;
            }
        }
    }

    var cl = try p.clausula();
    if (p.cur()) |t| {
        if (t.adverbio) |tiempo| {
            if (pista != null and pista.? != tiempo) return p.fail("marcadores de tiempo incompatibles en {s}", .{p.donde()});
            pista = tiempo;
            p.i += 1;
        }
    }
    if (pista) |tiempo| {
        if (cl.ir_a) {
            if (tiempo != .futuro) return p.fail("el marcador temporal no concuerda con 'ir a' + infinitivo", .{});
        } else {
            var alternativas: u.List(morfo.Analisis) = .{};
            for (cl.verbos) |verbo| if (verbo.tiempo == tiempo) alternativas.add(verbo);
            if (alternativas.slice().len == 0) return p.fail("el marcador temporal no concuerda con el verbo", .{});
            cl.verbos = alternativas.slice();
        }
        p.avisos.add(u.fmt("marcador temporal: se interpretó como {s}", .{@tagName(tiempo)}));
    }
    if (p.cur() != null) return p.fail("sobran palabras desde {s}", .{p.donde()});
    // <texto> ::= <oracion> <PREGUNTA>* FIN : después del '?' solo puede haber más signos; nada se descarta en silencio
    for (p.tk[p.i..]) |t| {
        if (t.clase != .pregunta) return p.fail("hay texto después del signo de pregunta, desde '{s}' (posición {d}); envíe una sola pregunta por mensaje", .{ t.lexema, t.orig });
    }

    // ---- reparto de papeles del interrogativo nominal
    var rol: ?ir.Rol = rol_fijo;
    if (inter != null and rol == null) {
        const es_que = u.eq(inter.?, cx.canon("que", null));
        if (es_que or tras_a) {
            rol = .objeto;
        } else if (cl.suj != null) {
            rol = .objeto;
        } else if (np_int != null and !p.intransitivo(cl.lema) and cl.obj == null) {
            rol = .objeto; // "¿Cuántos años esperarán?": verbo transitivo sin objeto → el sintagma es el objeto
        } else rol = .sujeto;
        if (rol.? == .objeto and cl.obj != null) {
            if (cl.suj == null) {
                // "¿Qué envió el mensaje?": el sintagma nominal pospuesto era el sujeto
                cl.suj = cl.obj;
                cl.obj = null;
            } else return p.fail("demasiados complementos para un verbo con interrogativo", .{});
        } else if (rol.? == .sujeto and cl.suj != null) return p.fail("el interrogativo y el sujeto compiten por el mismo papel", .{});
    }
    if (np_int) |n| {
        if (rol.? == .objeto) cl.obj = n else cl.suj = n;
    }

    // ---- verbo: concordancia mediante reglas externas
    var pers: ?u8 = null;
    var plur: bool = false;

    if (cl.suj) |s| {
        const clave = if (s.pron) |pr|
            u.fmt("concordancia.{s}", .{pr})
        else if (s.plural)
            "concordancia.nominal.plural"
        else
            "concordancia.nominal.singular";

        const concordancia = leerConcordancia(
            cx,
            clave,
        ) orelse return p.fail(
            "regla es.{s} ausente o invalida",
            .{clave},
        );

        pers = concordancia.persona;
        plur = concordancia.plural;
    } else if (inter != null and rol.? == .sujeto) {
        const clave = "concordancia.interrogativo";

        const concordancia = leerConcordancia(
            cx,
            clave,
        ) orelse return p.fail(
            "regla es.{s} ausente o invalida",
            .{clave},
        );

        pers = concordancia.persona;
        plur = concordancia.plural;
    }

    var elegido = cl.verbos[0];

    if (pers) |pe| {
        var hallado = false;

        for (cl.verbos) |a| {
            if (concuerda(a, pe, plur)) {
                elegido = a;
                hallado = true;
                break;
            }
        }

        if (!hallado) {
            return p.fail(
                "el verbo no concuerda con el sujeto",
                .{},
            );
        }
    }

    if (cl.verbos.len > 1 and pers == null) {
        p.avisos.add(
            "verbo con varias lecturas posibles; " ++
                "se usó la más probable según la ortografía",
        );
    }

    // ---- sujeto omitido → regla de la BD según persona y número
    if (cl.suj == null and !(inter != null and rol.? == .sujeto)) {
        const clave = u.fmt("omitido.{d}{s}", .{ elegido.persona, if (elegido.plural) "p" else "s" });
        const pr = cx.regla("es", clave) orelse return p.fail("sujeto omitido y no hay regla '{s}'", .{clave});
        cl.suj = try p.pronNP(pr);
        p.avisos.add(u.fmt("sujeto omitido: se asumió '{s}' (regla es/{s})", .{ pr, clave }));
    }
    if (cl.obj == null and cl.clits.len > 0) {
        for (cl.clits) |c| {
            cl.obj = try p.pronNP(c);
            break;
        }
    }

    var avisos = p.avisos;

    if (!hay_pregunta and inter == null) {
        avisos.add(
            "sin signos de interrogación ni interrogativo: " ++
                "se trató como afirmación",
        );
    }

    const lema_principal = if (cl.ir_a)
        cl.lema
    else
        elegido.lema;

    const raiz_principal = if (cl.ir_a)
        morfo.raizInfinitivo(lema_principal)
    else
        elegido.raiz;

    return .{
        .pregunta = hay_pregunta or inter != null,

        .interr = if (inter) |k|
            ir.Interr{
                .palabra = k,
                .rol = rol.?,
            }
        else
            null,

        .neg = cl.neg or
            (cl.suj != null and
                cl.suj.?.determinante_negativo) or
            (cl.obj != null and
                cl.obj.?.determinante_negativo),

        .tiempo = if (cl.ir_a)
            .futuro
        else
            elegido.tiempo,

        .verbo = lema_principal,
        .raiz = raiz_principal,
        .persona = elegido.persona,
        .plural_verbal = elegido.plural,
        .futuro_perifrastico = cl.ir_a,

        .sujeto = cl.suj,
        .objeto = cl.obj,
        .avisos = avisos.slice(),
    };
}
