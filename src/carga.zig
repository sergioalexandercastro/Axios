//! Carga de archivos (manual, correcciones y señales) a la base de datos, sin recompilar.
//! Formato: una directiva por línea, campos separados por '|'. Ver datos/manual_v0.7.txt.
//! Léxico y reglas son versionados: cambiar una fila cierra la anterior (hasta) y abre otra (desde).
const std = @import("std");
const u = @import("util.zig");
const dbm = @import("db.zig");
const norm = @import("norm.zig");
const ctxm = @import("ctx.zig");
const valid = @import("valid.zig");

pub const Stats = struct {
    nuevas: u32 = 0,
    corregidas: u32 = 0,
    iguales: u32 = 0,
    errores: u32 = 0,
    senales: u32 = 0,
    evidencias: u32 = 0,
    revision: ?i64 = null,
};
fn campo(f: []const []const u8, i: usize) []const u8 {
    return if (i < f.len) u.trim(f[i]) else "";
}

fn entero(s: []const u8) ?i64 {
    return std.fmt.parseInt(i64, s, 10) catch null;
}

fn unoDe(valor: []const u8, opciones: []const []const u8) bool {
    for (opciones) |opcion| if (u.eq(valor, opcion)) return true;
    return false;
}

fn rango(valor: []const u8, min: i64, max: i64) bool {
    const numero = entero(valor) orelse return false;
    return numero >= min and numero <= max;
}

fn validar(f: []const []const u8) ?[]const u8 {
    const d = campo(f, 0);
    if (u.eq(d, "LEX")) {
        if (f.len == 6 and unoDe(campo(f, 1), &.{ "pron", "noun", "verb", "interr" }) and
            campo(f, 2).len > 0 and (campo(f, 3).len > 0 or campo(f, 4).len > 0)) return null;
        return "se espera LEX|clase|español|kethari|ozh|sentido";
    }
    if (u.eq(d, "CORRECCION")) {
        if (f.len == 5 and unoDe(campo(f, 1), &.{ "kethari", "ozh" }) and
            campo(f, 2).len > 0 and campo(f, 3).len > 0 and campo(f, 4).len > 0 and
            !u.eq(norm.plano(campo(f, 3)), norm.plano(campo(f, 4)))) return null;
        return "se espera CORRECCION|lengua|palabra|anterior|nuevo con significados distintos";
    }
    if (u.eq(d, "REGLA")) {
        if (f.len != 4 or
            !unoDe(
                campo(f, 1),
                &.{ "kethari", "ozh", "es" },
            ) or
            campo(f, 2).len == 0 or
            campo(f, 3).len == 0)
        {
            return "se espera REGLA|lengua|clave|valor";
        }

        const lengua = campo(f, 1);
        const clave = campo(f, 2);
        const valor = campo(f, 3);

        if (u.eq(lengua, "es")) {
            if (std.mem.startsWith(
                u8,
                clave,
                "concordancia.",
            )) {
                if (valor.len != 2 or
                    valor[0] < '1' or
                    valor[0] > '3' or
                    (valor[1] != 's' and
                        valor[1] != 'p'))
                {
                    return "concordancia invalida: se espera persona 1-3 y numero s/p";
                }
            }

            if (u.eq(
                clave,
                "perifrasis.tiempo_auxiliar",
            )) {
                if (!unoDe(
                    valor,
                    &.{
                        "presente",
                        "pasado",
                        "futuro",
                    },
                )) {
                    return "tiempo auxiliar invalido";
                }
            }
        }

        return null;
    }
    if (u.eq(d, "FUN")) {
        if (f.len == 4 and campo(f, 1).len > 0 and
            unoDe(campo(f, 2), &.{ "art", "prep", "neg", "conj", "clit", "poss", "adv", "detneg" }) and
            (!u.eq(campo(f, 2), "adv") or unoDe(campo(f, 3), &.{ "pasado", "futuro" }))) return null;
        return "se espera FUN|palabra|categoría|valor";
    }
    if (u.eq(d, "FIN") or u.eq(d, "IRR")) {
        if (f.len == 7 and campo(f, 1).len > 0 and
            (campo(f, 2).len > 0 or (u.eq(d, "FIN") and u.eq(campo(f, 3), "fut"))) and
            unoDe(campo(f, 3), &.{ "pres", "pret", "fut" }) and rango(campo(f, 4), 1, 3) and
            unoDe(campo(f, 5), &.{ "s", "p" }) and rango(campo(f, 6), 0, 1)) return null;
        return "forma verbal inválida: revise tiempo, persona (1–3), número y acento (0–1)";
    }
    if (u.eq(d, "PLURAL")) {
        if (f.len == 4 and campo(f, 1).len > 0) return null;
        return "se espera PLURAL|fin|quita|añade";
    }
    if (u.eq(d, "NUM")) {
        if (f.len == 4 and unoDe(campo(f, 1), &.{ "kethari", "ozh", "es" }) and
            rango(campo(f, 2), 0, std.math.maxInt(u32)) and campo(f, 3).len > 0) return null;
        return "se espera NUM|lengua|entero no negativo|palabra";
    }
    if (u.eq(d, "SENAL") or (d.len > 0 and std.ascii.isDigit(d[0]))) {
        const o: usize = if (u.eq(d, "SENAL")) 1 else 0;
        const voz = campo(f, o + 1);
        if (f.len == o + 4 and rango(campo(f, o), 1, std.math.maxInt(i64)) and
            unoDe(voz, &.{ "kethari", "ozh", "desconocida" }) and
            (u.eq(voz, "desconocida") or campo(f, o + 2).len > 0) and campo(f, o + 3).len > 0) return null;
        return "se espera una señal con día positivo, voz, transcripción y salida";
    }
    return "directiva desconocida";
}

const Formato = enum { directivas, lexico_csv, senales_csv };

// Los CSV de Axios tienen cuatro columnas y un registro por línea.
fn camposCsv(linea: []const u8) ?[4][]const u8 {
    var campos: [4][]const u8 = undefined;
    var resto = linea;
    for (&campos, 0..) |*destino, i| {
        resto = std.mem.trimLeft(u8, resto, " \t");
        if (std.mem.startsWith(u8, resto, "\"")) {
            var campo_csv: u.List(u8) = .{};
            var p: usize = 1;
            while (p < resto.len) : (p += 1) {
                const ch = resto[p];
                if (ch != '"') {
                    campo_csv.add(ch);
                } else if (p + 1 < resto.len and resto[p + 1] == '"') {
                    campo_csv.add('"');
                    p += 1;
                } else break;
            }
            if (p == resto.len) return null;
            destino.* = u.trim(campo_csv.slice());
            resto = std.mem.trimLeft(u8, resto[p + 1 ..], " \t");
        } else {
            const end = std.mem.indexOfScalar(u8, resto, ',') orelse resto.len;
            destino.* = u.trim(resto[0..end]);
            if (std.mem.indexOfScalar(u8, destino.*, '"') != null) return null;
            resto = resto[end..];
        }
        if (i == campos.len - 1) return if (resto.len == 0) campos else null;
        if (resto.len == 0 or resto[0] != ',') return null;
        resto = resto[1..];
    }
    unreachable;
}

fn guardarNumero(
    db: *dbm.Db,
    lengua: []const u8,
    valor: i64,
    palabra: []const u8,
    st: *Stats,
) !void {
    const termino = if (u.eq(lengua, "es"))
        norm.plano(palabra)
    else
        palabra;

    // No reactivar valores de revisiones anteriores.
    {
        var q = try db.prep(
            "SELECT 1 FROM numeros_revision " ++
                "WHERE lengua=? AND palabra=? " ++
                "AND valor=? LIMIT 1",
        );
        defer q.done();

        try q.bind(.{
            lengua,
            termino,
            valor,
        });

        if (try q.step()) {
            st.iguales += 1;
            return;
        }
    }

    try db.run(
        "INSERT INTO numeros(lengua,valor,palabra) " ++
            "VALUES(?,?,?) " ++
            "ON CONFLICT(lengua,palabra) " ++
            "DO UPDATE SET valor=excluded.valor " ++
            "WHERE valor<>excluded.valor",
        .{
            lengua,
            valor,
            termino,
        },
    );

    if (db.changes() > 0)
        st.nuevas += 1
    else
        st.iguales += 1;
}

fn guardarFuncional(
    db: *dbm.Db,
    palabra: []const u8,
    categoria: []const u8,
    valor: []const u8,
    st: *Stats,
) !void {
    const termino = norm.plano(palabra);
    const contenido = norm.plano(valor);

    // No reactivar valores funcionales históricos.
    {
        var q = try db.prep(
            "SELECT 1 FROM funcional_revision " ++
                "WHERE palabra=? AND categoria=? " ++
                "AND valor=? LIMIT 1",
        );
        defer q.done();

        try q.bind(.{
            termino,
            categoria,
            contenido,
        });

        if (try q.step()) {
            st.iguales += 1;
            return;
        }
    }

    try db.run(
        "INSERT INTO es_funcional(" ++
            "palabra,categoria,valor) VALUES(?,?,?) " ++
            "ON CONFLICT(palabra,categoria) " ++
            "DO UPDATE SET valor=excluded.valor " ++
            "WHERE valor<>excluded.valor",
        .{
            termino,
            categoria,
            contenido,
        },
    );

    if (db.changes() > 0)
        st.nuevas += 1
    else
        st.iguales += 1;
}

fn guardarSenal(
    db: *dbm.Db,
    dia: i64,
    voz: []const u8,
    transcripcion: []const u8,
    salida: []const u8,
    ruta: []const u8,
    st: *Stats,
) !void {
    const revision = st.revision orelse
        return error.RevisionNoDisponible;

    const fecha = (try db.fechaRevision(revision)) orelse
        return error.RevisionNoDisponible;

    try db.run(
        "INSERT INTO senales(" ++
            "dia,voz,transcripcion,salida," ++
            "origen,cargada,revision_id) " ++
            "VALUES(?,?,?,?,?,?,?) " ++
            "ON CONFLICT(dia,voz,transcripcion) " ++
            "DO NOTHING",
        .{
            dia,
            voz,
            transcripcion,
            salida,
            ruta,
            fecha,
            revision,
        },
    );

    if (db.changes() > 0) {
        st.senales += 1;
    } else {
        st.iguales += 1;
    }
}

fn cargarCsv(
    db: *dbm.Db,
    formato: Formato,
    linea: []const u8,
    ruta: []const u8,
    st: *Stats,
    n: u32,
) !bool {
    const f = camposCsv(linea) orelse return false;
    if (formato == .senales_csv) {
        const voz = try std.ascii.allocLowerString(u.alloc(), f[1]);
        const campos: []const []const u8 = &.{ "SENAL", f[0], voz, f[2], f[3] };
        if (validar(campos) != null) return false;
        try guardarSenal(db, entero(f[0]).?, voz, f[2], f[3], ruta, st);
        return true;
    }

    const cat = norm.plano(f[1]);
    if (f[0].len == 0 or (f[2].len == 0 and f[3].len == 0)) return false;
    if (u.eq(cat, "numero")) {
        if (!rango(f[0], 0, std.math.maxInt(u32))) return false;
        if (f[2].len > 0) try guardarNumero(db, "kethari", entero(f[0]).?, f[2], st);
        if (f[3].len > 0) try guardarNumero(db, "ozh", entero(f[0]).?, f[3], st);
        return true;
    }
    const clase: []const u8 = if (u.eq(cat, "pronombre")) "pron" else if (u.eq(cat, "sustantivo")) "noun" else if (u.eq(cat, "verbo")) "verb" else if (u.eq(cat, "interrogativo")) "interr" else return false;
    const lema = norm.plano(f[0]);
    // El manual en Zig distingue estos sentidos; el CSV de Dart agrupa las dos formas.
    if (u.eq(lema, "nosotros") and
        u.eq(f[2], "anul|anir"))
    {
        try lex(
            db,
            &.{
                "LEX",
                clase,
                lema,
                "anul",
                f[3],
                "incl",
            },
            ruta,
            st,
            n,
        );

        try lex(
            db,
            &.{
                "LEX",
                clase,
                lema,
                "anir",
                f[3],
                "excl",
            },
            ruta,
            st,
            n,
        );
    } else {
        if (std.mem.indexOfScalar(
            u8,
            f[2],
            '|',
        ) != null or
            std.mem.indexOfScalar(
                u8,
                f[3],
                '|',
            ) != null)
        {
            return false;
        }

        const sentido = if (u.eq(lema, "tierra") and
            u.eq(clase, "noun"))
            "suelo"
        else
            "";

        try lex(
            db,
            &.{
                "LEX",
                clase,
                lema,
                f[2],
                f[3],
                sentido,
            },
            ruta,
            st,
            n,
        );
    }
    return true;
}

pub fn cargarArchivo(db: *dbm.Db, ruta: []const u8) !Stats {
    const texto = try u.lee(ruta);
    var st = Stats{};
    var lineas = std.mem.splitScalar(u8, texto, '\n');
    var n: u32 = 0;
    var formato: ?Formato = null;
    try db.migrarVersionamiento();

    try db.exec("BEGIN IMMEDIATE");
    errdefer db.exec("ROLLBACK") catch {};

    st.revision = try db.crearRevision(
        ruta,
        "carga",
    );
    while (lineas.next()) |linea_cruda| {
        n += 1;
        const limpia = if (n == 1 and std.mem.startsWith(u8, linea_cruda, "\xEF\xBB\xBF")) linea_cruda[3..] else linea_cruda;
        const linea = u.trim(limpia);
        if (linea.len == 0 or linea[0] == '#') continue;
        if (formato == null) {
            formato = .directivas;
            if (camposCsv(linea)) |cabecera| {
                if (u.eq(cabecera[0], "lema_es") and u.eq(cabecera[1], "categoria") and u.eq(cabecera[2], "kethari") and u.eq(cabecera[3], "ozh")) {
                    formato = .lexico_csv;
                    continue;
                }
                if (u.eq(cabecera[0], "dia") and u.eq(cabecera[1], "voz") and u.eq(cabecera[2], "transcripcion") and u.eq(cabecera[3], "salida")) {
                    formato = .senales_csv;
                    continue;
                }
            }
        }
        if (formato.? != .directivas) {
            if (!try cargarCsv(
                db,
                formato.?,
                linea,
                ruta,
                &st,
                n,
            )) {
                std.debug.print("  línea {d}: fila CSV inválida\n", .{n});
                st.errores += 1;
            }
            continue;
        }
        var fl: u.List([]const u8) = .{};
        var it = std.mem.splitScalar(u8, linea, '|');
        while (it.next()) |x| fl.add(x);
        const f = fl.slice();
        const d = campo(f, 0);
        if (validar(f)) |motivo| {
            std.debug.print("  línea {d} ({s}): {s}\n", .{ n, d, motivo });
            st.errores += 1;
            continue;
        }
        if (u.eq(d, "LEX")) {
            try lex(db, f, ruta, &st, n);
        } else if (u.eq(d, "CORRECCION")) {
            try correccion(db, f, ruta, &st, n);
        } else if (u.eq(d, "REGLA")) {
            try regla(db, f, ruta, &st);
        } else if (u.eq(d, "FUN")) {
            try guardarFuncional(
                db,
                campo(f, 1),
                campo(f, 2),
                campo(f, 3),
                &st,
            );
        } else if (u.eq(d, "FIN") or u.eq(d, "IRR")) {
            try db.run("INSERT OR IGNORE INTO morfologia(tipo,forma,lema,tiempo,persona,numero,acento) VALUES(?,?,?,?,?,?,?)", .{
                if (u.eq(d, "FIN")) "fin" else "irr", campo(f, 1), campo(f, 2), campo(f, 3), entero(campo(f, 4)).?, campo(f, 5), entero(campo(f, 6)).?,
            });
            if (db.changes() > 0) st.nuevas += 1 else st.iguales += 1;
        } else if (u.eq(d, "PLURAL")) {
            const a = campo(f, 1);
            const b = campo(f, 2);
            const c = campo(f, 3);
            try db.run("INSERT INTO plural_es(fin,quita,anade) SELECT ?,?,? WHERE NOT EXISTS (SELECT 1 FROM plural_es WHERE fin=? AND quita=? AND anade=?)", .{ a, b, c, a, b, c });
            if (db.changes() > 0) st.nuevas += 1 else st.iguales += 1;
        } else if (u.eq(d, "NUM")) {
            try guardarNumero(db, campo(f, 1), entero(campo(f, 2)).?, campo(f, 3), &st);
        } else if (u.eq(d, "SENAL") or (d.len > 0 and std.ascii.isDigit(d[0]))) {
            const o: usize = if (u.eq(d, "SENAL")) 1 else 0;
            try guardarSenal(db, entero(campo(f, o)).?, campo(f, o + 1), campo(f, o + 2), campo(f, o + 3), ruta, &st);
        } else {
            std.debug.print("  línea {d}: directiva desconocida '{s}' (ignorada)\n", .{ n, d });
            st.errores += 1;
        }
    }
    if (st.errores > 0) {
        try db.exec("ROLLBACK");

        return .{
            .errores = st.errores,
        };
    }

    // Una recarga sin cambios no debe crear una revisión.
    if (st.nuevas == 0 and
        st.corregidas == 0 and
        st.senales == 0 and
        st.evidencias == 0)
    {
        try db.exec("ROLLBACK");

        st.revision = null;

        return st;
    }

    const revision = st.revision orelse
        return error.RevisionNoDisponible;

    // Consolidar los estados intermedios de la carga.
    try consolidarRevision(db, revision);

    // Asociar las senales con el conocimiento definitivo.
    try registrarEvidenciasSenales(db, &st);

    // Conservar el estado auxiliar definitivo.
    try db.guardarInstantanea(revision);

    try db.exec("COMMIT");

    return st;
}

/// Elimina estados intermedios que nunca estuvieron
/// vigentes en una revision confirmada.
fn consolidarRevision(
    db: *dbm.Db,
    revision: i64,
) !void {
    // Eliminar primero las evidencias asociadas
    // a versiones intermedias no confirmadas.
    try db.run(
        "DELETE FROM evidencias_lexicas " ++
            "WHERE lexico_id IN (" ++
            "SELECT id FROM lexico " ++
            "WHERE revision_desde=? " ++
            "AND revision_hasta=?)",
        .{
            revision,
            revision,
        },
    );

    // Consolidar las versiones lexicas.
    try db.run(
        "DELETE FROM lexico " ++
            "WHERE revision_desde=? " ++
            "AND revision_hasta=?",
        .{
            revision,
            revision,
        },
    );

    // Consolidar las versiones de reglas.
    try db.run(
        "DELETE FROM reglas " ++
            "WHERE revision_desde=? " ++
            "AND revision_hasta=?",
        .{
            revision,
            revision,
        },
    );
}

/// Registra una evidencia asociada a una version
/// concreta del conocimiento lexico.
fn registrarEvidencia(
    db: *dbm.Db,
    lexico_id: i64,
    senal_id: ?i64,
    lengua: []const u8,
    tipo: []const u8,
    certeza: []const u8,
    palabra: []const u8,
    significado: []const u8,
    origen: []const u8,
    linea: ?i64,
    detalle: []const u8,
    st: *Stats,
) !void {
    if (palabra.len == 0 or significado.len == 0)
        return;

    const revision = st.revision orelse
        return error.RevisionNoDisponible;

    try db.run(
        "INSERT INTO evidencias_lexicas(" ++
            "lexico_id,senal_id,revision_id," ++
            "lengua,tipo,certeza,palabra," ++
            "significado,origen,linea,detalle) " ++
            "VALUES(?,?,?,?,?,?,?,?,?,?,?) " ++
            "ON CONFLICT DO NOTHING",
        .{
            lexico_id,
            senal_id,
            revision,
            lengua,
            tipo,
            certeza,
            palabra,
            significado,
            origen,
            linea,
            detalle,
        },
    );

    if (db.changes() > 0) {
        st.evidencias += 1;
    }
}

/// Registra las asociaciones lexicas de las senales
/// incorporadas en la revision actual.
fn registrarEvidenciasSenales(
    db: *dbm.Db,
    st: *Stats,
) !void {
    if (st.senales == 0) return;

    const revision = st.revision orelse
        return error.RevisionNoDisponible;

    const cx = try ctxm.Ctx.cargarEnTransaccion(db);

    var q = try db.prep(
        "SELECT id,voz,transcripcion,origen " ++
            "FROM senales " ++
            "WHERE revision_id=? " ++
            "ORDER BY id",
    );

    defer q.done();

    try q.bind(.{revision});

    while (try q.step()) {
        const senal_id = q.int(0);
        const lengua = q.txt(1);
        const texto = q.txt(2);
        const origen = q.txt(3);

        // Una senal desconocida no permite
        // establecer asociaciones lexicas.
        if (u.eq(lengua, "desconocida") or
            texto.len == 0)
        {
            continue;
        }

        const analisis = valid.analizarEvidenciasSenal(
            cx,
            lengua,
            texto,
        );

        // Conservar la senal aunque el conocimiento
        // actual no permita interpretarla.
        if (!analisis.ok) continue;

        for (analisis.referencias) |ref| {
            const detalle = u.fmt(
                "Forma observada: {s}; " ++
                    "raiz reconocida: {s}; " ++
                    "sentido: {s}; " ++
                    "multiples candidatos lexicos: {s}; " ++
                    "multiples lecturas sintacticas: {s}. " ++
                    "Asociacion obtenida mediante " ++
                    "analisis linguistico.",
                .{
                    ref.forma,
                    ref.palabra,
                    ref.sentido,
                    if (ref.ambigua) "si" else "no",
                    if (analisis.ambiguedad_sintactica)
                        "si"
                    else
                        "no",
                },
            );

            try registrarEvidencia(
                db,
                ref.lexico_id,
                senal_id,
                lengua,
                "senal",
                if (ref.ambigua)
                    "ambigua"
                else
                    "no_verificada",
                ref.palabra,
                ref.significado,
                origen,
                null,
                detalle,
                st,
            );
        }
    }
}

/// Registra las equivalencias declaradas
/// explicitamente en una entrada del manual.
fn registrarEvidenciasManual(
    db: *dbm.Db,
    lexico_id: i64,
    es: []const u8,
    sentido: []const u8,
    keth: []const u8,
    ozh: []const u8,
    ruta: []const u8,
    n: u32,
    st: *Stats,
) !void {
    const detalle = if (sentido.len > 0)
        u.fmt(
            "Equivalencia declarada; sentido: {s}",
            .{sentido},
        )
    else
        "Equivalencia declarada en el lexico externo";

    if (keth.len > 0) {
        const ambigua =
            u.eq(es, "nosotros") and
            (u.eq(sentido, "incl") or
                u.eq(sentido, "excl"));

        try registrarEvidencia(
            db,
            lexico_id,
            null,
            "kethari",
            "manual",
            if (ambigua)
                "ambigua"
            else
                "confirmada",
            keth,
            es,
            ruta,
            @as(i64, n),
            detalle,
            st,
        );
    }

    if (ozh.len > 0) {
        try registrarEvidencia(
            db,
            lexico_id,
            null,
            "ozh",
            "manual",
            "confirmada",
            ozh,
            es,
            ruta,
            @as(i64, n),
            detalle,
            st,
        );
    }
}

fn lex(
    db: *dbm.Db,
    f: []const []const u8,
    ruta: []const u8,
    st: *Stats,
    n: u32,
) !void {
    const revision = st.revision orelse
        return error.RevisionNoDisponible;

    const fecha = (try db.fechaRevision(revision)) orelse
        return error.RevisionNoDisponible;

    const clase = campo(f, 1);
    const es = norm.plano(campo(f, 2));
    const keth = campo(f, 3);
    const ozh = campo(f, 4);
    const sentido = campo(f, 5);

    var viejo: ?i64 = null;
    var igual = false;

    {
        var q = try db.prep(
            "SELECT id,kethari,ozh FROM lexico " ++
                "WHERE es=? AND sentido=? AND clase=? " ++
                "AND hasta IS NULL",
        );
        defer q.done();

        try q.bind(.{
            es,
            sentido,
            clase,
        });

        if (try q.step()) {
            viejo = q.int(0);

            igual = u.eq(q.txt(1), keth) and
                u.eq(q.txt(2), ozh);
        }
    }

    // La entrada vigente ya contiene la equivalencia.
    // Registrar su evidencia si todavia no existe.
    if (igual) {
        try registrarEvidenciasManual(
            db,
            viejo.?,
            es,
            sentido,
            keth,
            ozh,
            ruta,
            n,
            st,
        );

        st.iguales += 1;
        return;
    }

    // Una equivalencia historica no debe reactivarse
    // por volver a cargar un manual anterior.
    var historica_id: ?i64 = null;

    {
        var historica = try db.prep(
            "SELECT id FROM lexico " ++
                "WHERE es=? AND sentido=? AND clase=? " ++
                "AND kethari=? AND ozh=? " ++
                "AND hasta IS NOT NULL " ++
                "ORDER BY id DESC LIMIT 1",
        );
        defer historica.done();

        try historica.bind(.{
            es,
            sentido,
            clase,
            keth,
            ozh,
        });

        if (try historica.step()) {
            historica_id = historica.int(0);
        }
    }

    if (historica_id) |id| {
        try registrarEvidenciasManual(
            db,
            id,
            es,
            sentido,
            keth,
            ozh,
            ruta,
            n,
            st,
        );

        st.iguales += 1;
        return;
    }

    // Cerrar la version vigente si existe.
    if (viejo) |id| {
        try db.run(
            "UPDATE lexico " ++
                "SET hasta=?,revision_hasta=? " ++
                "WHERE id=?",
            .{
                fecha,
                revision,
                id,
            },
        );

        st.corregidas += 1;
    } else {
        st.nuevas += 1;
    }

    // Crear la nueva version.
    try db.run(
        "INSERT INTO lexico(" ++
            "clase,es,sentido,kethari,ozh," ++
            "desde,hasta,origen," ++
            "revision_desde,revision_hasta) " ++
            "VALUES(?,?,?,?,?,?,NULL,?,?,NULL)",
        .{
            clase,
            es,
            sentido,
            keth,
            ozh,
            fecha,
            ruta,
            revision,
        },
    );

    const lexico_id = db.lastId();

    // Registrar las evidencias de la version creada.
    try registrarEvidenciasManual(
        db,
        lexico_id,
        es,
        sentido,
        keth,
        ozh,
        ruta,
        n,
        st,
    );
}

fn regla(
    db: *dbm.Db,
    f: []const []const u8,
    ruta: []const u8,
    st: *Stats,
) !void {
    const revision = st.revision orelse
        return error.RevisionNoDisponible;

    const fecha = (try db.fechaRevision(revision)) orelse
        return error.RevisionNoDisponible;

    const lengua = campo(f, 1);
    const clave = campo(f, 2);
    const valor = campo(f, 3);

    var q = try db.prep(
        "SELECT id,valor FROM reglas " ++
            "WHERE lengua=? AND clave=? " ++
            "AND hasta IS NULL",
    );

    try q.bind(.{ lengua, clave });

    var viejo: ?i64 = null;
    var igual = false;

    if (try q.step()) {
        viejo = q.int(0);
        igual = u.eq(q.txt(1), valor);
    }

    q.done();

    if (igual) {
        st.iguales += 1;
        return;
    }

    var historica = try db.prep(
        "SELECT 1 FROM reglas " ++
            "WHERE lengua=? AND clave=? " ++
            "AND valor=? AND hasta IS NOT NULL",
    );
    defer historica.done();

    try historica.bind(.{
        lengua,
        clave,
        valor,
    });

    if (try historica.step()) {
        st.iguales += 1;
        return;
    }

    if (viejo) |id| {
        try db.run(
            "UPDATE reglas " ++
                "SET hasta=?,revision_hasta=? " ++
                "WHERE id=?",
            .{ fecha, revision, id },
        );

        st.corregidas += 1;
    } else {
        st.nuevas += 1;
    }

    try db.run(
        "INSERT INTO reglas(" ++
            "lengua,clave,valor,desde,hasta," ++
            "origen,revision_desde,revision_hasta) " ++
            "VALUES(?,?,?,?,NULL,?,?,NULL)",
        .{
            lengua,
            clave,
            valor,
            fecha,
            ruta,
            revision,
        },
    );
}

/// Comprueba si una corrección semántica ya fue aplicada.
fn correccionRegistrada(
    db: *dbm.Db,
    lengua: []const u8,
    palabra: []const u8,
    anterior: []const u8,
    nuevo: []const u8,
) !bool {
    var q = try db.prep(
        "SELECT 1 FROM correcciones_lexicas " ++
            "WHERE lengua=? AND palabra=? " ++
            "AND anterior=? AND nuevo=?",
    );
    defer q.done();

    try q.bind(.{
        lengua,
        palabra,
        anterior,
        nuevo,
    });

    return try q.step();
}

/// Registra una correccion y su procedencia dentro
/// de la transaccion que modifica el conocimiento.
fn registrarCorreccion(
    db: *dbm.Db,
    lengua: []const u8,
    palabra: []const u8,
    anterior: []const u8,
    nuevo: []const u8,
    revision: i64,
    origen: []const u8,
    linea: u32,
) !void {
    try db.run(
        "INSERT INTO correcciones_lexicas(" ++
            "lengua,palabra,anterior,nuevo," ++
            "revision_id,origen,linea) " ++
            "VALUES(?,?,?,?,?,?,?)",
        .{
            lengua,
            palabra,
            anterior,
            nuevo,
            revision,
            origen,
            @as(i64, linea),
        },
    );
}

/// CORRECCION|lengua|palabra|significado anterior|significado nuevo
/// La palabra alienígena `palabra` ya no significa `anterior` en esa lengua, sino `nuevo`.
/// La entrada vigente se cierra (hasta) y se abren dos versiones: el significado anterior conserva solo la otra
/// lengua (si la tenía) y el significado nuevo recibe la palabra corregida. Lo que el manual no dice queda
/// vacío: el generador no inventa la palabra que falta (condición 3).
fn correccion(
    db: *dbm.Db,
    f: []const []const u8,
    ruta: []const u8,
    st: *Stats,
    n: u32,
) !void {
    const revision = st.revision orelse
        return error.RevisionNoDisponible;

    const fecha = (try db.fechaRevision(revision)) orelse
        return error.RevisionNoDisponible;

    const lengua = campo(f, 1);
    const palabra = campo(f, 2);
    const anterior = norm.plano(campo(f, 3));
    const nuevo = norm.plano(campo(f, 4));
    const keth = u.eq(lengua, "kethari");

    if ((!keth and !u.eq(lengua, "ozh")) or
        palabra.len == 0 or
        anterior.len == 0 or
        nuevo.len == 0)
    {
        std.debug.print(
            "  línea {d}: CORRECCION mal formada\n",
            .{n},
        );

        st.errores += 1;
        return;
    }

    // Una corrección histórica no debe volver a aplicarse,
    // aunque su significado nuevo ya no esté vigente.
    if (try correccionRegistrada(
        db,
        lengua,
        palabra,
        anterior,
        nuevo,
    )) {
        st.iguales += 1;
        return;
    }

    // Comprobar si la corrección ya fue aplicada.
    var q0 = try db.prep(
        if (keth)
            "SELECT id FROM lexico " ++
                "WHERE es=? AND kethari=? AND hasta IS NULL"
        else
            "SELECT id FROM lexico " ++
                "WHERE es=? AND ozh=? AND hasta IS NULL",
    );

    try q0.bind(.{ nuevo, palabra });

    const ya = try q0.step();

    q0.done();

    // Recuperar las versiones vigentes afectadas.
    var q = try db.prep(
        if (keth)
            "SELECT id,clase,sentido,kethari,ozh " ++
                "FROM lexico WHERE es=? AND kethari=? " ++
                "AND hasta IS NULL"
        else
            "SELECT id,clase,sentido,kethari,ozh " ++
                "FROM lexico WHERE es=? AND ozh=? " ++
                "AND hasta IS NULL",
    );

    try q.bind(.{ anterior, palabra });

    var ids: u.List(i64) = .{};
    var clases: u.List([]const u8) = .{};
    var sentidos: u.List([]const u8) = .{};
    var otras: u.List([]const u8) = .{};

    while (try q.step()) {
        ids.add(q.int(0));
        clases.add(u.dup(q.txt(1)));
        sentidos.add(u.dup(q.txt(2)));

        otras.add(
            u.dup(
                if (keth) q.txt(4) else q.txt(3),
            ),
        );
    }

    q.done();

    if (ids.slice().len == 0) {
        if (ya) {
            st.iguales += 1;
            return;
        }

        std.debug.print(
            "  línea {d}: CORRECCION: no hay una entrada vigente '{s}' = {s} en {s}; no se aplicó\n",
            .{ n, anterior, palabra, lengua },
        );

        st.errores += 1;
        return;
    }

    for (ids.slice(), 0..) |id, i| {
        // Cerrar la versión anterior.
        try db.run(
            "UPDATE lexico " ++
                "SET hasta=?,revision_hasta=? " ++
                "WHERE id=?",
            .{ fecha, revision, id },
        );

        const clase = clases.slice()[i];
        const otra = otras.slice()[i];
        var q_clase = try db.prep(
            if (keth)
                "SELECT id FROM lexico " ++
                    "WHERE es=? AND kethari=? " ++
                    "AND clase=? AND hasta IS NULL"
            else
                "SELECT id FROM lexico " ++
                    "WHERE es=? AND ozh=? " ++
                    "AND clase=? AND hasta IS NULL",
        );

        try q_clase.bind(.{
            nuevo,
            palabra,
            clase,
        });

        const ya_clase = try q_clase.step();

        q_clase.done();

        if (otra.len > 0) {
            // Conservar el significado anterior
            // exclusivamente en la otra lengua.
            try db.run(
                "INSERT INTO lexico(" ++
                    "clase,es,sentido,kethari,ozh," ++
                    "desde,hasta,origen," ++
                    "revision_desde,revision_hasta) " ++
                    "VALUES(?,?,?,?,?,?,NULL,?,?,NULL)",
                .{
                    clase,
                    anterior,
                    sentidos.slice()[i],
                    if (keth) "" else otra,
                    if (keth) otra else "",
                    fecha,
                    ruta,
                    revision,
                },
            );

            const heredado_id = db.lastId();

            const detalle = u.fmt(
                "Significado '{s}' conservado en {s}; " ++
                    "la correccion afecta exclusivamente " ++
                    "a {s}. No constituye una confirmacion " ++
                    "linguistica independiente.",
                .{
                    anterior,
                    if (keth) "ozh" else "kethari",
                    lengua,
                },
            );

            try registrarEvidencia(
                db,
                heredado_id,
                null,
                if (keth) "ozh" else "kethari",
                "herencia",
                "no_verificada",
                otra,
                anterior,
                ruta,
                @as(i64, n),
                detalle,
                st,
            );
        }

        if (!ya_clase) {
            // Incorporar el significado corregido.
            try db.run(
                "INSERT INTO lexico(" ++
                    "clase,es,sentido,kethari,ozh," ++
                    "desde,hasta,origen," ++
                    "revision_desde,revision_hasta) " ++
                    "SELECT ?,?,?,?,?,?,NULL,?,?,NULL " ++
                    "WHERE NOT EXISTS (" ++
                    "SELECT 1 FROM lexico " ++
                    "WHERE es=? AND clase=? " ++
                    "AND hasta IS NULL " ++
                    "AND kethari=? AND ozh=?)",
                .{
                    clase,
                    nuevo,
                    "",
                    if (keth) palabra else "",
                    if (keth) "" else palabra,
                    fecha,
                    ruta,
                    revision,
                    nuevo,
                    clase,
                    if (keth) palabra else "",
                    if (keth) "" else palabra,
                },
            );
        }

        // Registrar la procedencia explicita
        // del significado corregido.
        var q_evidencia = try db.prep(
            if (keth)
                "SELECT id FROM lexico " ++
                    "WHERE es=? AND kethari=? " ++
                    "AND clase=? AND hasta IS NULL " ++
                    "ORDER BY id"
            else
                "SELECT id FROM lexico " ++
                    "WHERE es=? AND ozh=? " ++
                    "AND clase=? AND hasta IS NULL " ++
                    "ORDER BY id",
        );

        defer q_evidencia.done();

        try q_evidencia.bind(.{
            nuevo,
            palabra,
            clase,
        });

        const detalle_correccion = u.fmt(
            "Correccion explicita del significado " ++
                "'{s}' a '{s}' en {s}. " ++
                "La secuencia de cambios se conserva " ++
                "en el registro de correcciones.",
            .{
                anterior,
                nuevo,
                lengua,
            },
        );

        while (try q_evidencia.step()) {
            try registrarEvidencia(
                db,
                q_evidencia.int(0),
                null,
                lengua,
                "correccion",
                "confirmada",
                palabra,
                nuevo,
                ruta,
                @as(i64, n),
                detalle_correccion,
                st,
            );
        }

        st.corregidas += 1;
    }

    // Registrar la correccion unicamente despues
    // de modificar correctamente el conocimiento.
    try registrarCorreccion(
        db,
        lengua,
        palabra,
        anterior,
        nuevo,
        revision,
        ruta,
        n,
    );
}
