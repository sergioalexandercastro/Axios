//! Fase 8 — Validador: analizador léxico (AFD) y sintáctico propios de Kethari y de Ozh.
//! Es independiente de los generadores: lee el texto alienígena como lo leería un receptor,
//! reconstruye lo que dice (retrotraducción) y exige que coincida con la pregunta original.
//! Una frase que no se reconoce, o que se lee distinto, NO se aprueba (condición 2 de Axios).
const std = @import("std");
const u = @import("util.zig");
const Ctx = @import("ctx.zig").Ctx;
const Lex = @import("ctx.zig").Lex;
const ir = @import("ir.zig");
const numeros = @import("numeros.zig");

pub const Valid = struct { ok: bool, motivo: []const u8, glosa: []const u8, ambigua: bool };

const TI = enum { ninguno, cuando, donde, que, quien, cuantos };
const K = enum { pron, noun, num, interr, verb, part, tm_pas, tm_fut, neg };

const Item = struct {
    k: K,
    w: []const u8,
    pl: bool = false,
    num: u32 = 0,
    neg: bool = false,
    tiempo: ir.Tiempo = .presente,
    preg: bool = false,
    ti: TI = .ninguno,
};

const LNP = struct {
    w: []const u8,
    pron: bool,
    pl: bool = false,
    num: ?u32 = null,
    poss: ?[]const u8 = null,
    cuantos: bool = false,
};

const Lect = struct {
    pregunta: bool,
    interr: []const u8, // palabra alienígena ("" si no hay)
    rol: ir.Rol,
    neg: bool,
    tiempo: ir.Tiempo,
    verbo: []const u8,
    suj: ?LNP,
    obj: ?LNP,
};

// ------------------------------------------------------------ AFD léxico alienígena
// INICIO --letra--> PALABRA --letra--> PALABRA --'-'--> GUION --letra--> PALABRA
fn esLetra(ch: u8) bool {
    return std.ascii.isAlphabetic(ch) or ch >= 0x80; // ʔ y ü llegan como bytes ≥ 0x80
}

fn lexAlien(texto: []const u8, motivo: *[]const u8) ?[]const []const u8 {
    const Est = enum { inicio, palabra, guion };
    var r: u.List([]const u8) = .{};
    var est: Est = .inicio;
    var ini: usize = 0;
    var i: usize = 0;
    while (i <= texto.len) : (i += 1) {
        const ch: u8 = if (i < texto.len) texto[i] else ' ';
        switch (est) {
            .inicio => {
                if (esLetra(ch)) {
                    est = .palabra;
                    ini = i;
                } else if (ch != ' ') {
                    motivo.* = u.fmt("carácter no válido '{c}' en la posición {d}", .{ ch, i });
                    return null;
                }
            },
            .palabra => {
                if (esLetra(ch)) {} else if (ch == '-') {
                    est = .guion;
                } else {
                    r.add(texto[ini..i]);
                    est = .inicio;
                    if (ch != ' ') {
                        motivo.* = u.fmt("carácter no válido '{c}' en la posición {d}", .{ ch, i });
                        return null;
                    }
                }
            },
            .guion => {
                if (esLetra(ch)) {
                    est = .palabra;
                } else {
                    motivo.* = u.fmt("guion mal colocado en la posición {d}", .{i});
                    return null;
                }
            },
        }
    }
    return r.slice();
}

// ------------------------------------------------------------ clasificación de palabras
fn alien(e: Lex, lengua: []const u8) []const u8 {
    return if (u.eq(lengua, "kethari")) e.keth else e.ozh;
}

fn tipoInterr(cx: *const Ctx, e: Lex) TI {
    const c = cx.canon(e.es, null);
    inline for (.{ .{ "cuando", TI.cuando }, .{ "donde", TI.donde }, .{ "que", TI.que }, .{ "quien", TI.quien }, .{ "cuantos", TI.cuantos } }) |p| {
        if (u.eq(c, cx.canon(p[0], null))) return p[1];
    }
    return .ninguno;
}

fn exacta(
    cx: *const Ctx,
    lengua: []const u8,
    w: []const u8,
) ?Item {
    for (cx.lex) |e| {
        if (!u.eq(alien(e, lengua), w)) continue;

        if (u.eq(e.clase, "pron")) {
            cx.registrarLexico(e.id);

            return .{
                .k = .pron,
                .w = w,
            };
        }

        if (u.eq(e.clase, "noun")) {
            cx.registrarLexico(e.id);

            return .{
                .k = .noun,
                .w = w,
            };
        }

        if (u.eq(e.clase, "verb")) {
            cx.registrarLexico(e.id);

            return .{
                .k = .verb,
                .w = w,
            };
        }

        if (u.eq(e.clase, "interr")) {
            cx.registrarLexico(e.id);

            return .{
                .k = .interr,
                .w = w,
                .ti = tipoInterr(cx, e),
            };
        }
    }

    return null;
}

fn esVerbo(
    cx: *const Ctx,
    lengua: []const u8,
    w: []const u8,
) bool {
    for (cx.lex) |e| {
        if (u.eq(e.clase, "verb") and
            u.eq(alien(e, lengua), w))
        {
            cx.registrarLexico(e.id);

            return true;
        }
    }

    return false;
}

fn esNombre(
    cx: *const Ctx,
    lengua: []const u8,
    w: []const u8,
) bool {
    for (cx.lex) |e| {
        if (u.eq(e.clase, "noun") and
            u.eq(alien(e, lengua), w))
        {
            cx.registrarLexico(e.id);

            return true;
        }
    }

    return false;
}

fn clasificar(cx: *const Ctx, lengua: []const u8, w: []const u8) ?Item {
    const kethari = u.eq(lengua, "kethari");
    if (kethari) {
        if (cx.regla(lengua, "particula.pregunta")) |ka| if (u.eq(ka, w)) return .{ .k = .part, .w = w };
        if (exacta(cx, lengua, w)) |it| return it;
        if (numeros.deLengua(cx, lengua, w)) |v| return .{ .k = .num, .w = w, .num = v };
        // verbo con afijos: [nu-]raíz[-ok|-ime]
        const pre = cx.regla(lengua, "prefijo.negacion") orelse "";
        const sufs = [_]struct { s: []const u8, t: ir.Tiempo }{
            .{ .s = cx.regla(lengua, "sufijo.pasado") orelse "", .t = .pasado },
            .{ .s = cx.regla(lengua, "sufijo.futuro") orelse "", .t = .futuro },
            .{ .s = "", .t = .presente },
        };
        var resto = w;
        var neg = false;
        if (pre.len > 0 and std.mem.startsWith(u8, w, pre)) {
            resto = w[pre.len..];
            neg = true;
        }
        for ([_]bool{ true, false }) |con_pre| {
            const base = if (con_pre) resto else w;
            if (con_pre and !neg) continue;
            for (sufs) |sf| {
                if (sf.s.len == 0 and sf.t != .presente) continue;
                if (sf.s.len > 0 and !std.mem.endsWith(u8, base, sf.s)) continue;
                const stem = base[0 .. base.len - sf.s.len];
                if (esVerbo(cx, lengua, stem) and (con_pre or sf.s.len > 0))
                    return .{ .k = .verb, .w = stem, .neg = con_pre, .tiempo = sf.t };
            }
        }
        const pl = cx.regla(lengua, "sufijo.plural") orelse "";
        if (pl.len > 0 and std.mem.endsWith(u8, w, pl) and esNombre(cx, lengua, w[0 .. w.len - pl.len]))
            return .{ .k = .noun, .w = w[0 .. w.len - pl.len], .pl = true };
        return null;
    }
    // Ozh
    if (cx.regla(lengua, "particulas")) |ps| {
        var it = std.mem.tokenizeScalar(u8, ps, ',');
        while (it.next()) |p| if (u.eq(p, w)) return .{ .k = .part, .w = w };
    }
    if (cx.regla(lengua, "marca.pasado")) |m| if (u.eq(m, w)) return .{ .k = .tm_pas, .w = w };
    if (cx.regla(lengua, "marca.futuro")) |m| if (u.eq(m, w)) return .{ .k = .tm_fut, .w = w };
    if (cx.regla(lengua, "palabra.negacion")) |m| if (u.eq(m, w)) return .{ .k = .neg, .w = w };
    if (exacta(cx, lengua, w)) |it| return it;
    if (numeros.deLengua(cx, lengua, w)) |v| return .{ .k = .num, .w = w, .num = v };
    const pq = cx.regla(lengua, "prefijo.pregunta") orelse "";
    if (pq.len > 0 and std.mem.startsWith(u8, w, pq) and esVerbo(cx, lengua, w[pq.len..]))
        return .{ .k = .verb, .w = w[pq.len..], .preg = true };
    return null;
}

// ------------------------------------------------------------ segmentación de sintagmas
fn con(acc: []const LNP, x: LNP) []const LNP {
    var l: u.List(LNP) = .{};
    for (acc) |a| l.add(a);
    l.add(x);
    return l.slice();
}

const Nom = struct { np: LNP, largo: usize };

fn nominalEn(
    items: []const Item,
    i: usize,
    numero_antes: bool,
) ?Nom {
    var j = i;
    var num: ?u32 = null;
    var cu = false;

    if (numero_antes and j < items.len) {
        if (items[j].k == .num) {
            num = items[j].num;
            j += 1;
        } else if (items[j].k == .interr and
            items[j].ti == .cuantos)
        {
            cu = true;
            j += 1;
        }
    }

    if (j >= items.len or items[j].k != .noun)
        return null;

    const sustantivo = items[j];
    j += 1;

    if (!numero_antes and j < items.len) {
        if (items[j].k == .num) {
            num = items[j].num;
            j += 1;
        } else if (items[j].k == .interr and
            items[j].ti == .cuantos)
        {
            cu = true;
            j += 1;
        }
    }

    return .{
        .np = .{
            .w = sustantivo.w,
            .pron = false,
            .pl = sustantivo.pl,
            .num = num,
            .cuantos = cu,
        },
        .largo = j - i,
    };
}

fn segmentar(
    items: []const Item,
    i: usize,
    acc: []const LNP,
    poss_antes: bool,
    numero_antes: bool,
    out: *u.List([]const LNP),
) void {
    if (i == items.len) {
        out.add(acc);
        return;
    }

    const it = items[i];

    if (it.k == .pron) {
        segmentar(
            items,
            i + 1,
            con(acc, .{
                .w = it.w,
                .pron = true,
            }),
            poss_antes,
            numero_antes,
            out,
        );

        if (poss_antes) {
            if (nominalEn(
                items,
                i + 1,
                numero_antes,
            )) |n| {
                var np = n.np;
                np.poss = it.w;

                segmentar(
                    items,
                    i + 1 + n.largo,
                    con(acc, np),
                    poss_antes,
                    numero_antes,
                    out,
                );
            }
        }
    }

    if (nominalEn(items, i, numero_antes)) |n| {
        segmentar(
            items,
            i + n.largo,
            con(acc, n.np),
            poss_antes,
            numero_antes,
            out,
        );

        if (!poss_antes and
            i + n.largo < items.len and
            items[i + n.largo].k == .pron)
        {
            var np = n.np;
            np.poss = items[i + n.largo].w;

            segmentar(
                items,
                i + n.largo + 1,
                con(acc, np),
                poss_antes,
                numero_antes,
                out,
            );
        }
    }
}

// ------------------------------------------------------------ papeles (sujeto / objeto)
const Papeles = struct { suj: ?LNP, obj: ?LNP, rol: ir.Rol };

// ------------------------------------------------------------ lectura de una frase
const CasillaLeida = struct {
    codigo: u8,
    inicio: usize,
    fin: usize,
};

const CoincidenciaOrden = struct {
    casillas: [7]CasillaLeida = undefined,
    cantidad: usize = 0,
};

fn admiteCasilla(
    codigo: u8,
    items: []const Item,
    kethari: bool,
) bool {
    if (items.len == 0) {
        return codigo != 'V' and codigo != 'P';
    }

    switch (codigo) {
        'V' => return items.len == 1 and
            items[0].k == .verb,

        'P' => return items.len == 1 and
            items[0].k == .part,

        'T' => return items.len == 1 and
            (items[0].k == .tm_pas or
                items[0].k == .tm_fut),

        'N' => return items.len == 1 and
            items[0].k == .neg,

        'S', 'O' => {
            for (items) |item| {
                switch (item.k) {
                    .pron, .noun, .num => {},
                    else => return false,
                }
            }
            return true;
        },

        'I' => {
            if (!kethari) {
                return items.len == 1 and
                    items[0].k == .interr;
            }

            if (items.len == 1 and
                items[0].k == .interr)
                return true;

            var cantidad_interr: usize = 0;

            for (items) |item| {
                switch (item.k) {
                    .interr => {
                        if (item.ti != .cuantos)
                            return false;

                        cantidad_interr += 1;
                    },
                    .noun, .pron => {},
                    else => return false,
                }
            }

            return cantidad_interr == 1;
        },

        else => return false,
    }
}
fn reconocerOrden(
    items: []const Item,
    plantilla: []const u8,
    indice_casilla: usize,
    indice_token: usize,
    kethari: bool,
    actual: CoincidenciaOrden,
    resultados: *u.List(CoincidenciaOrden),
) void {
    if (indice_casilla == plantilla.len) {
        if (indice_token == items.len)
            resultados.add(actual);

        return;
    }

    const codigo = plantilla[indice_casilla];

    const maximo: usize = switch (codigo) {
        'S', 'O' => 3,
        'I' => if (kethari) 3 else 1,
        else => 1,
    };

    const disponibles = items.len - indice_token;
    const limite = @min(maximo, disponibles);

    var largo: usize = 0;

    while (largo <= limite) : (largo += 1) {
        const fin = indice_token + largo;
        const fragmento = items[indice_token..fin];

        if (!admiteCasilla(
            codigo,
            fragmento,
            kethari,
        )) continue;

        var siguiente = actual;

        siguiente.casillas[siguiente.cantidad] = .{
            .codigo = codigo,
            .inicio = indice_token,
            .fin = fin,
        };

        siguiente.cantidad += 1;

        reconocerOrden(
            items,
            plantilla,
            indice_casilla + 1,
            fin,
            kethari,
            siguiente,
            resultados,
        );
    }
}
fn coincidenciasOrden(
    cx: *const Ctx,
    lengua: []const u8,
    pregunta: bool,
    items: []const Item,
) ?[]const CoincidenciaOrden {
    const externa = cx.plantillaOrden(
        lengua,
        pregunta,
    ) orelse return null;

    var compacta: [7]u8 = undefined;
    var cantidad: usize = 0;

    var it = std.mem.tokenizeScalar(
        u8,
        externa,
        ' ',
    );

    while (it.next()) |casilla| {
        compacta[cantidad] = casilla[0];
        cantidad += 1;
    }

    var resultados: u.List(CoincidenciaOrden) = .{};

    reconocerOrden(
        items,
        compacta[0..cantidad],
        0,
        0,
        u.eq(lengua, "kethari"),
        .{},
        &resultados,
    );

    return resultados.slice();
}
fn contenidoCasilla(
    items: []const Item,
    coincidencia: CoincidenciaOrden,
    codigo: u8,
) []const Item {
    for (coincidencia.casillas[0..coincidencia.cantidad]) |c| {
        if (c.codigo == codigo)
            return items[c.inicio..c.fin];
    }

    return &.{};
}
fn leerCasillaNominal(
    items: []const Item,
    poss_antes: bool,
    numero_antes: bool,
    out: *u.List(?LNP),
) void {
    if (items.len == 0) {
        out.add(null);
        return;
    }

    var segs: u.List([]const LNP) = .{};

    segmentar(
        items,
        0,
        &.{},
        poss_antes,
        numero_antes,
        &segs,
    );

    for (segs.slice()) |nps| {
        if (nps.len == 1)
            out.add(nps[0]);
    }
}
fn papelesCasillas(
    sujeto: ?LNP,
    objeto: ?LNP,
    interrogado: ?LNP,
    ti: TI,
    kethari: bool,
) ?Papeles {
    // Afirmaciones, preguntas cerradas
    // e interrogativos adverbiales.
    if (ti == .ninguno or
        ti == .cuando or
        ti == .donde)
    {
        if (sujeto == null)
            return null;

        return .{
            .suj = sujeto,
            .obj = objeto,
            .rol = .adv,
        };
    }

    // Kethari: el interrogativo nominal
    // ocupa su propia casilla.
    if (kethari) {
        if (ti == .cuantos and interrogado == null)
            return null;

        if (sujeto != null and objeto != null)
            return null;

        if (sujeto) |s| {
            const x_objeto = (ti == .que) or s.pron;

            if (!x_objeto)
                return null;

            return .{
                .suj = s,
                .obj = interrogado,
                .rol = .objeto,
            };
        }

        if (objeto) |o| {
            const x_objeto = (ti == .que) or o.pron;

            if (x_objeto)
                return null;
        }

        return .{
            .suj = interrogado,
            .obj = objeto,
            .rol = .sujeto,
        };
    }

    // Ozh: el interrogativo de cantidad
    // se aplica a un sintagma nominal.
    if (ti == .cuantos) {
        if (sujeto) |s| {
            if (objeto) |o| {
                if (!o.pron) {
                    var x = o;
                    x.cuantos = true;

                    return .{
                        .suj = s,
                        .obj = x,
                        .rol = .objeto,
                    };
                }
            }

            if (!s.pron) {
                var x = s;
                x.cuantos = true;

                return .{
                    .suj = x,
                    .obj = objeto,
                    .rol = .sujeto,
                };
            }
        }

        return null;
    }

    // Ozh: interrogativos nominales.
    if (sujeto != null and objeto != null)
        return null;

    if (sujeto) |s| {
        const x_objeto = (ti == .que) or s.pron;

        if (!x_objeto)
            return null;

        return .{
            .suj = s,
            .obj = null,
            .rol = .objeto,
        };
    }

    if (objeto) |o| {
        const x_objeto = (ti == .que) or o.pron;

        if (x_objeto)
            return null;
    }

    return .{
        .suj = null,
        .obj = objeto,
        .rol = .sujeto,
    };
}
pub const Leido = struct { ok: bool, motivo: []const u8, lecturas: []Lect };

fn malo(m: []const u8) Leido {
    return .{ .ok = false, .motivo = m, .lecturas = &.{} };
}

fn leer(
    cx: *const Ctx,
    lengua: []const u8,
    texto: []const u8,
) Leido {
    const kethari = u.eq(lengua, "kethari");

    // 1. Analisis lexico independiente.
    var mot: []const u8 = "";

    const ws = lexAlien(
        texto,
        &mot,
    ) orelse return malo(mot);

    if (ws.len == 0)
        return malo("frase vacía");

    var items: u.List(Item) = .{};

    for (ws) |w| {
        const it = clasificar(
            cx,
            lengua,
            w,
        ) orelse return malo(u.fmt(
            "palabra '{s}' no reconocida en {s}",
            .{ w, lengua },
        ));

        items.add(it);
    }

    const its = items.slice();

    // 2. Identificar el verbo y la interrogacion
    // sin depender de su posicion.
    var vi: ?usize = null;
    var preg = false;

    for (its, 0..) |it, i| {
        if (it.k == .verb) {
            if (vi != null)
                return malo("hay más de un verbo");

            vi = i;

            if (!kethari)
                preg = it.preg;
        }

        if (kethari and it.k == .part)
            preg = true;
    }

    const v = vi orelse return malo("no hay verbo");

    // 3. Consultar la configuracion externa.
    const poss_antes = cx.posicion(
        lengua,
        "posesion",
    ) orelse return malo(u.fmt(
        "regla ausente o inválida: {s}.posesion",
        .{lengua},
    ));

    const numero_antes = cx.posicion(
        lengua,
        "numero.posicion",
    ) orelse return malo(u.fmt(
        "regla ausente o inválida: {s}.numero.posicion",
        .{lengua},
    ));

    // 4. Reconocer la plantilla vigente.
    const coincidencias = coincidenciasOrden(
        cx,
        lengua,
        preg,
        its,
    ) orelse return malo(u.fmt(
        "plantilla gramatical ausente o inválida en {s}",
        .{lengua},
    ));

    if (coincidencias.len == 0)
        return malo(
            "la frase no cumple la plantilla gramatical vigente",
        );

    var lects: u.List(Lect) = .{};

    // 5. Reconstruir cada interpretacion posible.
    for (coincidencias) |c| {
        const tokens_s = contenidoCasilla(
            its,
            c,
            'S',
        );

        const tokens_o = contenidoCasilla(
            its,
            c,
            'O',
        );

        const tokens_i = contenidoCasilla(
            its,
            c,
            'I',
        );

        const tokens_t = contenidoCasilla(
            its,
            c,
            'T',
        );

        const tokens_n = contenidoCasilla(
            its,
            c,
            'N',
        );

        var neg = its[v].neg;
        var tiempo = its[v].tiempo;

        if (!kethari) {
            neg = tokens_n.len > 0;

            if (tokens_t.len > 0) {
                tiempo = if (tokens_t[0].k == .tm_pas)
                    .pasado
                else
                    .futuro;
            }
        }

        var ti: TI = .ninguno;
        var interr_w: []const u8 = "";

        for (tokens_i) |it| {
            if (it.k == .interr) {
                ti = it.ti;
                interr_w = it.w;
            }
        }

        if (tokens_i.len > 0 and !preg)
            continue;

        if (tokens_i.len > 0 and ti == .ninguno)
            continue;

        // 6. Analizar los sintagmas de S y O.
        var sujetos: u.List(?LNP) = .{};
        var objetos: u.List(?LNP) = .{};
        var interrogados: u.List(?LNP) = .{};

        leerCasillaNominal(
            tokens_s,
            poss_antes,
            numero_antes,
            &sujetos,
        );

        leerCasillaNominal(
            tokens_o,
            poss_antes,
            numero_antes,
            &objetos,
        );

        // Kethari integra "cuantos" con el
        // sustantivo dentro de la casilla I.
        if (kethari and ti == .cuantos) {
            leerCasillaNominal(
                tokens_i,
                poss_antes,
                numero_antes,
                &interrogados,
            );
        } else {
            interrogados.add(null);
        }

        // 7. Evaluar todas las combinaciones.
        for (sujetos.slice()) |s| {
            for (objetos.slice()) |o| {
                for (interrogados.slice()) |x| {
                    const p = papelesCasillas(
                        s,
                        o,
                        x,
                        ti,
                        kethari,
                    ) orelse continue;

                    lects.add(.{
                        .pregunta = preg,
                        .interr = interr_w,
                        .rol = p.rol,
                        .neg = neg,
                        .tiempo = tiempo,
                        .verbo = its[v].w,
                        .suj = p.suj,
                        .obj = p.obj,
                    });
                }
            }
        }
    }

    // 8. Aprobar solamente lecturas completas.
    if (lects.slice().len == 0)
        return malo(
            "la estructura de sintagmas no es válida",
        );

    return .{
        .ok = true,
        .motivo = "",
        .lecturas = lects.slice(),
    };
}
// ------------------------------------------------------------ lo esperado según la IR
fn ent(
    cx: *const Ctx,
    es: []const u8,
    sentido: ?[]const u8,
) ?Lex {
    const cs = cx.buscar(es);

    if (cs.len == 0) return null;

    if (sentido) |s| {
        for (cs) |e| {
            if (u.eq(e.sentido, s)) {
                cx.registrarLexico(e.id);

                return e;
            }
        }
    }

    const entrada = cs[0];

    cx.registrarLexico(entrada.id);

    return entrada;
}

fn esperadoNP(cx: *const Ctx, lengua: []const u8, n: ?ir.NP) ?LNP {
    const x = n orelse return null;
    const kethari = u.eq(lengua, "kethari");
    if (x.pron) |p| return .{ .w = alien(ent(cx, p, x.hint) orelse return null, lengua), .pron = true };
    const e = ent(cx, x.nombre.?, x.hint) orelse return null;
    var poss: ?[]const u8 = null;
    if (x.poseedor) |ps| poss = alien(ent(cx, ps, cx.regla("es", u.fmt("sentido.{s}", .{ps}))) orelse return null, lengua);
    return .{ .w = alien(e, lengua), .pron = false, .pl = kethari and (x.plural or x.cuantos), .num = x.num, .poss = poss, .cuantos = x.cuantos };
}

fn eqNP(a: ?LNP, b: ?LNP) bool {
    if (a == null and b == null) return true;
    if (a == null or b == null) return false;
    const x = a.?;
    const y = b.?;
    const pa = x.poss orelse "";
    const pb = y.poss orelse "";
    return u.eq(x.w, y.w) and x.pron == y.pron and x.pl == y.pl and x.num == y.num and u.eq(pa, pb) and x.cuantos == y.cuantos;
}

fn glosaNP(cx: *const Ctx, lengua: []const u8, n: ?LNP) []const u8 {
    const x = n orelse return "-";
    const cl = if (x.pron) "pron" else "noun";
    var s = esDe(cx, lengua, x.w, cl);
    if (x.num) |v| s = u.fmt("{d} {s}", .{ v, s });
    if (x.cuantos) s = u.fmt("¿cuántos? {s}", .{s});
    if (x.pl) s = u.fmt("{s}(pl)", .{s});
    if (x.poss) |p| s = u.fmt("{s} de {s}", .{ s, esDe(cx, lengua, p, "pron") });
    return s;
}

fn esDe(
    cx: *const Ctx,
    lengua: []const u8,
    w: []const u8,
    clase: []const u8,
) []const u8 {
    var l: u.List([]const u8) = .{};

    for (cx.lex) |e| {
        if (u.eq(e.clase, clase) and
            u.eq(alien(e, lengua), w))
        {
            cx.registrarLexico(e.id);

            if (!u.contiene(l.slice(), e.es)) {
                l.add(e.es);
            }
        }
    }

    if (l.slice().len == 0) return w;

    return std.mem.join(
        u.alloc(),
        "/",
        l.slice(),
    ) catch w;
}

fn glosa(cx: *const Ctx, lengua: []const u8, l: Lect) []const u8 {
    const t: []const u8 = switch (l.tiempo) {
        .pasado => "pasado",
        .futuro => "futuro",
        .presente => "presente",
    };
    const it = if (l.interr.len > 0) u.fmt(" interr={s}({s})", .{ esDe(cx, lengua, l.interr, "interr"), @tagName(l.rol) }) else "";
    return u.fmt("{s}{s}{s} {s} ({s}) sujeto={s} objeto={s}", .{
        if (l.pregunta) "PREGUNTA" else "AFIRMACION",
        it,
        if (l.neg) " NO" else "",
        esDe(cx, lengua, l.verbo, "verb"),
        t,
        glosaNP(cx, lengua, l.suj),
        glosaNP(cx, lengua, l.obj),
    });
}

/// Referencia lexica identificada en una senal.
pub const ReferenciaSenal = struct {
    lexico_id: i64,
    palabra: []const u8,
    significado: []const u8,
    forma: []const u8,
    sentido: []const u8,
    ambigua: bool,
};

pub const AnalisisSenal = struct {
    ok: bool,
    motivo: []const u8 = "",
    referencias: []const ReferenciaSenal = &.{},
    ambiguedad_sintactica: bool = false,
};

/// Recupera las entradas correspondientes a las
/// formas reconocidas por el analizador alienigena.
pub fn analizarEvidenciasSenal(
    cx: *const Ctx,
    lengua: []const u8,
    texto: []const u8,
) AnalisisSenal {
    if (!u.eq(lengua, "kethari") and
        !u.eq(lengua, "ozh"))
    {
        return .{
            .ok = false,
            .motivo = "lengua no reconocida",
        };
    }

    const lectura = leer(cx, lengua, texto);

    if (!lectura.ok) {
        return .{
            .ok = false,
            .motivo = lectura.motivo,
        };
    }

    var motivo: []const u8 = "";

    const palabras = lexAlien(
        texto,
        &motivo,
    ) orelse return .{
        .ok = false,
        .motivo = motivo,
    };

    var referencias: u.List(ReferenciaSenal) = .{};

    for (palabras) |forma| {
        const item = clasificar(
            cx,
            lengua,
            forma,
        ) orelse return .{
            .ok = false,
            .motivo = "forma no reconocida",
        };

        const clase: []const u8 = switch (item.k) {
            .pron => "pron",
            .noun => "noun",
            .verb => "verb",
            .interr => "interr",
            else => continue,
        };

        var candidatos: usize = 0;

        for (cx.lex) |entrada| {
            if (u.eq(entrada.clase, clase) and
                u.eq(alien(entrada, lengua), item.w))
            {
                candidatos += 1;
            }
        }

        for (cx.lex) |entrada| {
            if (!u.eq(entrada.clase, clase))
                continue;

            if (!u.eq(alien(entrada, lengua), item.w))
                continue;

            var repetida = false;

            for (referencias.slice()) |existente| {
                if (existente.lexico_id == entrada.id and
                    u.eq(existente.forma, forma))
                {
                    repetida = true;
                    break;
                }
            }

            if (repetida) continue;

            referencias.add(.{
                .lexico_id = entrada.id,
                .palabra = item.w,
                .significado = entrada.es,
                .forma = forma,
                .sentido = entrada.sentido,
                .ambigua = candidatos > 1,
            });
        }
    }

    return .{
        .ok = true,
        .referencias = referencias.slice(),
        .ambiguedad_sintactica = lectura.lecturas.len > 1,
    };
}

/// Lee `texto` (en `lengua`) y devuelve la retrotraducción de su primera lectura, o el motivo del rechazo.
pub fn retrotraducir(cx: *const Ctx, lengua: []const u8, texto: []const u8) Valid {
    const r = leer(cx, lengua, texto);
    if (!r.ok) return .{ .ok = false, .motivo = r.motivo, .glosa = "", .ambigua = false };
    return .{ .ok = true, .motivo = "", .glosa = glosa(cx, lengua, r.lecturas[0]), .ambigua = r.lecturas.len > 1 };
}

pub fn validar(cx: *const Ctx, lengua: []const u8, texto: []const u8, r: ir.IR) Valid {
    const rd = leer(cx, lengua, texto);
    if (!rd.ok) return .{ .ok = false, .motivo = rd.motivo, .glosa = "", .ambigua = false };
    const iw: []const u8 = if (r.interr) |i| alien(ent(cx, i.palabra, null) orelse return .{ .ok = false, .motivo = "interrogativo sin entrada", .glosa = "", .ambigua = false }, lengua) else "";
    const v = ent(cx, r.verbo, null) orelse return .{ .ok = false, .motivo = "verbo sin entrada", .glosa = "", .ambigua = false };
    const esp = Lect{
        .pregunta = r.pregunta,
        .interr = iw,
        .rol = if (r.interr) |i| i.rol else .adv,
        .neg = r.neg,
        .tiempo = r.tiempo,
        .verbo = alien(v, lengua),
        .suj = esperadoNP(cx, lengua, r.sujeto),
        .obj = esperadoNP(cx, lengua, r.objeto),
    };
    for (rd.lecturas) |l| {
        if (l.pregunta == esp.pregunta and u.eq(l.interr, esp.interr) and (iw.len == 0 or l.rol == esp.rol) and l.neg == esp.neg and
            l.tiempo == esp.tiempo and u.eq(l.verbo, esp.verbo) and eqNP(l.suj, esp.suj) and eqNP(l.obj, esp.obj))
        {
            return .{ .ok = true, .motivo = "", .glosa = glosa(cx, lengua, l), .ambigua = rd.lecturas.len > 1 };
        }
    }
    return .{ .ok = false, .motivo = u.fmt("la frase es gramatical pero se lee distinto de lo preguntado: se lee «{s}»", .{glosa(cx, lengua, rd.lecturas[0])}), .glosa = glosa(cx, lengua, rd.lecturas[0]), .ambigua = rd.lecturas.len > 1 };
}
test "AXF-02: reconocimiento de plantillas sintacticas" {
    const items = [_]Item{
        .{
            .k = .pron,
            .w = "anir",
        },
        .{
            .k = .num,
            .w = "mok-ra",
            .num = 26,
        },
        .{
            .k = .noun,
            .w = "sorinesh",
            .pl = true,
        },
        .{
            .k = .verb,
            .w = "kor",
            .tiempo = .pasado,
        },
    };

    var original: u.List(CoincidenciaOrden) = .{};

    reconocerOrden(
        &items,
        "SOV",
        0,
        0,
        true,
        .{},
        &original,
    );

    try std.testing.expect(
        original.slice().len > 0,
    );

    var incorrecto: u.List(CoincidenciaOrden) = .{};

    reconocerOrden(
        &items,
        "VSO",
        0,
        0,
        true,
        .{},
        &incorrecto,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        incorrecto.slice().len,
    );

    const reordenados = [_]Item{
        items[3],
        items[0],
        items[1],
        items[2],
    };

    var alternativo: u.List(CoincidenciaOrden) = .{};

    reconocerOrden(
        &reordenados,
        "VSO",
        0,
        0,
        true,
        .{},
        &alternativo,
    );

    try std.testing.expect(
        alternativo.slice().len > 0,
    );
}
