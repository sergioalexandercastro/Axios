//! Tubería completa: normalizar → léxico → corregir → morfología/sintaxis → IR → generar → validar → registrar.
//! Condición 1 de Axios: la pregunta se registra ANTES de procesarla y siempre queda con una respuesta
//! (traducción o explicación). Condición 2: solo sale lo que el validador relee y aprueba.
const std = @import("std");
const u = @import("util.zig");
const dbm = @import("db.zig");
const Ctx = @import("ctx.zig").Ctx;
const norm = @import("norm.zig");
const lexer = @import("lexer.zig");
const corrector = @import("corrector.zig");
const parser = @import("parser.zig");
const ir = @import("ir.zig");
const gen = @import("gen.zig");
const valid = @import("valid.zig");

pub const Sistema = struct {
    db: *dbm.Db,
    cx: *Ctx,
    vocab: corrector.Vocab,
};

pub fn iniciar(db: *dbm.Db) !Sistema {
    const cx = try Ctx.cargar(db);
    return .{ .db = db, .cx = cx, .vocab = corrector.construirVocabulario(cx) };
}

pub const Salida = struct {
    texto: []const u8 = "",
    valida: bool = false,
    detalle: []const u8 = "",

    // Referencias consolidadas.
    lexico_ids: []const i64 = &.{},
    reglas_ids: []const i64 = &.{},

    // Referencias de la fase de generacion.
    lexico_generacion_ids: []const i64 = &.{},
    reglas_generacion_ids: []const i64 = &.{},

    // Referencias de la fase de validacion.
    lexico_validacion_ids: []const i64 = &.{},
    reglas_validacion_ids: []const i64 = &.{},

    // Indica si se llego a ejecutar el validador.
    validacion_ejecutada: bool = false,
};

pub const Resultado = struct {
    id: i64 = 0,
    revision: ?i64 = null,

    // Estados finales:
    // traducida | parcial | retenida | error
    estado: []const u8 = "retenida",

    motivo: []const u8 = "",
    corregido: []const u8 = "",
    arbol: []const u8 = "",
    tokens: []const lexer.Token = &.{},
    avisos: []const []const u8 = &.{},
    kethari: Salida = .{},
    ozh: Salida = .{},
};

fn tr(traza: bool, comptime f: []const u8, args: anytype) void {
    if (traza) u.print(f, args);
}

fn ids(l: []const i64) []const u8 {
    var p: u.List([]const u8) = .{};
    for (l) |x| p.add(u.fmt("{d}", .{x}));
    return std.mem.join(u.alloc(), ",", p.slice()) catch "";
}

/// Consolida dos conjuntos de referencias sin duplicados.
/// Conserva el orden de la primera consulta.
fn unirIds(
    primero: []const i64,
    segundo: []const i64,
) []const i64 {
    var resultado: u.List(i64) = .{};

    const conjuntos = [_][]const i64{
        primero,
        segundo,
    };

    for (conjuntos) |conjunto| {
        for (conjunto) |id| {
            var existe = false;

            for (resultado.slice()) |actual| {
                if (actual == id) {
                    existe = true;
                    break;
                }
            }

            if (!existe) {
                resultado.add(id);
            }
        }
    }

    return resultado.slice();
}

/// Registra un fallo tecnico sin eliminar la pregunta original.
/// Debe ejecutarse fuera de la transaccion de procesamiento.
fn registrarError(
    db: *dbm.Db,
    pregunta_id: i64,
    revision: ?i64,
    causa: anyerror,
    traza: bool,
) !Resultado {
    if (!db.enAutocommit()) {
        return error.TransaccionActiva;
    }
    const motivo = u.fmt(
        "Error tecnico durante el procesamiento: {s}",
        .{@errorName(causa)},
    );

    try db.run(
        "UPDATE preguntas SET estado='error', motivo=? " ++
            "WHERE id=? AND estado='procesando'",
        .{
            motivo,
            pregunta_id,
        },
    );

    if (db.changes() != 1) {
        return error.EstadoPreguntaInconsistente;
    }

    tr(
        traza,
        "[procesamiento] {s}\n",
        .{motivo},
    );

    return .{
        .id = pregunta_id,
        .revision = revision,
        .estado = "error",
        .motivo = motivo,
    };
}

/// Registra la pregunta antes de iniciar el procesamiento.
/// El registro original permanece aunque el procesamiento falle.
pub fn traducir(
    s: *Sistema,
    original: []const u8,
    traza: bool,
) !Resultado {
    const db = s.db;
    const revision = s.cx.revision;

    // El registro inicial debe confirmarse de manera
    // independiente del procesamiento posterior.
    if (!db.enAutocommit()) {
        return error.TransaccionActiva;
    }

    try db.run(
        "INSERT INTO preguntas(" ++
            "fecha,original,estado,revision_id) " ++
            "VALUES(" ++
            "strftime('%Y-%m-%d %H:%M:%f','now')," ++
            "?,'procesando',?)",
        .{
            original,
            revision,
        },
    );

    if (db.changes() != 1) {
        return error.RegistroPreguntaInconsistente;
    }

    const pregunta_id = db.lastId();

    tr(
        traza,
        "\n== Pregunta #{d}: {s}\n",
        .{
            pregunta_id,
            original,
        },
    );

    return procesarTransaccion(
        s,
        pregunta_id,
        revision,
        original,
        traza,
    ) catch |causa| {
        // No registrar un resultado definitivo mientras
        // exista una transaccion de procesamiento activa.
        try db.revertirTransaccion();

        return registrarError(
            db,
            pregunta_id,
            revision,
            causa,
            traza,
        );
    };
}

/// Ejecuta el procesamiento dentro de una transaccion.
/// Las correcciones, traducciones y el estado final se
/// confirman conjuntamente.
fn procesarTransaccion(
    s: *Sistema,
    pregunta_id: i64,
    revision: ?i64,
    original: []const u8,
    traza: bool,
) !Resultado {
    const db = s.db;

    try db.exec("BEGIN IMMEDIATE");

    errdefer {
        db.revertirTransaccion() catch |causa| {
            std.debug.print(
                "No se pudo revertir el procesamiento: {s}\n",
                .{@errorName(causa)},
            );
        };
    }

    const res = try procesar(
        s,
        pregunta_id,
        revision,
        original,
        traza,
    );

    try db.exec("COMMIT");

    return res;
}

/// Ejecuta las ocho fases del traductor.
/// El llamador controla la transaccion de persistencia.
fn procesar(
    s: *Sistema,
    pregunta_id: i64,
    revision: ?i64,
    original: []const u8,
    traza: bool,
) !Resultado {
    const db = s.db;
    const cx = s.cx;

    var res = Resultado{
        .id = pregunta_id,
        .revision = revision,
    };

    if (cx.lex.len == 0) {
        res.motivo =
            "la base de datos está vacía: " ++
            "ejecute primero axios cargar datos/manual_v0.7.txt";

        try db.run(
            "UPDATE preguntas SET estado='retenida', motivo=? " ++
                "WHERE id=? AND estado='procesando'",
            .{
                res.motivo,
                res.id,
            },
        );

        if (db.changes() != 1) {
            return error.EstadoPreguntaInconsistente;
        }

        return res;
    }

    // ---- 1. normalizador
    const n1 = norm.normalizar(cx, original);
    const toks1 = lexer.analizar(n1);
    res.tokens = toks1;
    tr(traza, "[1 normalizador] \"{s}\"{s}\n", .{ n1.texto, if (n1.pregunta) "  (traía signo de pregunta)" else "" });
    // ---- 2. analizador léxico (AFD)
    tr(traza, "[2 léxico] ", .{});
    for (toks1) |t| tr(traza, "{s}:'{s}'@{d} ", .{ @tagName(t.clase), t.lexema, t.orig });
    tr(traza, "\n", .{});
    // ---- 3. corrector
    const corr = corrector.corregir(
        cx,
        &s.vocab,
        n1,
        toks1,
    );

    const n =
        if (corr.cambios.len > 0)
            norm.numerosEnLetras(
                cx,
                corr.normalizado,
            )
        else
            n1;

    const toks =
        if (corr.cambios.len > 0)
            lexer.analizar(n)
        else
            toks1;

    res.tokens = toks;

    if (!corr.configuracion_valida) {
        tr(
            traza,
            "[3 corrector] aviso: {s}\n",
            .{corr.motivo_configuracion},
        );
    }
    if (corr.cambios.len == 0) {
        tr(traza, "[3 corrector] sin cambios\n", .{});
    } else for (corr.cambios) |c| {
        tr(traza, "[3 corrector] '{s}' -> '{s}' (distancia {d})\n", .{ c.original, c.corregida, c.dist });

        try db.run(
            "INSERT INTO correcciones(pregunta_id,original,corregida,distancia) VALUES(?,?,?,?)",
            .{ res.id, c.original, c.corregida, c.dist },
        );

        if (db.changes() != 1) {
            return error.RegistroCorreccionInconsistente;
        }
    }
    for (corr.dudosas) |d| tr(traza, "[3 corrector] no se corrige: {s}\n", .{d});
    res.corregido = n.texto;

    var hay_mayus = false;
    for (toks) |t| {
        if (t.mayus) hay_mayus = true;
    }

    // ---- 4/5. morfología verbal + análisis sintáctico
    const tk = parser.clasificar(cx, toks);
    if (traza) for (tk) |t| {
        if (t.verbos.len > 0) {
            tr(traza, "[4 morfología] '{s}':", .{t.lexema});
            for (t.verbos) |v| {
                tr(
                    traza,
                    " [lema={s}, raiz={s}, tiempo={s}, persona={d}, numero={s}]",
                    .{
                        v.lema,
                        v.raiz,
                        @tagName(v.tiempo),
                        v.persona,
                        if (v.plural) "plural" else "singular",
                    },
                );
            }
            tr(traza, "\n", .{});
        }
    };
    const pr = parser.parsear(cx, tk, n.pregunta, hay_mayus);
    const r = switch (pr) {
        .err => |m| {
            res.motivo = m;

            tr(
                traza,
                "[5 sintaxis] ERROR: {s}\n",
                .{m},
            );

            try db.run(
                "UPDATE preguntas SET " ++
                    "normalizado=?, corregido=?, " ++
                    "estado='retenida', motivo=? " ++
                    "WHERE id=? AND estado='procesando'",
                .{
                    n1.texto,
                    n.texto,
                    m,
                    res.id,
                },
            );

            if (db.changes() != 1) {
                return error.EstadoPreguntaInconsistente;
            }

            return res;
        },
        .ok => |x| x,
    };
    res.avisos = r.avisos;
    res.arbol = ir.arbol(r);
    tr(traza, "[5 sintaxis] ok\n[6 IR] {s}\n", .{res.arbol});
    for (r.avisos) |a| tr(traza, "      aviso: {s}\n", .{a});

    // ---- 7/8. generadores + validador
    var buenas: u8 = 0;
    var motivos: u.List([]const u8) = .{};

    const lenguas = [_][]const u8{
        "kethari",
        "ozh",
    };

    for (lenguas) |len| {
        var sal = Salida{};

        // -----------------------------------------
        // Fase 7: generacion.
        // -----------------------------------------
        cx.iniciarRegistroLexico();
        cx.iniciarRegistroReglas();

        defer cx.finalizarRegistroLexico();
        defer cx.finalizarRegistroReglas();

        const g = gen.generar(cx, len, r);

        sal.lexico_generacion_ids = try u.alloc().dupe(
            i64,
            cx.usados.slice(),
        );

        sal.reglas_generacion_ids = try u.alloc().dupe(
            i64,
            cx.usadas_reglas.slice(),
        );

        cx.finalizarRegistroLexico();
        cx.finalizarRegistroReglas();

        if (!g.ok) {
            // No se ejecuta el validador cuando
            // la generacion no puede completarse.
            sal.detalle = u.fmt(
                "no se pudo generar: {s}",
                .{g.motivo},
            );

            tr(
                traza,
                "[7 generador {s}] {s}\n",
                .{ len, sal.detalle },
            );
        } else {
            sal.texto = g.texto;

            // -------------------------------------
            // Fase 8: validacion independiente.
            // -------------------------------------
            cx.iniciarRegistroLexico();
            cx.iniciarRegistroReglas();

            sal.validacion_ejecutada = true;

            const v = valid.validar(
                cx,
                len,
                g.texto,
                r,
            );

            sal.lexico_validacion_ids = try u.alloc().dupe(
                i64,
                cx.usados.slice(),
            );

            sal.reglas_validacion_ids = try u.alloc().dupe(
                i64,
                cx.usadas_reglas.slice(),
            );

            cx.finalizarRegistroLexico();
            cx.finalizarRegistroReglas();

            sal.valida = v.ok;

            sal.detalle = if (v.ok)
                u.fmt(
                    "releído como: {s}{s}",
                    .{
                        v.glosa,
                        if (v.ambigua)
                            "  [estructura ambigua: ver bitácora D-06]"
                        else
                            "",
                    },
                )
            else
                u.fmt(
                    "NO aprobada: {s}",
                    .{v.motivo},
                );

            tr(
                traza,
                "[7 generador {s}] {s}\n" ++
                    "[8 validador {s}] {s}\n",
                .{
                    len,
                    g.texto,
                    len,
                    sal.detalle,
                },
            );
        }

        // -----------------------------------------
        // Consolidacion de referencias por lengua.
        // -----------------------------------------
        sal.lexico_ids = unirIds(
            sal.lexico_generacion_ids,
            sal.lexico_validacion_ids,
        );

        sal.reglas_ids = unirIds(
            sal.reglas_generacion_ids,
            sal.reglas_validacion_ids,
        );

        if (sal.valida) {
            buenas += 1;
        } else {
            motivos.add(
                u.fmt(
                    "{s}: {s}",
                    .{ len, sal.detalle },
                ),
            );
        }

        if (u.eq(len, "kethari")) {
            res.kethari = sal;
        } else {
            res.ozh = sal;
        }
    }
    res.estado = if (buenas == 2)
        "traducida"
    else if (buenas == 1)
        "parcial"
    else
        "retenida";

    res.motivo = u.unir(motivos.slice());

    for (lenguas) |len| {
        const sal = if (u.eq(len, "kethari"))
            res.kethari
        else
            res.ozh;

        try db.run(
            "INSERT INTO traducciones(" ++
                "pregunta_id,lengua,texto,valida," ++
                "detalle,lexico_ids,reglas_ids," ++
                "lexico_generacion_ids," ++
                "reglas_generacion_ids," ++
                "lexico_validacion_ids," ++
                "reglas_validacion_ids," ++
                "validacion_ejecutada," ++
                "trazabilidad_version" ++
                ") VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)",
            .{
                res.id,
                len,
                sal.texto,

                @as(
                    i64,
                    if (sal.valida) 1 else 0,
                ),

                sal.detalle,

                // Referencias consolidadas.
                ids(sal.lexico_ids),
                ids(sal.reglas_ids),

                // Referencias de generacion.
                ids(sal.lexico_generacion_ids),
                ids(sal.reglas_generacion_ids),

                // Referencias de validacion.
                ids(sal.lexico_validacion_ids),
                ids(sal.reglas_validacion_ids),

                // Estado de ejecucion del validador.
                @as(
                    i64,
                    if (sal.validacion_ejecutada) 1 else 0,
                ),

                // Formato de trazabilidad detallada.
                @as(i64, 1),
            },
        );

        if (db.changes() != 1) {
            return error.RegistroTraduccionInconsistente;
        }
    }

    // El estado final se establece despues de almacenar
    // las traducciones de ambas lenguas.
    try db.run(
        "UPDATE preguntas SET " ++
            "normalizado=?, corregido=?, estado=?, " ++
            "motivo=?, arbol=? " ++
            "WHERE id=? AND estado='procesando'",
        .{
            n1.texto,
            n.texto,
            res.estado,
            res.motivo,
            res.arbol,
            res.id,
        },
    );

    if (db.changes() != 1) {
        return error.EstadoPreguntaInconsistente;
    }

    // Una pregunta traducida debe tener ambas
    // traducciones completas y aprobadas.
    if (u.eq(res.estado, "traducida")) {
        if (!try db.transmisionAutorizada(res.id)) {
            return error.TransmisionInconsistente;
        }
    }

    return res;
}
