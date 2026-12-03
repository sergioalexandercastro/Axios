//! Pruebas automáticas (`zig build test`).
//! Se ejecutan desde la raíz del proyecto.
//! Utilizan bases de datos en memoria y cargan el conocimiento
//! necesario para cada caso mediante el cargador de archivos.
//! Las pruebas de traducción incorporan el manual oficial y
//! las reglas complementarias del español.
const std = @import("std");
const u = @import("util.zig");
const dbm = @import("db.zig");
const carga = @import("carga.zig");
const traductor = @import("traductor.zig");
const corrector = @import("corrector.zig");
const numeros = @import("numeros.zig");
const norm = @import("norm.zig");
const valid = @import("valid.zig");
const cli = @import("main.zig");
const lexer = @import("lexer.zig");
const morfo = @import("morfo.zig");
const ir = @import("ir.zig");
const parser = @import("parser.zig");

const esquema = @embedFile("esquema.sql");

var listo = false;
var db: dbm.Db = undefined;
var sis: traductor.Sistema = undefined;

fn cargarReglasEs(d: *dbm.Db) !void {
    const st = try carga.cargarArchivo(
        d,
        "datos/reglas_es.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        st.errores,
    );
}

fn preparar() !*traductor.Sistema {
    if (!listo) {
        db = try dbm.Db.open(":memory:");

        try db.exec(esquema);

        _ = try carga.cargarArchivo(
            &db,
            "datos/manual_v0.7.txt",
        );

        try cargarReglasEs(&db);

        sis = try traductor.iniciar(&db);

        listo = true;
    }

    return &sis;
}

test "pares pregunta -> traducción (pruebas/pares.txt)" {
    const s = try preparar();
    const texto = try u.lee("pruebas/pares.txt");
    var lineas = std.mem.splitScalar(u8, texto, '\n');
    var total: u32 = 0;
    var fallos: u32 = 0;
    while (lineas.next()) |l0| {
        const l = u.trim(l0);
        if (l.len == 0 or l[0] == '#') continue;
        var it = std.mem.splitScalar(u8, l, '|');
        const preg = it.next().?;
        const ek = it.next().?;
        const eo = it.next().?;
        total += 1;
        const r = try traductor.traducir(s, preg, false);
        var ok = true;
        if (u.eq(ek, "-")) {
            ok = u.eq(r.estado, "retenida") and r.motivo.len > 0;
        } else {
            ok = u.eq(r.estado, "traducida") and u.eq(r.kethari.texto, ek) and u.eq(r.ozh.texto, eo);
        }
        if (!ok) {
            fallos += 1;
            std.debug.print("FALLA: {s}\n  esperado: {s} | {s}\n  obtenido: [{s}] {s} | {s}\n  motivo: {s}\n", .{ preg, ek, eo, r.estado, r.kethari.texto, r.ozh.texto, r.motivo });
        }
    }
    std.debug.print("pares: {d} probados, {d} fallos\n", .{ total, fallos });
    try std.testing.expect(total >= 30);
    try std.testing.expectEqual(@as(u32, 0), fallos);
}

test "las 14 señales de la semana 1 se leen con el validador" {
    const s = try preparar();
    const texto = try u.lee("datos/senales_semana1.txt");
    var lineas = std.mem.splitScalar(u8, texto, '\n');
    var n: u32 = 0;
    while (lineas.next()) |l0| {
        const l = u.trim(l0);
        if (!std.mem.startsWith(u8, l, "SENAL|")) continue;
        var it = std.mem.splitScalar(u8, l, '|');
        _ = it.next();
        _ = it.next();
        const voz = it.next().?;
        const trans = it.next().?;
        const lengua: []const u8 = if (std.ascii.eqlIgnoreCase(voz, "kethari")) "kethari" else if (std.ascii.eqlIgnoreCase(voz, "ozh")) "ozh" else continue;
        const v = valid.retrotraducir(s.cx, lengua, trans);
        if (!v.ok) std.debug.print("no se lee: {s}: {s}\n", .{ trans, v.motivo });
        try std.testing.expect(v.ok);
        n += 1;
    }
    try std.testing.expectEqual(@as(u32, 14), n);
}

test "el validador rechaza frases inválidas" {
    const s = try preparar();
    const malas = [_][2][]const u8{
        .{ "kethari", "an dahl" }, // sin verbo
        .{ "kethari", "an dahl thal ka ka" }, // dos partículas
        .{ "kethari", "an xyzw thal" }, // palabra inexistente
        .{ "kethari", "kom ulesh vinime" }, // pregunta sin 'ka'
        .{ "ozh", "lom oruvi ilu" }, // falta la partícula obligatoria
        .{ "ozh", "oruvi lom mar ilu" }, // verbo no va primero
        .{ "ozh", "ʔoka lom mar" }, // sin sujeto
        .{ "ozh", "lom mar ʔen ois-ois-vo-" }, // número mal formado
    };
    var rechazadas: u32 = 0;
    for (malas) |m| {
        const v = valid.retrotraducir(s.cx, m[0], m[1]);
        if (v.ok) std.debug.print("se aceptó por error: {s}\n", .{m[1]}) else rechazadas += 1;
    }
    try std.testing.expectEqual(@as(u32, malas.len), rechazadas);
}

test "Levenshtein, números y normalizador" {
    const s = try preparar();
    try std.testing.expectEqual(@as(u32, 3), corrector.levenshtein("kitten", "sitting"));
    try std.testing.expectEqual(@as(u32, 0), corrector.levenshtein("nave", "nave"));
    try std.testing.expect(u.eq(numeros.aLengua(s.cx, "kethari", 15).?, "ra-sel"));
    try std.testing.expect(u.eq(numeros.aLengua(s.cx, "ozh", 15).?, "ois-ulo"));
    try std.testing.expectEqual(@as(u32, 15), numeros.deLengua(s.cx, "kethari", "ra-sel").?);
    try std.testing.expectEqual(@as(u32, 6), numeros.deLengua(s.cx, "kethari", "ti-vo").?);
    try std.testing.expect(numeros.deLengua(s.cx, "kethari", "ra-mok-six") == null);
    const n = norm.normalizar(s.cx, "¿Cuántas NAVES llegarán en dos mil quince años?");
    try std.testing.expect(std.mem.indexOf(u8, n.texto, "2015") != null);
    try std.testing.expect(std.mem.indexOf(u8, n.texto, "anos") != null);
}

test "ninguna pregunta se pierde: queda registrada aunque no se traduzca" {
    const s = try preparar();
    const r = try traductor.traducir(s, "¿Zxqv wrtp?", false);
    try std.testing.expect(u.eq(r.estado, "retenida"));
    var q = try s.db.prep("SELECT estado,motivo FROM preguntas WHERE id=?");
    try q.bind(.{r.id});
    try std.testing.expect(try q.step());
    try std.testing.expect(u.eq(q.txt(0), "retenida"));
    try std.testing.expect(q.txt(1).len > 0);
    q.done();
}

test "una corrección del manual conserva la versión anterior" {
    var d2 = try dbm.Db.open(":memory:");
    try d2.exec(esquema);
    _ = try carga.cargarArchivo(&d2, "datos/manual_v0.7.txt");
    const st = try carga.cargarArchivo(&d2, "datos/correccion_ejemplo.txt");
    try std.testing.expectEqual(@as(u32, 1), st.corregidas);
    var q = try d2.prep("SELECT ozh, hasta IS NULL FROM lexico WHERE es='estrella' ORDER BY id");
    try std.testing.expect(try q.step());
    try std.testing.expect(u.eq(q.txt(0), "ral") and q.int(1) == 0); // versión vieja, cerrada
    try std.testing.expect(try q.step());
    try std.testing.expect(u.eq(q.txt(0), "ral2") and q.int(1) == 1); // versión vigente
    q.done();
}

test "semana 2: señales nuevas y CORRECCION del manual sin recompilar" {
    var d2 = try dbm.Db.open(":memory:");
    try d2.exec(esquema);
    _ = try carga.cargarArchivo(&d2, "datos/manual_v0.7.txt");
    try cargarReglasEs(&d2);
    _ = try carga.cargarArchivo(&d2, "datos/senales_semana1.txt");
    const st = try carga.cargarArchivo(&d2, "datos/senales_semana2.txt");
    try std.testing.expectEqual(@as(u32, 6), st.senales);
    try std.testing.expectEqual(@as(u32, 0), st.errores);
    try std.testing.expectEqual(@as(u32, 1), st.corregidas);
    var s2 = try traductor.iniciar(&d2);
    // teka ya no es «tierra»: Kethari no inventa, Ozh conserva mak
    const r = try traductor.traducir(&s2, "¿Dónde está la tierra?", false);
    try std.testing.expectEqualStrings("parcial", r.estado);
    try std.testing.expectEqualStrings("ʔaha mar mak wor", r.ozh.texto);
    const plural = try traductor.traducir(&s2, "Ellos no quieren territorios reclamados", false);
    try std.testing.expectEqualStrings("parcial", plural.estado);
    try std.testing.expectEqualStrings("iresh tekaesh nuthal", plural.kethari.texto);
    try std.testing.expect(!plural.ozh.valida);
    const discordante = try traductor.traducir(&s2, "Yo quieren agua", false);
    try std.testing.expectEqualStrings("retenida", discordante.estado);
    try std.testing.expect(std.mem.indexOf(u8, discordante.motivo, "no concuerda") != null);
    // volver a cargar el mismo archivo no duplica nada
    const st2 = try carga.cargarArchivo(&d2, "datos/senales_semana2.txt");
    try std.testing.expectEqual(@as(u32, 0), st2.corregidas);
}

test "recargar el manual original no reactiva el significado anterior" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(&d, "datos/manual_v0.7.txt");

    try cargarReglasEs(&d);

    _ = try carga.cargarArchivo(&d, "datos/senales_semana2.txt");

    const replay = try carga.cargarArchivo(&d, "datos/manual_v0.7.txt");
    try std.testing.expectEqual(@as(u32, 0), replay.corregidas);
    try std.testing.expectEqual(@as(u32, 0), replay.nuevas);
    _ = try carga.cargarArchivo(&d, "datos/senales_semana2.txt");
    var s = try traductor.iniciar(&d);
    const r = try traductor.traducir(&s, "¿Dónde está la tierra?", false);
    try std.testing.expectEqualStrings("parcial", r.estado);
    try std.testing.expect(!r.kethari.valida);
    try std.testing.expect(r.ozh.valida);
}

test "un archivo con filas inválidas no escribe ni siquiera las filas válidas" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(.{ .sub_path = "carga.txt", .data =
        \\LEX|noun|prueba|a|b|
        \\NUM|kethari|no-es-numero|inventado
        \\SENAL|no-es-dia|ozh|texto|salida
        \\DIRECTIVA|dato
    });
    const path = try tmp.dir.realpathAlloc(std.testing.allocator, "carga.txt");
    defer std.testing.allocator.free(path);
    var d = try dbm.Db.open(":memory:");
    defer d.close();
    try d.exec(esquema);
    const stats = try carga.cargarArchivo(&d, path);
    try std.testing.expectEqual(@as(u32, 3), stats.errores);
    try std.testing.expectEqual(@as(u32, 0), stats.nuevas);
    var q = try d.prep("SELECT (SELECT count(*) FROM lexico) + (SELECT count(*) FROM numeros) + (SELECT count(*) FROM senales)");
    defer q.done();
    try std.testing.expect(try q.step());
    try std.testing.expectEqual(@as(i64, 0), q.int(0));
}

test "una pregunta sin manual queda retenida en el historial" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();
    try d.exec(esquema);
    var s = try traductor.iniciar(&d);
    const r = try traductor.traducir(&s, "¿Quién envió el mensaje?", false);
    try std.testing.expectEqualStrings("retenida", r.estado);
    var q = try d.prep("SELECT original, estado, motivo FROM preguntas WHERE id=?");
    defer q.done();
    try q.bind(.{r.id});
    try std.testing.expect(try q.step());
    try std.testing.expectEqualStrings("¿Quién envió el mensaje?", q.txt(0));
    try std.testing.expectEqualStrings("retenida", q.txt(1));
    try std.testing.expect(std.mem.indexOf(u8, q.txt(2), "base de datos está vacía") != null);
}

test "las seis señales de la semana 2 conservan su lectura esperada" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();
    try d.exec(esquema);
    _ = try carga.cargarArchivo(&d, "datos/manual_v0.7.txt");
    _ = try carga.cargarArchivo(&d, "datos/senales_semana2.txt");
    const s = try traductor.iniciar(&d);
    const expected = [_][]const u8{
        "AFIRMACION NO querer (presente) sujeto=ellos/ellas objeto=territorio reclamado(pl)",
        "AFIRMACION visitar (pasado) sujeto=ellos/ellas objeto=planeta/mundo/tierra de nosotros",
        "PREGUNTA ser/estar (presente) sujeto=el/ella objeto=criatura/ser vivo",
        "PREGUNTA interr=quien(objeto) escuchar (presente) sujeto=ustedes objeto=-",
        "AFIRMACION ver (pasado) sujeto=nosotros objeto=26 estrella(pl)",
        "AFIRMACION NO querer (presente) sujeto=ellos/ellas objeto=paz",
    };
    var q = try d.prep("SELECT voz,transcripcion FROM senales ORDER BY id");
    defer q.done();
    for (expected) |glosa| {
        try std.testing.expect(try q.step());
        const v = valid.retrotraducir(s.cx, q.txt(0), q.txt(1));
        try std.testing.expect(v.ok);
        try std.testing.expectEqualStrings(glosa, v.glosa);
    }
    try std.testing.expect(!try q.step());
}

test "carga CSV de léxico y señales con variantes, comas y comillas" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const lex_file =
        \\lema_es,categoria,kethari,ozh
        \\nosotros,pronombre,anul|anir,ʔenka
        \\tierra,sustantivo,teka,mak
        \\6,numero,,sab
    ;
    const sig_file =
        \\dia,voz,transcripcion,salida
        \\6,Desconocida,,"Ya los escuchamos, dijo ""Axios""."
    ;
    try tmp.dir.writeFile(.{ .sub_path = "lexico.csv", .data = lex_file });
    try tmp.dir.writeFile(.{ .sub_path = "senales.csv", .data = sig_file });
    const lex_path = try tmp.dir.realpathAlloc(std.testing.allocator, "lexico.csv");
    defer std.testing.allocator.free(lex_path);
    const sig_path = try tmp.dir.realpathAlloc(std.testing.allocator, "senales.csv");
    defer std.testing.allocator.free(sig_path);
    var d = try dbm.Db.open(":memory:");
    defer d.close();
    try d.exec(esquema);
    const lexico = try carga.cargarArchivo(&d, lex_path);
    const senales = try carga.cargarArchivo(&d, sig_path);
    try std.testing.expectEqual(@as(u32, 4), lexico.nuevas);
    try std.testing.expectEqual(@as(u32, 1), senales.senales);
    try std.testing.expectEqual(@as(u32, 0), (try carga.cargarArchivo(&d, sig_path)).senales);
    var q = try d.prep("SELECT voz,salida FROM senales");
    defer q.done();
    try std.testing.expect(try q.step());
    try std.testing.expectEqualStrings("desconocida", q.txt(0));
    try std.testing.expectEqualStrings("Ya los escuchamos, dijo \"Axios\".", q.txt(1));
}
test "AXF-02: validacion de reglas gramaticales externas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);
    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);
    const cx = s.cx;

    try std.testing.expectEqualStrings(
        "S O V",
        cx.plantillaOrden("kethari", false).?,
    );

    try std.testing.expectEqualStrings(
        "I S O V P",
        cx.plantillaOrden("kethari", true).?,
    );

    try std.testing.expectEqualStrings(
        "T N V P S O",
        cx.plantillaOrden("ozh", false).?,
    );

    try std.testing.expectEqualStrings(
        "T N V P S O I",
        cx.plantillaOrden("ozh", true).?,
    );

    try std.testing.expect(
        cx.posicion("kethari", "posesion").?,
    );

    try std.testing.expect(
        !cx.posicion("ozh", "posesion").?,
    );

    // Configuración alternativa para comprobar que
    // el orden no está fijado por el contexto.
    try cx.reglas.put(
        "kethari.orden.afirmativa",
        "V S O",
    );

    try std.testing.expectEqualStrings(
        "V S O",
        cx.plantillaOrden("kethari", false).?,
    );

    const invalidas = [_][]const u8{
        "S O",
        "S O V V",
        "S O X",
        "",
    };

    for (invalidas) |plantilla| {
        try cx.reglas.put(
            "kethari.orden.afirmativa",
            plantilla,
        );

        try std.testing.expect(
            cx.plantillaOrden("kethari", false) == null,
        );
    }

    try cx.reglas.put(
        "kethari.numero.posicion",
        "incorrecta",
    );

    try std.testing.expect(
        cx.posicion("kethari", "numero.posicion") == null,
    );

    _ = cx.reglas.remove("kethari.posesion");

    try std.testing.expect(
        cx.posicion("kethari", "posesion") == null,
    );
}
test "AXF-02: posicion numerica externa en el validador" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);
    const cx = s.cx;
    const val = @import("valid.zig");

    const original = val.retrotraducir(
        cx,
        "kethari",
        "anir mok-ra sorinesh korok",
    );

    try std.testing.expect(original.ok);

    try cx.reglas.put(
        "kethari.numero.posicion",
        "despues",
    );

    const modificada = val.retrotraducir(
        cx,
        "kethari",
        "anir sorinesh mok-ra korok",
    );

    try std.testing.expect(modificada.ok);

    const incorrecta = val.retrotraducir(
        cx,
        "kethari",
        "anir mok-ra sorinesh korok",
    );

    try std.testing.expect(!incorrecta.ok);

    try cx.reglas.put(
        "kethari.numero.posicion",
        "incorrecta",
    );

    const invalida = val.retrotraducir(
        cx,
        "kethari",
        "anir mok-ra sorinesh korok",
    );

    try std.testing.expect(!invalida.ok);
}
test "AXF-02: orden sintactico dinamico de Kethari y Ozh" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);
    const cx = s.cx;
    const val = @import("valid.zig");

    // Kethari: orden oficial.
    try std.testing.expect(
        val.retrotraducir(
            cx,
            "kethari",
            "anir mok-ra sorinesh korok",
        ).ok,
    );

    // Kethari: cambiar S O V por V S O.
    try cx.reglas.put(
        "kethari.orden.afirmativa",
        "V S O",
    );

    try std.testing.expect(
        val.retrotraducir(
            cx,
            "kethari",
            "korok anir mok-ra sorinesh",
        ).ok,
    );

    try std.testing.expect(
        !val.retrotraducir(
            cx,
            "kethari",
            "anir mok-ra sorinesh korok",
        ).ok,
    );

    // Ozh: orden oficial.
    try std.testing.expect(
        val.retrotraducir(
            cx,
            "ozh",
            "ne lom tho oruvi ilu",
        ).ok,
    );

    // Ozh: cambiar el orden de las casillas.
    try cx.reglas.put(
        "ozh.orden.afirmativa",
        "S O T N V P",
    );

    try std.testing.expect(
        val.retrotraducir(
            cx,
            "ozh",
            "oruvi ilu ne lom tho",
        ).ok,
    );

    try std.testing.expect(
        !val.retrotraducir(
            cx,
            "ozh",
            "ne lom tho oruvi ilu",
        ).ok,
    );

    // Ozh: rechazar una particula ausente.
    try std.testing.expect(
        !val.retrotraducir(
            cx,
            "ozh",
            "oruvi ilu ne lom",
        ).ok,
    );

    // Rechazar una plantilla incompleta.
    try cx.reglas.put(
        "kethari.orden.afirmativa",
        "S O",
    );

    try std.testing.expect(
        !val.retrotraducir(
            cx,
            "kethari",
            "anir mok-ra sorinesh korok",
        ).ok,
    );
}
test "AXF-02: actualizacion gramatical mediante archivo externo" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try cargarReglasEs(&d);

    const val = @import("valid.zig");

    // 1. Traducir con las reglas originales.
    var sistema = try traductor.iniciar(&d);

    const original = try traductor.traducir(
        &sistema,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        original.estado,
    );

    try std.testing.expect(original.kethari.valida);
    try std.testing.expect(original.ozh.valida);

    try std.testing.expectEqualStrings(
        "anir mok-ra sorinesh korok",
        original.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "ʔoka ʔim zi ʔenka dav-sab ral",
        original.ozh.texto,
    );

    // 2. Crear un archivo temporal de conocimiento.
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const reglas_nuevas =
        \\REGLA|kethari|orden.afirmativa|V S O
        \\REGLA|ozh|orden.afirmativa|S O T N V P
    ;

    try tmp.dir.writeFile(.{
        .sub_path = "reglas.txt",
        .data = reglas_nuevas,
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "reglas.txt",
    );

    defer std.testing.allocator.free(ruta);

    // 3. Incorporar las reglas mediante el cargador.
    const resultado_carga = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        resultado_carga.errores,
    );

    // 4. Recargar el conocimiento vigente.
    sistema = try traductor.iniciar(&d);

    try std.testing.expectEqualStrings(
        "V S O",
        sistema.cx.plantillaOrden(
            "kethari",
            false,
        ).?,
    );

    try std.testing.expectEqualStrings(
        "S O T N V P",
        sistema.cx.plantillaOrden(
            "ozh",
            false,
        ).?,
    );

    // 5. Traducir nuevamente sin recompilar.
    const actualizada = try traductor.traducir(
        &sistema,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        actualizada.estado,
    );

    try std.testing.expect(actualizada.kethari.valida);
    try std.testing.expect(actualizada.ozh.valida);

    try std.testing.expectEqualStrings(
        "korok anir mok-ra sorinesh",
        actualizada.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "ʔenka dav-sab ral ʔoka ʔim zi",
        actualizada.ozh.texto,
    );

    // 6. Rechazar las traducciones anteriores
    // bajo las nuevas reglas.
    try std.testing.expect(
        !val.retrotraducir(
            sistema.cx,
            "kethari",
            original.kethari.texto,
        ).ok,
    );

    try std.testing.expect(
        !val.retrotraducir(
            sistema.cx,
            "ozh",
            original.ozh.texto,
        ).ok,
    );

    // 7. Verificar la recarga sin duplicados.
    const recarga = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 2),
        recarga.iguales,
    );
}
test "AXF-02: orden dinamico de plantillas interrogativas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);
    const cx = s.cx;
    const val = @import("valid.zig");

    // Kethari: interrogacion con orden original.
    const k_original = val.retrotraducir(
        cx,
        "kethari",
        "dor teka mi ka",
    );

    try std.testing.expect(k_original.ok);

    // Modificar el orden interrogativo.
    try cx.reglas.put(
        "kethari.orden.pregunta",
        "P V S O I",
    );

    const k_nueva = val.retrotraducir(
        cx,
        "kethari",
        "ka mi teka dor",
    );

    try std.testing.expect(k_nueva.ok);

    try std.testing.expectEqualStrings(
        k_original.glosa,
        k_nueva.glosa,
    );

    // Rechazar el orden anterior.
    try std.testing.expect(
        !val.retrotraducir(
            cx,
            "kethari",
            "dor teka mi ka",
        ).ok,
    );

    // Rechazar la ausencia de la particula.
    try std.testing.expect(
        !val.retrotraducir(
            cx,
            "kethari",
            "mi teka dor",
        ).ok,
    );

    // Ozh: interrogacion con orden original.
    const o_original = val.retrotraducir(
        cx,
        "ozh",
        "ʔanem tho shavi wis",
    );

    try std.testing.expect(o_original.ok);

    // Modificar el orden interrogativo.
    try cx.reglas.put(
        "ozh.orden.pregunta",
        "I S O T N V P",
    );

    const o_nueva = val.retrotraducir(
        cx,
        "ozh",
        "wis shavi ʔanem tho",
    );

    try std.testing.expect(o_nueva.ok);

    try std.testing.expectEqualStrings(
        o_original.glosa,
        o_nueva.glosa,
    );

    // Rechazar el orden anterior.
    try std.testing.expect(
        !val.retrotraducir(
            cx,
            "ozh",
            "ʔanem tho shavi wis",
        ).ok,
    );

    // Rechazar una particula ausente.
    try std.testing.expect(
        !val.retrotraducir(
            cx,
            "ozh",
            "wis shavi ʔanem",
        ).ok,
    );
}
test "AXF-03: configuracion numerica externa estricta" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(&d, "datos/manual_v0.7.txt");

    const s = try traductor.iniciar(&d);
    const cx = s.cx;

    try std.testing.expectEqual(
        @as(u32, 6),
        cx.baseNumerica("kethari").?,
    );

    try std.testing.expectEqual(
        @as(u32, 10),
        cx.baseNumerica("ozh").?,
    );

    try std.testing.expectEqual(
        @as(u32, 9999),
        cx.numeroMaximo().?,
    );

    const invalidas = [_][]const u8{
        "",
        "0",
        "1",
        "-6",
        "abc",
        "4294967296",
    };

    for (invalidas) |valor| {
        try cx.reglas.put("kethari.numero.base", valor);

        try std.testing.expect(
            cx.baseNumerica("kethari") == null,
        );

        try std.testing.expect(
            numeros.aLengua(cx, "kethari", 26) == null,
        );

        try std.testing.expect(
            numeros.deLengua(cx, "kethari", "mok-ra") == null,
        );
    }

    _ = cx.reglas.remove("kethari.numero.base");

    try std.testing.expect(
        cx.baseNumerica("kethari") == null,
    );

    try cx.reglas.put("kethari.numero.base", "5");

    try std.testing.expectEqualStrings(
        "ti-vo-ti",
        numeros.aLengua(cx, "kethari", 26).?,
    );

    try std.testing.expectEqual(
        @as(u32, 26),
        numeros.deLengua(cx, "kethari", "ti-vo-ti").?,
    );

    try std.testing.expect(
        numeros.deLengua(cx, "kethari", "pai") == null,
    );

    try cx.reglas.put("kethari.numero.base", "6");
    try cx.reglas.put("es.numero.maximo", "25");

    try std.testing.expect(
        numeros.aLengua(cx, "kethari", 26) == null,
    );

    try std.testing.expect(
        numeros.deLengua(cx, "kethari", "mok-ra") == null,
    );

    try std.testing.expect(
        numeros.aLengua(cx, "ozh", 25) != null,
    );

    try std.testing.expect(
        numeros.aLengua(cx, "ozh", 26) == null,
    );

    try cx.reglas.put("es.numero.maximo", "invalido");

    try std.testing.expect(cx.numeroMaximo() == null);

    try std.testing.expect(
        numeros.aLengua(cx, "ozh", 1) == null,
    );

    _ = cx.reglas.remove("es.numero.maximo");

    try std.testing.expect(cx.numeroMaximo() == null);

    try std.testing.expect(
        numeros.deLengua(cx, "ozh", "ois") == null,
    );
}
test "AXF-03: limites y representaciones numericas invalidas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(&d, "datos/manual_v0.7.txt");

    const s = try traductor.iniciar(&d);
    const cx = s.cx;

    try std.testing.expectEqualStrings(
        "vo",
        numeros.aLengua(cx, "kethari", 0).?,
    );

    try std.testing.expectEqualStrings(
        "zu",
        numeros.aLengua(cx, "ozh", 0).?,
    );

    try std.testing.expectEqualStrings(
        "ti-ti-mok-ti-mok-sel",
        numeros.aLengua(cx, "kethari", 9999).?,
    );

    try std.testing.expectEqualStrings(
        "hev-hev-hev-hev",
        numeros.aLengua(cx, "ozh", 9999).?,
    );

    try std.testing.expectEqual(
        @as(u32, 9999),
        numeros.deLengua(
            cx,
            "kethari",
            "ti-ti-mok-ti-mok-sel",
        ).?,
    );

    try std.testing.expectEqual(
        @as(u32, 9999),
        numeros.deLengua(
            cx,
            "ozh",
            "hev-hev-hev-hev",
        ).?,
    );

    try std.testing.expect(
        numeros.aLengua(cx, "kethari", 10000) == null,
    );

    try std.testing.expect(
        numeros.aLengua(cx, "ozh", 10000) == null,
    );

    try std.testing.expect(
        numeros.deLengua(
            cx,
            "kethari",
            "ti-ti-mok-ti-mok-mok",
        ) == null,
    );

    try std.testing.expect(
        numeros.deLengua(
            cx,
            "ozh",
            "ois-zu-zu-zu-zu",
        ) == null,
    );

    const invalidos_k = [_][]const u8{
        "",
        "-",
        "-ti",
        "ti-",
        "ti--ra",
        "vo-ti",
        "ti-abc",
        "ti ra",
        "sab",
    };

    for (invalidos_k) |texto| {
        try std.testing.expect(
            numeros.deLengua(cx, "kethari", texto) == null,
        );
    }

    const invalidos_o = [_][]const u8{
        "",
        "-",
        "-ois",
        "ois-",
        "ois--dav",
        "zu-ois",
        "ois-abc",
        "ois dav",
        "mok",
    };

    for (invalidos_o) |texto| {
        try std.testing.expect(
            numeros.deLengua(cx, "ozh", texto) == null,
        );
    }

    // Se amplía temporalmente el límite para comprobar
    // el desbordamiento real del tipo u32.
    try cx.reglas.put("es.numero.maximo", "4294967295");

    try std.testing.expectEqual(
        std.math.maxInt(u32),
        numeros.deLengua(
            cx,
            "ozh",
            "fem-dav-hev-fem-hev-sab-nir-dav-hev-ulo",
        ).?,
    );

    try std.testing.expect(
        numeros.deLengua(
            cx,
            "ozh",
            "fem-dav-hev-fem-hev-sab-nir-dav-hev-sab",
        ) == null,
    );

    try std.testing.expect(
        numeros.deLengua(
            cx,
            "ozh",
            "hev-hev-hev-hev-hev-hev-hev-hev-hev-hev-hev",
        ) == null,
    );
}
test "AXF-03: aritmetica segura de numeros en espanol" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);
    const cx = s.cx;
    const normalizador = @import("norm.zig");

    try std.testing.expectEqual(
        @as(u32, 0),
        normalizador.valorLetras(
            cx,
            &.{"cero"},
        ).?,
    );

    try std.testing.expectEqual(
        @as(u32, 26),
        normalizador.valorLetras(
            cx,
            &.{"veintiseis"},
        ).?,
    );

    try std.testing.expectEqual(
        @as(u32, 2015),
        normalizador.valorLetras(
            cx,
            &.{ "dos", "mil", "quince" },
        ).?,
    );

    try std.testing.expectEqual(
        @as(u32, 9999),
        normalizador.valorLetras(
            cx,
            &.{
                "nueve",
                "mil",
                "novecientos",
                "noventa",
                "y",
                "nueve",
            },
        ).?,
    );

    try std.testing.expectEqual(
        @as(u32, 10000),
        normalizador.valorLetras(
            cx,
            &.{ "diez", "mil" },
        ).?,
    );

    try std.testing.expect(
        normalizador.valorLetras(cx, &.{}) == null,
    );

    try std.testing.expect(
        normalizador.valorLetras(cx, &.{"y"}) == null,
    );

    try std.testing.expect(
        normalizador.valorLetras(
            cx,
            &.{ "dos", "desconocido" },
        ) == null,
    );

    // Secuencia suficientemente grande para desbordar u32.
    const cantidad = try std.testing.allocator.alloc(
        []const u8,
        5000,
    );

    defer std.testing.allocator.free(cantidad);

    for (cantidad) |*palabra| {
        palabra.* = "novecientos";
    }

    // 5000 * 900 = 4500000, todavía representable.
    try std.testing.expectEqual(
        @as(u32, 4500000),
        normalizador.valorLetras(cx, cantidad).?,
    );

    // 4500000 * 1000 = 4500000000, desbordamiento.
    const excesiva = try std.testing.allocator.alloc(
        []const u8,
        cantidad.len + 1,
    );

    defer std.testing.allocator.free(excesiva);

    @memcpy(excesiva[0..cantidad.len], cantidad);
    excesiva[cantidad.len] = "mil";

    try std.testing.expect(
        normalizador.valorLetras(cx, excesiva) == null,
    );
}
test "AXF-03: limites numericos en traducciones del espanol" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try cargarReglasEs(&d);

    var sistema = try traductor.iniciar(&d);

    const validas = [_][]const u8{
        "Nosotros vimos veintiséis estrellas",
        "Nosotros vimos 26 estrellas",
        "Nosotros vimos 9999 estrellas",
        "Nosotros vimos nueve mil novecientos noventa y nueve estrellas",
    };

    for (validas) |texto| {
        const resultado = try traductor.traducir(
            &sistema,
            texto,
            false,
        );

        try std.testing.expectEqualStrings(
            "traducida",
            resultado.estado,
        );

        try std.testing.expect(resultado.kethari.valida);
        try std.testing.expect(resultado.ozh.valida);
    }

    const invalidas = [_][]const u8{
        "Nosotros vimos 10000 estrellas",
        "Nosotros vimos diez mil estrellas",
        "Nosotros vimos 4294967295 estrellas",
        "Nosotros vimos 4294967296 estrellas",
        "Nosotros vimos 999999999999999999999999 estrellas",
    };

    for (invalidas) |texto| {
        const resultado = try traductor.traducir(
            &sistema,
            texto,
            false,
        );

        try std.testing.expectEqualStrings(
            "retenida",
            resultado.estado,
        );

        try std.testing.expect(!resultado.kethari.valida);
        try std.testing.expect(!resultado.ozh.valida);
    }

    // Reducir temporalmente el límite permitido.
    try sistema.cx.reglas.put(
        "es.numero.maximo",
        "25",
    );

    const limite = try traductor.traducir(
        &sistema,
        "Nosotros vimos 25 estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        limite.estado,
    );

    const excedida = try traductor.traducir(
        &sistema,
        "Nosotros vimos 26 estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "retenida",
        excedida.estado,
    );

    // Una configuración ausente no debe usar 9999 por defecto.
    _ = sistema.cx.reglas.remove("es.numero.maximo");

    const sin_regla = try traductor.traducir(
        &sistema,
        "Nosotros vimos 26 estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "retenida",
        sin_regla.estado,
    );
}
test "AXF-03: conversion exhaustiva de ida y vuelta" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);
    const cx = s.cx;

    const maximo = cx.numeroMaximo() orelse
        return error.ConfiguracionNumericaInvalida;

    try std.testing.expectEqual(
        @as(u32, 9999),
        maximo,
    );

    const lenguas = [_][]const u8{
        "kethari",
        "ozh",
    };

    var total: usize = 0;

    for (lenguas) |lengua| {
        var comprobadas: usize = 0;

        for (0..(@as(usize, maximo) + 1)) |i| {
            const original: u32 = @intCast(i);

            const texto = numeros.aLengua(
                cx,
                lengua,
                original,
            ) orelse {
                std.debug.print(
                    "\nError de generacion: {s}, cantidad {d}\n",
                    .{ lengua, original },
                );

                return error.ConversionNumericaFallida;
            };

            try std.testing.expect(texto.len > 0);

            const recuperado = numeros.deLengua(
                cx,
                lengua,
                texto,
            ) orelse {
                std.debug.print(
                    "\nError de lectura: {s}, cantidad {d}, texto {s}\n",
                    .{ lengua, original, texto },
                );

                return error.ConversionNumericaFallida;
            };

            if (original != recuperado) {
                std.debug.print(
                    "\nConversion incorrecta: {s}, original {d}, texto {s}, recuperado {d}\n",
                    .{
                        lengua,
                        original,
                        texto,
                        recuperado,
                    },
                );
            }

            try std.testing.expectEqual(
                original,
                recuperado,
            );

            comprobadas += 1;
            total += 1;
        }

        try std.testing.expectEqual(
            @as(usize, 10000),
            comprobadas,
        );

        std.debug.print(
            "\nAXF-03: {s}: {d} cantidades verificadas\n",
            .{ lengua, comprobadas },
        );
    }

    try std.testing.expectEqual(
        @as(usize, 20000),
        total,
    );

    std.debug.print(
        "AXF-03: total {d} conversiones de ida y vuelta sin fallos\n",
        .{total},
    );
}
test "AXF-03: representaciones numericas de referencia" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);
    const cx = s.cx;

    const Caso = struct {
        valor: u32,
        kethari: []const u8,
        ozh: []const u8,
    };

    const casos = [_]Caso{
        .{ .valor = 0, .kethari = "vo", .ozh = "zu" },
        .{ .valor = 1, .kethari = "ti", .ozh = "ois" },
        .{ .valor = 5, .kethari = "pai", .ozh = "ulo" },
        .{ .valor = 6, .kethari = "ti-vo", .ozh = "sab" },
        .{ .valor = 9, .kethari = "ti-sel", .ozh = "hev" },
        .{ .valor = 10, .kethari = "ti-mok", .ozh = "ois-zu" },
        .{ .valor = 15, .kethari = "ra-sel", .ozh = "ois-ulo" },
        .{ .valor = 26, .kethari = "mok-ra", .ozh = "dav-sab" },
        .{ .valor = 35, .kethari = "pai-pai", .ozh = "kru-ulo" },
        .{ .valor = 36, .kethari = "ti-vo-vo", .ozh = "kru-sab" },
        .{ .valor = 100, .kethari = "ra-mok-mok", .ozh = "ois-zu-zu" },
        .{
            .valor = 2015,
            .kethari = "ti-sel-ti-pai-pai",
            .ozh = "dav-zu-ois-ulo",
        },
        .{
            .valor = 9999,
            .kethari = "ti-ti-mok-ti-mok-sel",
            .ozh = "hev-hev-hev-hev",
        },
    };

    for (casos) |caso| {
        try std.testing.expectEqualStrings(
            caso.kethari,
            numeros.aLengua(
                cx,
                "kethari",
                caso.valor,
            ).?,
        );

        try std.testing.expectEqualStrings(
            caso.ozh,
            numeros.aLengua(
                cx,
                "ozh",
                caso.valor,
            ).?,
        );

        try std.testing.expectEqual(
            caso.valor,
            numeros.deLengua(
                cx,
                "kethari",
                caso.kethari,
            ).?,
        );

        try std.testing.expectEqual(
            caso.valor,
            numeros.deLengua(
                cx,
                "ozh",
                caso.ozh,
            ).?,
        );
    }

    std.debug.print(
        "AXF-03: {d} valores de referencia verificados en ambas lenguas\n",
        .{casos.len},
    );
}
test "AXF-04: identificacion y orden de revisiones" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    // Una base nueva todavía no tiene revisiones.
    try std.testing.expect(
        (try d.revisionActual()) == null,
    );

    // Registrar tres revisiones consecutivas.
    const r1 = try d.crearRevision(
        "manual_prueba.txt",
        "carga",
    );

    const r2 = try d.crearRevision(
        "correccion_a.txt",
        "carga",
    );

    const r3 = try d.crearRevision(
        "correccion_b.txt",
        "carga",
    );

    // El orden debe ser inequívoco.
    try std.testing.expect(r1 > 0);
    try std.testing.expect(r2 > r1);
    try std.testing.expect(r3 > r2);

    try std.testing.expectEqual(
        r3,
        (try d.revisionActual()).?,
    );

    // Verificar que las tres revisiones existen.
    try std.testing.expect(
        try d.existeRevision(r1),
    );

    try std.testing.expect(
        try d.existeRevision(r2),
    );

    try std.testing.expect(
        try d.existeRevision(r3),
    );

    try std.testing.expect(
        !(try d.existeRevision(0)),
    );

    // Verificar que las fechas fueron registradas.
    const f1 = (try d.fechaRevision(r1)).?;
    const f2 = (try d.fechaRevision(r2)).?;
    const f3 = (try d.fechaRevision(r3)).?;

    try std.testing.expectEqual(
        @as(usize, 23),
        f1.len,
    );

    try std.testing.expectEqual(
        @as(usize, 23),
        f2.len,
    );

    try std.testing.expectEqual(
        @as(usize, 23),
        f3.len,
    );

    try std.testing.expect(
        (try d.fechaRevision(0)) == null,
    );

    // Simular explícitamente fechas idénticas.
    try d.run(
        "UPDATE revisiones SET fecha=?",
        .{"2026-01-01 12:00:00.000"},
    );

    try std.testing.expectEqualStrings(
        (try d.fechaRevision(r1)).?,
        (try d.fechaRevision(r2)).?,
    );

    try std.testing.expectEqualStrings(
        (try d.fechaRevision(r2)).?,
        (try d.fechaRevision(r3)).?,
    );

    // Aunque coincidan las fechas, el orden se conserva.
    try std.testing.expect(r1 < r2);
    try std.testing.expect(r2 < r3);

    try std.testing.expectEqual(
        r3,
        (try d.revisionActual()).?,
    );
}
test "AXF-04: revisiones dentro de transacciones SQLite" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    const inicial = try d.crearRevision(
        "manual_prueba.txt",
        "carga",
    );

    // Simular una carga que posteriormente falla.
    try d.exec("BEGIN");

    const temporal = try d.crearRevision(
        "carga_invalida.txt",
        "carga",
    );

    try std.testing.expect(
        temporal > inicial,
    );

    try std.testing.expect(
        try d.existeRevision(temporal),
    );

    // Revertir la transacción.
    try d.exec("ROLLBACK");

    try std.testing.expect(
        !(try d.existeRevision(temporal)),
    );

    try std.testing.expectEqual(
        inicial,
        (try d.revisionActual()).?,
    );

    // Simular una carga válida.
    try d.exec("BEGIN");

    const confirmada = try d.crearRevision(
        "carga_valida.txt",
        "carga",
    );

    try d.exec("COMMIT");

    try std.testing.expect(
        confirmada > inicial,
    );

    try std.testing.expect(
        try d.existeRevision(confirmada),
    );

    try std.testing.expectEqual(
        confirmada,
        (try d.revisionActual()).?,
    );

    var q = try d.prep(
        "SELECT COUNT(*) FROM revisiones",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqual(
        @as(i64, 2),
        q.int(0),
    );
}
test "AXF-04: inicializacion de una base nueva" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    try std.testing.expect(
        try d.existeColumna(
            "lexico",
            "revision_desde",
        ),
    );

    try std.testing.expect(
        try d.existeColumna(
            "lexico",
            "revision_hasta",
        ),
    );

    try std.testing.expect(
        try d.existeColumna(
            "reglas",
            "revision_desde",
        ),
    );

    try std.testing.expect(
        try d.existeColumna(
            "reglas",
            "revision_hasta",
        ),
    );

    try std.testing.expect(
        try d.existeColumna(
            "preguntas",
            "revision_id",
        ),
    );

    // Una base vacía no necesita revisión de migración.
    try std.testing.expect(
        !(try d.tieneConocimiento()),
    );

    try std.testing.expect(
        (try d.revisionActual()) == null,
    );

    // Repetir la inicialización no genera revisiones.
    try d.inicializar();

    try std.testing.expect(
        (try d.revisionActual()) == null,
    );
}
test "AXF-04: migracion conserva conocimiento e historial anterior" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    // Simular el esquema anterior a AXF-04.
    try d.exec(
        "CREATE TABLE lexico (" ++
            "id INTEGER PRIMARY KEY," ++
            "clase TEXT NOT NULL," ++
            "es TEXT NOT NULL," ++
            "sentido TEXT NOT NULL DEFAULT ''," ++
            "kethari TEXT NOT NULL," ++
            "ozh TEXT NOT NULL," ++
            "desde TEXT NOT NULL," ++
            "hasta TEXT," ++
            "origen TEXT NOT NULL DEFAULT '')",
    );

    try d.exec(
        "CREATE TABLE reglas (" ++
            "id INTEGER PRIMARY KEY," ++
            "lengua TEXT NOT NULL," ++
            "clave TEXT NOT NULL," ++
            "valor TEXT NOT NULL," ++
            "desde TEXT NOT NULL," ++
            "hasta TEXT," ++
            "origen TEXT NOT NULL DEFAULT '')",
    );

    try d.exec(
        "CREATE TABLE preguntas (" ++
            "id INTEGER PRIMARY KEY," ++
            "fecha TEXT NOT NULL," ++
            "original TEXT NOT NULL," ++
            "normalizado TEXT NOT NULL DEFAULT ''," ++
            "corregido TEXT NOT NULL DEFAULT ''," ++
            "estado TEXT NOT NULL," ++
            "motivo TEXT NOT NULL DEFAULT ''," ++
            "arbol TEXT NOT NULL DEFAULT '')",
    );

    // Una versión histórica.
    try d.run(
        "INSERT INTO lexico(" ++
            "id,clase,es,sentido,kethari,ozh," ++
            "desde,hasta,origen) " ++
            "VALUES(?,?,?,?,?,?,?,?,?)",
        .{
            1,
            "noun",
            "tierra",
            "suelo",
            "teka",
            "mak",
            "2026-01-01 10:00:00",
            "2026-01-02 10:00:00",
            "manual_prueba.txt",
        },
    );

    // Una versión vigente.
    try d.run(
        "INSERT INTO lexico(" ++
            "id,clase,es,sentido,kethari,ozh," ++
            "desde,hasta,origen) " ++
            "VALUES(?,?,?,?,?,?,?,?,?)",
        .{
            2,
            "noun",
            "territorio reclamado",
            "",
            "teka",
            "",
            "2026-01-02 10:00:00",
            null,
            "correccion_prueba.txt",
        },
    );

    try d.run(
        "INSERT INTO reglas(" ++
            "id,lengua,clave,valor,desde,hasta,origen) " ++
            "VALUES(?,?,?,?,?,?,?)",
        .{
            1,
            "kethari",
            "numero.base",
            "6",
            "2026-01-01 10:00:00",
            null,
            "manual_prueba.txt",
        },
    );

    try d.run(
        "INSERT INTO preguntas(" ++
            "id,fecha,original,estado) VALUES(?,?,?,?)",
        .{
            1,
            "2026-01-01 12:00:00",
            "¿Dónde está la tierra?",
            "traducida",
        },
    );

    // Confirmar que la base todavía utiliza el esquema anterior.
    try std.testing.expect(
        !(try d.existeColumna(
            "lexico",
            "revision_desde",
        )),
    );

    // Ejecutar la inicialización y migración.
    try d.inicializar();

    const revision = (try d.revisionActual()).?;

    try std.testing.expect(revision > 0);

    // Verificar el tipo de revisión.
    {
        var q = try d.prep(
            "SELECT tipo FROM revisiones WHERE id=?",
        );
        defer q.done();

        try q.bind(.{revision});
        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            "migracion",
            q.txt(0),
        );
    }

    // La versión histórica debe permanecer intacta.
    {
        var q = try d.prep(
            "SELECT es,kethari,ozh,desde,hasta," ++
                "revision_desde,revision_hasta " ++
                "FROM lexico WHERE id=1",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            "tierra",
            q.txt(0),
        );

        try std.testing.expectEqualStrings(
            "teka",
            q.txt(1),
        );

        try std.testing.expectEqualStrings(
            "mak",
            q.txt(2),
        );

        try std.testing.expectEqualStrings(
            "2026-01-01 10:00:00",
            q.txt(3),
        );

        try std.testing.expectEqualStrings(
            "2026-01-02 10:00:00",
            q.txt(4),
        );

        // No inventar revisiones históricas.
        try std.testing.expect(q.isNull(5));
        try std.testing.expect(q.isNull(6));
    }

    // La versión vigente recibe la revisión de migración.
    {
        var q = try d.prep(
            "SELECT es,kethari,revision_desde," ++
                "revision_hasta,hasta " ++
                "FROM lexico WHERE id=2",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            "territorio reclamado",
            q.txt(0),
        );

        try std.testing.expectEqualStrings(
            "teka",
            q.txt(1),
        );

        try std.testing.expectEqual(
            revision,
            q.int(2),
        );

        try std.testing.expect(q.isNull(3));
        try std.testing.expect(q.isNull(4));
    }

    // Las reglas vigentes también reciben la revisión.
    {
        var q = try d.prep(
            "SELECT valor,revision_desde," ++
                "revision_hasta FROM reglas WHERE id=1",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            "6",
            q.txt(0),
        );

        try std.testing.expectEqual(
            revision,
            q.int(1),
        );

        try std.testing.expect(q.isNull(2));
    }

    // La pregunta anterior debe conservarse.
    {
        var q = try d.prep(
            "SELECT original,estado,fecha,revision_id " ++
                "FROM preguntas WHERE id=1",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            "¿Dónde está la tierra?",
            q.txt(0),
        );

        try std.testing.expectEqualStrings(
            "traducida",
            q.txt(1),
        );

        try std.testing.expectEqualStrings(
            "2026-01-01 12:00:00",
            q.txt(2),
        );

        try std.testing.expect(q.isNull(3));
    }

    // Comprobar la integridad de SQLite.
    {
        var q = try d.prep("PRAGMA integrity_check");
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            "ok",
            q.txt(0),
        );
    }
}
test "AXF-04: migracion idempotente del conocimiento" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(esquema);

    // Cargar el conocimiento utilizando el cargador actual.
    const carga_inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        carga_inicial.errores,
    );

    try std.testing.expect(
        try d.tieneConocimiento(),
    );

    // El cargador actual debe generar una revisión.
    try std.testing.expect(
        carga_inicial.revision != null,
    );

    try std.testing.expectEqual(
        carga_inicial.revision,
        try d.revisionActual(),
    );

    // Incorporar el conocimiento gramatical complementario
    // antes de simular una base anterior al versionamiento.
    try cargarReglasEs(&d);

    // Simular una base anterior al versionamiento.
    // Estas operaciones se realizan únicamente en memoria.
    try d.exec(
        "UPDATE lexico SET " ++
            "revision_desde=NULL,revision_hasta=NULL",
    );

    try d.exec(
        "UPDATE reglas SET " ++
            "revision_desde=NULL,revision_hasta=NULL",
    );

    // Eliminar las instantáneas creadas por el cargador
    // para simular una base anterior al versionamiento.
    try d.exec("DELETE FROM numeros_revision");
    try d.exec("DELETE FROM funcional_revision");
    try d.exec("DELETE FROM morfologia_revision");
    try d.exec("DELETE FROM plural_revision");
    try d.exec("DELETE FROM instantaneas");

    try d.exec("DELETE FROM revisiones");

    // Ahora existe conocimiento, pero no revisiones.
    try std.testing.expect(
        try d.tieneConocimiento(),
    );

    try std.testing.expect(
        (try d.revisionActual()) == null,
    );

    // Primera migración.
    try d.migrarVersionamiento();

    const revision = (try d.revisionActual()).?;

    try std.testing.expect(
        try d.existeInstantanea(revision),
    );

    // Repetir varias veces la inicialización.
    for (0..3) |_| {
        try d.inicializar();

        try std.testing.expectEqual(
            revision,
            (try d.revisionActual()).?,
        );
    }

    // Solo debe existir una revisión.
    {
        var q = try d.prep(
            "SELECT COUNT(*) FROM revisiones",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(0),
        );
    }

    // Todas las entradas léxicas vigentes deben
    // pertenecer a la revisión inicial.
    {
        var q = try d.prep(
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE hasta IS NULL AND " ++
                "(revision_desde IS NULL " ++
                "OR revision_desde<>?)",
        );
        defer q.done();

        try q.bind(.{revision});
        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 0),
            q.int(0),
        );
    }

    // Todas las reglas vigentes deben pertenecer
    // a la misma revisión.
    {
        var q = try d.prep(
            "SELECT COUNT(*) FROM reglas " ++
                "WHERE hasta IS NULL AND " ++
                "(revision_desde IS NULL " ++
                "OR revision_desde<>?)",
        );
        defer q.done();

        try q.bind(.{revision});
        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 0),
            q.int(0),
        );
    }

    // El traductor debe seguir funcionando.
    var sistema = try traductor.iniciar(&d);

    const resultado = try traductor.traducir(
        &sistema,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        resultado.estado,
    );

    try std.testing.expect(resultado.kethari.valida);
    try std.testing.expect(resultado.ozh.valida);

    try std.testing.expectEqualStrings(
        "anir mok-ra sorinesh korok",
        resultado.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "ʔoka ʔim zi ʔenka dav-sab ral",
        resultado.ozh.texto,
    );
}
test "AXF-04: carga efectiva y recarga sin nuevas revisiones" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expect(inicial.errores == 0);
    try std.testing.expect(inicial.nuevas > 0);

    const revision = inicial.revision orelse
        return error.RevisionNoDisponible;

    try std.testing.expectEqual(
        revision,
        (try d.revisionActual()).?,
    );

    {
        var q = try d.prep(
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE revision_desde IS NULL " ++
                "OR revision_desde<>?",
        );
        defer q.done();

        try q.bind(.{revision});
        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 0),
            q.int(0),
        );
    }

    {
        var q = try d.prep(
            "SELECT COUNT(*) FROM reglas " ++
                "WHERE revision_desde IS NULL " ++
                "OR revision_desde<>?",
        );
        defer q.done();

        try q.bind(.{revision});
        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 0),
            q.int(0),
        );
    }

    const recarga = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expect(recarga.errores == 0);
    try std.testing.expect(recarga.nuevas == 0);
    try std.testing.expect(recarga.corregidas == 0);
    try std.testing.expect(recarga.senales == 0);
    try std.testing.expect(recarga.iguales > 0);

    try std.testing.expect(recarga.revision == null);

    try std.testing.expectEqual(
        revision,
        (try d.revisionActual()).?,
    );

    var q = try d.prep(
        "SELECT COUNT(*) FROM revisiones",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqual(
        @as(i64, 1),
        q.int(0),
    );
}
test "AXF-04: correccion lexica con intervalos de revision" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const r1 = inicial.revision orelse
        return error.RevisionNoDisponible;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "correccion.txt",
        .data = "CORRECCION|kethari|teka|tierra|territorio reclamado\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "correccion.txt",
    );
    defer std.testing.allocator.free(ruta);

    const correccion = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(correccion.errores == 0);
    try std.testing.expect(correccion.corregidas > 0);

    const r2 = correccion.revision orelse
        return error.RevisionNoDisponible;

    try std.testing.expect(r2 > r1);

    // La versión original debe conservarse.
    {
        var q = try d.prep(
            "SELECT revision_desde,revision_hasta," ++
                "desde,hasta FROM lexico " ++
                "WHERE es='tierra' AND kethari='teka' " ++
                "AND ozh='mak'",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqual(r1, q.int(0));
        try std.testing.expectEqual(r2, q.int(1));

        try std.testing.expectEqualStrings(
            (try d.fechaRevision(r1)).?,
            q.txt(2),
        );

        try std.testing.expectEqualStrings(
            (try d.fechaRevision(r2)).?,
            q.txt(3),
        );
    }

    // El significado tierra/suelo conserva su equivalente Ozh.
    {
        var q = try d.prep(
            "SELECT kethari,ozh,revision_desde," ++
                "revision_hasta FROM lexico " ++
                "WHERE es='tierra' " ++
                "AND sentido='suelo' " ++
                "AND clase='noun' " ++
                "AND hasta IS NULL",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings("", q.txt(0));
        try std.testing.expectEqualStrings("mak", q.txt(1));
        try std.testing.expectEqual(r2, q.int(2));
        try std.testing.expect(q.isNull(3));

        // No deben existir versiones vigentes duplicadas
        // para el mismo significado.
        try std.testing.expect(!(try q.step()));
    }

    // El significado nuevo pertenece a la nueva revisión.
    {
        var q = try d.prep(
            "SELECT kethari,ozh,revision_desde," ++
                "revision_hasta FROM lexico " ++
                "WHERE es='territorio reclamado' " ++
                "AND hasta IS NULL",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings("teka", q.txt(0));
        try std.testing.expectEqualStrings("", q.txt(1));
        try std.testing.expectEqual(r2, q.int(2));
        try std.testing.expect(q.isNull(3));
    }

    // Recargar la misma corrección no crea una revisión.
    const repetida = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(repetida.errores == 0);
    try std.testing.expect(repetida.revision == null);

    try std.testing.expectEqual(
        r2,
        (try d.revisionActual()).?,
    );
}
test "AXF-04: versiones consecutivas de una regla" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const r1 = inicial.revision.?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "regla_a.txt",
        .data = "REGLA|es|numero.maximo|5000\n",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "regla_b.txt",
        .data = "REGLA|es|numero.maximo|7500\n",
    });

    const ruta_a = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "regla_a.txt",
    );
    defer std.testing.allocator.free(ruta_a);

    const ruta_b = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "regla_b.txt",
    );
    defer std.testing.allocator.free(ruta_b);

    const a = try carga.cargarArchivo(&d, ruta_a);
    const b = try carga.cargarArchivo(&d, ruta_b);

    try std.testing.expect(a.errores == 0);
    try std.testing.expect(b.errores == 0);

    const r2 = a.revision.?;
    const r3 = b.revision.?;

    try std.testing.expect(r2 > r1);
    try std.testing.expect(r3 > r2);

    // Simular fechas de revisión idénticas.
    try d.run(
        "UPDATE revisiones SET fecha=?",
        .{"2026-01-01 12:00:00.000"},
    );

    const Caso = struct {
        revision: i64,
        valor: []const u8,
    };

    const casos = [_]Caso{
        .{ .revision = r1, .valor = "9999" },
        .{ .revision = r2, .valor = "5000" },
        .{ .revision = r3, .valor = "7500" },
    };

    for (casos) |caso| {
        var q = try d.prep(
            "SELECT valor FROM reglas " ++
                "WHERE lengua='es' " ++
                "AND clave='numero.maximo' " ++
                "AND revision_desde<=? " ++
                "AND (revision_hasta IS NULL " ++
                "OR revision_hasta>?)",
        );
        defer q.done();

        try q.bind(.{
            caso.revision,
            caso.revision,
        });

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            caso.valor,
            q.txt(0),
        );

        // Debe existir exactamente una versión vigente.
        try std.testing.expect(!(try q.step()));
    }

    // Una versión antigua no debe reactivarse por recarga.
    const recarga = try carga.cargarArchivo(
        &d,
        ruta_a,
    );

    try std.testing.expect(recarga.errores == 0);
    try std.testing.expect(recarga.revision == null);

    try std.testing.expectEqual(
        r3,
        (try d.revisionActual()).?,
    );
}
test "AXF-04: instantanea completa del conocimiento auxiliar" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expect(inicial.errores == 0);

    const revision = inicial.revision.?;

    try std.testing.expect(
        try d.existeInstantanea(revision),
    );

    const Caso = struct {
        actual: []const u8,
        historica: []const u8,
        columnas: []const u8,
    };

    const casos = [_]Caso{
        .{
            .actual = "numeros",
            .historica = "numeros_revision",
            .columnas = "lengua,valor,palabra",
        },
        .{
            .actual = "es_funcional",
            .historica = "funcional_revision",
            .columnas = "palabra,categoria,valor",
        },
        .{
            .actual = "morfologia",
            .historica = "morfologia_revision",
            .columnas = "tipo,forma,lema,tiempo,persona,numero,acento",
        },
        .{
            .actual = "plural_es",
            .historica = "plural_revision",
            .columnas = "fin,quita,anade,orden",
        },
    };

    for (casos) |caso| {
        const sql = try std.fmt.allocPrint(
            std.testing.allocator,
            "SELECT " ++
                "(SELECT COUNT(*) FROM {s})," ++
                "(SELECT COUNT(*) FROM {s} " ++
                "WHERE revision_id=?)",
            .{
                caso.actual,
                caso.historica,
            },
        );
        defer std.testing.allocator.free(sql);

        {
            var q = try d.prep(sql);
            defer q.done();

            try q.bind(.{revision});
            try std.testing.expect(try q.step());

            const actuales = q.int(0);
            const historicos = q.int(1);

            try std.testing.expect(actuales > 0);

            try std.testing.expectEqual(
                actuales,
                historicos,
            );
        }

        // Comparar también los valores, no solo cantidades.
        const comparar = try std.fmt.allocPrint(
            std.testing.allocator,
            "SELECT COUNT(*) FROM (" ++
                "SELECT {s} FROM {s} EXCEPT " ++
                "SELECT {s} FROM {s} WHERE revision_id=?" ++
                ")",
            .{
                caso.columnas,
                caso.actual,
                caso.columnas,
                caso.historica,
            },
        );
        defer std.testing.allocator.free(comparar);

        var q = try d.prep(comparar);
        defer q.done();

        try q.bind(.{revision});
        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 0),
            q.int(0),
        );
    }
}
test "AXF-04: conservacion de numeros historicos" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const r1 = inicial.revision.?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    // Dato sintético para comprobar el versionamiento.
    try tmp.dir.writeFile(.{
        .sub_path = "numero_actualizado.txt",
        .data = "NUM|kethari|2|ti\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "numero_actualizado.txt",
    );
    defer std.testing.allocator.free(ruta);

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(cambio.errores == 0);

    const r2 = cambio.revision.?;

    try std.testing.expect(r2 > r1);

    try std.testing.expect(
        try d.existeInstantanea(r1),
    );

    try std.testing.expect(
        try d.existeInstantanea(r2),
    );

    // Recuperar el valor anterior.
    {
        var q = try d.prep(
            "SELECT valor FROM numeros_revision " ++
                "WHERE revision_id=? " ++
                "AND lengua='kethari' AND palabra='ti'",
        );
        defer q.done();

        try q.bind(.{r1});
        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(0),
        );
    }

    // Recuperar el valor actualizado.
    {
        var q = try d.prep(
            "SELECT valor FROM numeros_revision " ++
                "WHERE revision_id=? " ++
                "AND lengua='kethari' AND palabra='ti'",
        );
        defer q.done();

        try q.bind(.{r2});
        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 2),
            q.int(0),
        );
    }

    // Comprobar el conocimiento vigente.
    {
        var q = try d.prep(
            "SELECT valor FROM numeros " ++
                "WHERE lengua='kethari' AND palabra='ti'",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 2),
            q.int(0),
        );
    }

    // Una recarga idéntica no genera otra instantánea.
    const repetida = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(repetida.errores == 0);
    try std.testing.expect(repetida.revision == null);

    var q = try d.prep(
        "SELECT COUNT(*) FROM instantaneas",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqual(
        @as(i64, 2),
        q.int(0),
    );
}
test "AXF-04: carga invalida revierte revision y conocimiento" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const revision = inicial.revision.?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "carga_invalida.txt",
        .data = "REGLA|es|numero.maximo|5000\n" ++
            "NUM|kethari|2|ti\n" ++
            "CORRECCION|kethari|teka|tierra|territorio reclamado\n" ++
            "DIRECTIVA|invalida\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "carga_invalida.txt",
    );
    defer std.testing.allocator.free(ruta);

    const resultado = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(resultado.errores > 0);

    try std.testing.expect(
        resultado.revision == null,
    );

    try std.testing.expectEqual(
        revision,
        (try d.revisionActual()).?,
    );

    // La regla debe conservar su valor original.
    {
        var q = try d.prep(
            "SELECT valor FROM reglas " ++
                "WHERE lengua='es' " ++
                "AND clave='numero.maximo' " ++
                "AND hasta IS NULL",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            "9999",
            q.txt(0),
        );
    }

    // El número debe conservar su valor original.
    {
        var q = try d.prep(
            "SELECT valor FROM numeros " ++
                "WHERE lengua='kethari' " ++
                "AND palabra='ti'",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(0),
        );
    }

    // La corrección léxica tampoco debe persistir.
    {
        var q = try d.prep(
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE es='tierra' " ++
                "AND sentido='suelo' " ++
                "AND kethari='teka' " ++
                "AND ozh='mak' AND hasta IS NULL",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(0),
        );
    }

    // Solo debe existir la revisión inicial.
    {
        var q = try d.prep(
            "SELECT COUNT(*) FROM revisiones",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(0),
        );
    }

    // Solo debe existir la instantánea inicial.
    {
        var q = try d.prep(
            "SELECT COUNT(*) FROM instantaneas",
        );
        defer q.done();

        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(0),
        );
    }

    // No deben existir referencias inválidas.
    {
        var q = try d.prep(
            "PRAGMA foreign_key_check",
        );
        defer q.done();

        try std.testing.expect(!(try q.step()));
    }
}
test "AXF-04: instantanea vacia identificable" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    try d.exec("BEGIN");
    errdefer d.exec("ROLLBACK") catch {};

    const revision = try d.crearRevision(
        "prueba de instantanea vacia",
        "carga",
    );

    try std.testing.expect(
        !(try d.existeInstantanea(revision)),
    );

    try d.guardarInstantanea(revision);

    try d.exec("COMMIT");

    try std.testing.expect(
        try d.existeInstantanea(revision),
    );

    var q = try d.prep(
        "SELECT " ++
            "(SELECT COUNT(*) FROM numeros_revision) + " ++
            "(SELECT COUNT(*) FROM funcional_revision) + " ++
            "(SELECT COUNT(*) FROM morfologia_revision) + " ++
            "(SELECT COUNT(*) FROM plural_revision)",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqual(
        @as(i64, 0),
        q.int(0),
    );

    // Una revisión inexistente no tiene instantánea.
    try std.testing.expect(
        !(try d.existeInstantanea(0)),
    );
}
test "AXF-04: reconstruccion historica del lexico" {
    const Ctx = @import("ctx.zig").Ctx;

    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const r1 = inicial.revision.?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "correccion.txt",
        .data = "CORRECCION|kethari|teka|tierra|territorio reclamado\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "correccion.txt",
    );
    defer std.testing.allocator.free(ruta);

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(cambio.errores == 0);

    const r2 = cambio.revision.?;

    const anterior = try Ctx.cargarRevision(
        &d,
        r1,
    );

    const posterior = try Ctx.cargarRevision(
        &d,
        r2,
    );

    const vigente = try Ctx.cargar(&d);

    try std.testing.expectEqual(
        @as(?i64, r1),
        anterior.revision,
    );

    try std.testing.expectEqual(
        @as(?i64, r2),
        posterior.revision,
    );

    try std.testing.expectEqual(
        @as(?i64, r2),
        vigente.revision,
    );

    var anterior_correcto = false;

    for (anterior.lex) |entrada| {
        if (std.mem.eql(u8, entrada.es, "tierra") and
            std.mem.eql(u8, entrada.sentido, "suelo") and
            std.mem.eql(u8, entrada.keth, "teka") and
            std.mem.eql(u8, entrada.ozh, "mak"))
        {
            anterior_correcto = true;
        }
    }

    try std.testing.expect(anterior_correcto);

    var tierra_ozh = false;
    var territorio_keth = false;

    for (posterior.lex) |entrada| {
        if (std.mem.eql(u8, entrada.es, "tierra") and
            std.mem.eql(u8, entrada.sentido, "suelo"))
        {
            try std.testing.expectEqualStrings(
                "",
                entrada.keth,
            );

            try std.testing.expectEqualStrings(
                "mak",
                entrada.ozh,
            );

            tierra_ozh = true;
        }

        if (std.mem.eql(
            u8,
            entrada.es,
            "territorio reclamado",
        )) {
            try std.testing.expectEqualStrings(
                "teka",
                entrada.keth,
            );

            try std.testing.expectEqualStrings(
                "",
                entrada.ozh,
            );

            territorio_keth = true;
        }
    }

    try std.testing.expect(tierra_ozh);
    try std.testing.expect(territorio_keth);

    // El contexto vigente y el último histórico
    // deben recuperar las mismas entradas.
    try std.testing.expectEqual(
        vigente.lex.len,
        posterior.lex.len,
    );

    for (vigente.lex, posterior.lex) |a, b| {
        try std.testing.expectEqual(a.id, b.id);
        try std.testing.expectEqualStrings(a.es, b.es);
        try std.testing.expectEqualStrings(a.keth, b.keth);
        try std.testing.expectEqualStrings(a.ozh, b.ozh);
    }
}
test "AXF-04: reconstruccion de reglas y numeros historicos" {
    const Ctx = @import("ctx.zig").Ctx;

    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const r1 = inicial.revision.?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "actualizacion.txt",
        .data = "REGLA|es|numero.maximo|5000\n" ++
            "NUM|kethari|2|ti\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "actualizacion.txt",
    );
    defer std.testing.allocator.free(ruta);

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(cambio.errores == 0);

    const r2 = cambio.revision.?;

    const anterior = try Ctx.cargarRevision(
        &d,
        r1,
    );

    const posterior = try Ctx.cargarRevision(
        &d,
        r2,
    );

    try std.testing.expectEqual(
        @as(?u32, 9999),
        anterior.numeroMaximo(),
    );

    try std.testing.expectEqual(
        @as(?u32, 5000),
        posterior.numeroMaximo(),
    );

    try std.testing.expectEqual(
        @as(?u32, 1),
        anterior.valorDigito("kethari", "ti"),
    );

    try std.testing.expectEqual(
        @as(?u32, 2),
        posterior.valorDigito("kethari", "ti"),
    );

    // Las tablas auxiliares no modificadas
    // deben conservar su contenido.
    try std.testing.expectEqual(
        anterior.morfo.len,
        posterior.morfo.len,
    );

    try std.testing.expectEqual(
        anterior.fun.len,
        posterior.fun.len,
    );

    try std.testing.expectEqual(
        anterior.plural.len,
        posterior.plural.len,
    );

    for (anterior.plural, posterior.plural) |a, b| {
        try std.testing.expectEqualStrings(a.fin, b.fin);
        try std.testing.expectEqualStrings(a.quita, b.quita);
        try std.testing.expectEqualStrings(a.anade, b.anade);
    }
}
test "AXF-04: preguntas asociadas a su revision real" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    try std.testing.expect(inicial.revision != null);

    try cargarReglasEs(&d);

    // La revisión inicial del procesamiento incluye
    // el manual y las reglas complementarias del español.
    const r1 = (try d.revisionActual()).?;

    try std.testing.expect(
        r1 > inicial.revision.?,
    );

    var sistema_anterior = try traductor.iniciar(&d);

    const primera = try traductor.traducir(
        &sistema_anterior,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        primera.estado,
    );

    try std.testing.expectEqual(
        @as(?i64, r1),
        primera.revision,
    );

    try std.testing.expectEqualStrings(
        "anir mok-ra sorinesh korok",
        primera.kethari.texto,
    );

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "regla_actualizada.txt",
        .data = "REGLA|kethari|orden.afirmativa|V S O\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "regla_actualizada.txt",
    );
    defer std.testing.allocator.free(ruta);

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(cambio.errores == 0);

    const r2 = cambio.revision.?;

    // El contexto anterior sigue utilizando
    // el conocimiento de la revisión inicial.
    const segunda = try traductor.traducir(
        &sistema_anterior,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    try std.testing.expectEqual(
        @as(?i64, r1),
        segunda.revision,
    );

    try std.testing.expectEqualStrings(
        primera.kethari.texto,
        segunda.kethari.texto,
    );

    // Un contexto nuevo incorpora la revisión nueva.
    var sistema_nuevo = try traductor.iniciar(&d);

    const tercera = try traductor.traducir(
        &sistema_nuevo,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        tercera.estado,
    );

    try std.testing.expectEqual(
        @as(?i64, r2),
        tercera.revision,
    );

    try std.testing.expectEqualStrings(
        "korok anir mok-ra sorinesh",
        tercera.kethari.texto,
    );

    const Caso = struct {
        pregunta: i64,
        revision: i64,
    };

    const casos = [_]Caso{
        .{ .pregunta = primera.id, .revision = r1 },
        .{ .pregunta = segunda.id, .revision = r1 },
        .{ .pregunta = tercera.id, .revision = r2 },
    };

    for (casos) |caso| {
        var q = try d.prep(
            "SELECT revision_id,fecha FROM preguntas " ++
                "WHERE id=?",
        );
        defer q.done();

        try q.bind(.{caso.pregunta});

        try std.testing.expect(try q.step());

        try std.testing.expectEqual(
            caso.revision,
            q.int(0),
        );

        try std.testing.expectEqual(
            @as(usize, 23),
            q.txt(1).len,
        );
    }
}
test "AXF-04: rechazo de contextos historicos incompletos" {
    const Ctx = @import("ctx.zig").Ctx;

    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    // Una revisión inexistente debe rechazarse.
    try std.testing.expectError(
        error.RevisionNoDisponible,
        Ctx.cargarRevision(&d, 0),
    );

    // Crear una revisión sin instantánea.
    const revision = try d.crearRevision(
        "prueba de contexto incompleto",
        "carga",
    );

    try std.testing.expectError(
        error.InstantaneaNoDisponible,
        Ctx.cargarRevision(&d, revision),
    );

    // Completar la instantánea.
    try d.exec("BEGIN");
    errdefer d.exec("ROLLBACK") catch {};

    try d.guardarInstantanea(revision);

    try d.exec("COMMIT");

    // Ahora la revisión puede reconstruirse.
    const cx = try Ctx.cargarRevision(
        &d,
        revision,
    );

    try std.testing.expectEqual(
        @as(?i64, revision),
        cx.revision,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        cx.lex.len,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        cx.nums.len,
    );
}
test "AXF-04: consolidacion de reglas dentro de una revision" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    const r1 = inicial.revision.?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "reglas.txt",
        .data =
        \\REGLA|es|numero.maximo|5000
        \\REGLA|es|numero.maximo|7500
        ,
    });

    const ruta = try tmp.dir.realpathAlloc(
        u.alloc(),
        "reglas.txt",
    );

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    const r2 = cambio.revision.?;

    try std.testing.expect(r2 > r1);

    // La regla debe tener únicamente dos versiones.
    var q = try d.prep(
        "SELECT valor,revision_desde,revision_hasta " ++
            "FROM reglas WHERE lengua='es' " ++
            "AND clave='numero.maximo' " ++
            "ORDER BY revision_desde",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "9999",
        q.txt(0),
    );

    try std.testing.expectEqual(
        r1,
        q.int(1),
    );

    try std.testing.expectEqual(
        r2,
        q.int(2),
    );

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "7500",
        q.txt(0),
    );

    try std.testing.expectEqual(
        r2,
        q.int(1),
    );

    try std.testing.expect(q.isNull(2));

    try std.testing.expect(!(try q.step()));

    // No deben existir intervalos inválidos.
    var invalidos = try d.prep(
        "SELECT COUNT(*) FROM reglas " ++
            "WHERE revision_hasta IS NOT NULL " ++
            "AND revision_hasta<=revision_desde",
    );
    defer invalidos.done();

    try std.testing.expect(
        try invalidos.step(),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        invalidos.int(0),
    );

    try std.testing.expect(
        try d.existeInstantanea(r2),
    );
}
test "AXF-04: consolidacion del lexico dentro de una revision" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "inicial.txt",
        .data =
        \\LEX|noun|concepto de prueba|testa|testo|prueba
        ,
    });

    const ruta_inicial = try tmp.dir.realpathAlloc(
        u.alloc(),
        "inicial.txt",
    );

    const inicial = try carga.cargarArchivo(
        &d,
        ruta_inicial,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    const r1 = inicial.revision.?;

    try tmp.dir.writeFile(.{
        .sub_path = "cambios.txt",
        .data =
        \\LEX|noun|concepto de prueba|testb|testo|prueba
        \\LEX|noun|concepto de prueba|testc|testo|prueba
        ,
    });

    const ruta_cambios = try tmp.dir.realpathAlloc(
        u.alloc(),
        "cambios.txt",
    );

    const cambios = try carga.cargarArchivo(
        &d,
        ruta_cambios,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambios.errores,
    );

    const r2 = cambios.revision.?;

    try std.testing.expect(r2 > r1);

    var q = try d.prep(
        "SELECT kethari,ozh," ++
            "revision_desde,revision_hasta " ++
            "FROM lexico " ++
            "WHERE es='concepto de prueba' " ++
            "AND sentido='prueba' " ++
            "AND clase='noun' " ++
            "ORDER BY revision_desde",
    );
    defer q.done();

    // Versión histórica.
    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "testa",
        q.txt(0),
    );

    try std.testing.expectEqualStrings(
        "testo",
        q.txt(1),
    );

    try std.testing.expectEqual(
        r1,
        q.int(2),
    );

    try std.testing.expectEqual(
        r2,
        q.int(3),
    );

    // Versión definitiva.
    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "testc",
        q.txt(0),
    );

    try std.testing.expectEqualStrings(
        "testo",
        q.txt(1),
    );

    try std.testing.expectEqual(
        r2,
        q.int(2),
    );

    try std.testing.expect(q.isNull(3));

    // No debe existir una tercera versión.
    try std.testing.expect(!(try q.step()));

    var invalidos = try d.prep(
        "SELECT COUNT(*) FROM lexico " ++
            "WHERE revision_hasta IS NOT NULL " ++
            "AND revision_hasta<=revision_desde",
    );
    defer invalidos.done();

    try std.testing.expect(
        try invalidos.step(),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        invalidos.int(0),
    );

    try std.testing.expect(
        try d.existeInstantanea(r2),
    );
}
test "AXF-04: correcciones lexicas consecutivas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "inicial.txt",
        .data = "LEX|noun|concepto inicial|testa|testo|\n",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "correccion1.txt",
        .data = "CORRECCION|kethari|testa|concepto inicial|concepto intermedio\n",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "correccion2.txt",
        .data = "CORRECCION|kethari|testa|concepto intermedio|concepto definitivo\n",
    });

    const ruta0 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "inicial.txt",
    );

    const ruta1 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "correccion1.txt",
    );

    const ruta2 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "correccion2.txt",
    );

    const inicial = try carga.cargarArchivo(&d, ruta0);
    const cambio1 = try carga.cargarArchivo(&d, ruta1);
    const cambio2 = try carga.cargarArchivo(&d, ruta2);

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio1.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio2.errores,
    );

    const r1 = inicial.revision.?;
    const r2 = cambio1.revision.?;
    const r3 = cambio2.revision.?;

    try std.testing.expect(r1 < r2);
    try std.testing.expect(r2 < r3);

    var q = try d.prep(
        "SELECT es,revision_desde,revision_hasta " ++
            "FROM lexico WHERE kethari='testa' " ++
            "ORDER BY revision_desde",
    );
    defer q.done();

    try std.testing.expect(try q.step());
    try std.testing.expectEqualStrings(
        "concepto inicial",
        q.txt(0),
    );
    try std.testing.expectEqual(r1, q.int(1));
    try std.testing.expectEqual(r2, q.int(2));

    try std.testing.expect(try q.step());
    try std.testing.expectEqualStrings(
        "concepto intermedio",
        q.txt(0),
    );
    try std.testing.expectEqual(r2, q.int(1));
    try std.testing.expectEqual(r3, q.int(2));

    try std.testing.expect(try q.step());
    try std.testing.expectEqualStrings(
        "concepto definitivo",
        q.txt(0),
    );
    try std.testing.expectEqual(r3, q.int(1));
    try std.testing.expect(q.isNull(2));

    try std.testing.expect(!(try q.step()));

    var registro = try d.prep(
        "SELECT revision_id FROM correcciones_lexicas " ++
            "ORDER BY revision_id",
    );
    defer registro.done();

    try std.testing.expect(try registro.step());
    try std.testing.expectEqual(r2, registro.int(0));

    try std.testing.expect(try registro.step());
    try std.testing.expectEqual(r3, registro.int(0));

    try std.testing.expect(!(try registro.step()));
}
test "AXF-04: recarga de correcciones lexicas anteriores" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "inicial.txt",
        .data = "LEX|noun|concepto inicial|testa|testo|\n",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "correccion1.txt",
        .data = "CORRECCION|kethari|testa|concepto inicial|concepto intermedio\n",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "correccion2.txt",
        .data = "CORRECCION|kethari|testa|concepto intermedio|concepto definitivo\n",
    });

    const ruta0 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "inicial.txt",
    );

    const ruta1 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "correccion1.txt",
    );

    const ruta2 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "correccion2.txt",
    );

    const inicial = try carga.cargarArchivo(&d, ruta0);
    const cambio1 = try carga.cargarArchivo(&d, ruta1);
    const cambio2 = try carga.cargarArchivo(&d, ruta2);

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio1.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio2.errores,
    );

    const ultima = cambio2.revision.?;

    // Recargar el conocimiento inicial.
    const recarga0 = try carga.cargarArchivo(&d, ruta0);

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga0.errores,
    );
    try std.testing.expectEqual(
        @as(u32, 1),
        recarga0.iguales,
    );
    try std.testing.expect(recarga0.revision == null);

    // Recargar una corrección cuyo resultado
    // ya no está vigente.
    const recarga1 = try carga.cargarArchivo(&d, ruta1);

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga1.errores,
    );
    try std.testing.expectEqual(
        @as(u32, 1),
        recarga1.iguales,
    );
    try std.testing.expect(recarga1.revision == null);

    // Recargar también la corrección más reciente.
    const recarga2 = try carga.cargarArchivo(&d, ruta2);

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga2.errores,
    );
    try std.testing.expectEqual(
        @as(u32, 1),
        recarga2.iguales,
    );
    try std.testing.expect(recarga2.revision == null);

    try std.testing.expectEqual(
        @as(?i64, ultima),
        try d.revisionActual(),
    );

    var q = try d.prep(
        "SELECT es FROM lexico " ++
            "WHERE kethari='testa' AND hasta IS NULL",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "concepto definitivo",
        q.txt(0),
    );

    try std.testing.expect(!(try q.step()));

    var registro = try d.prep(
        "SELECT COUNT(*) FROM correcciones_lexicas",
    );
    defer registro.done();

    try std.testing.expect(try registro.step());

    try std.testing.expectEqual(
        @as(i64, 2),
        registro.int(0),
    );
}
test "AXF-04: rollback del registro de correcciones lexicas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "inicial.txt",
        .data = "LEX|noun|concepto inicial|testa|testo|\n",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "invalido.txt",
        .data =
        \\CORRECCION|kethari|testa|concepto inicial|concepto nuevo
        \\DIRECTIVA|invalida
        ,
    });

    const ruta0 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "inicial.txt",
    );

    const ruta1 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "invalido.txt",
    );

    const inicial = try carga.cargarArchivo(&d, ruta0);

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    const revision = inicial.revision.?;

    const resultado = try carga.cargarArchivo(
        &d,
        ruta1,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        resultado.errores,
    );

    try std.testing.expect(resultado.revision == null);

    try std.testing.expectEqual(
        @as(?i64, revision),
        try d.revisionActual(),
    );

    var registro = try d.prep(
        "SELECT COUNT(*) FROM correcciones_lexicas",
    );
    defer registro.done();

    try std.testing.expect(try registro.step());

    try std.testing.expectEqual(
        @as(i64, 0),
        registro.int(0),
    );

    var q = try d.prep(
        "SELECT es FROM lexico " ++
            "WHERE kethari='testa' AND hasta IS NULL",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "concepto inicial",
        q.txt(0),
    );

    try std.testing.expect(!(try q.step()));
}
test "AXF-04: recarga de numeros historicos" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "inicial.txt",
        .data = "NUM|kethari|1|ti\n",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "actualizacion.txt",
        .data = "NUM|kethari|2|ti\n",
    });

    const ruta0 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "inicial.txt",
    );

    const ruta1 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "actualizacion.txt",
    );

    const inicial = try carga.cargarArchivo(
        &d,
        ruta0,
    );

    const cambio = try carga.cargarArchivo(
        &d,
        ruta1,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    const r1 = inicial.revision.?;
    const r2 = cambio.revision.?;

    try std.testing.expect(r2 > r1);

    // Recargar el archivo antiguo.
    const recarga = try carga.cargarArchivo(
        &d,
        ruta0,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        recarga.iguales,
    );

    try std.testing.expect(
        recarga.revision == null,
    );

    try std.testing.expectEqual(
        @as(?i64, r2),
        try d.revisionActual(),
    );

    // El valor vigente debe continuar siendo 2.
    var q = try d.prep(
        "SELECT valor FROM numeros " ++
            "WHERE lengua='kethari' " ++
            "AND palabra='ti'",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqual(
        @as(i64, 2),
        q.int(0),
    );

    try std.testing.expect(!(try q.step()));

    // Comprobar los valores históricos.
    var h = try d.prep(
        "SELECT revision_id,valor " ++
            "FROM numeros_revision " ++
            "WHERE lengua='kethari' " ++
            "AND palabra='ti' " ++
            "ORDER BY revision_id",
    );
    defer h.done();

    try std.testing.expect(try h.step());
    try std.testing.expectEqual(r1, h.int(0));
    try std.testing.expectEqual(
        @as(i64, 1),
        h.int(1),
    );

    try std.testing.expect(try h.step());
    try std.testing.expectEqual(r2, h.int(0));
    try std.testing.expectEqual(
        @as(i64, 2),
        h.int(1),
    );

    try std.testing.expect(!(try h.step()));
}
test "AXF-04: recarga de funcionales historicos" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "inicial.txt",
        .data = "FUN|prueba|adv|pasado\n",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "actualizacion.txt",
        .data = "FUN|prueba|adv|futuro\n",
    });

    const ruta0 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "inicial.txt",
    );

    const ruta1 = try tmp.dir.realpathAlloc(
        u.alloc(),
        "actualizacion.txt",
    );

    const inicial = try carga.cargarArchivo(
        &d,
        ruta0,
    );

    const cambio = try carga.cargarArchivo(
        &d,
        ruta1,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    const r1 = inicial.revision.?;
    const r2 = cambio.revision.?;

    try std.testing.expect(r2 > r1);

    // Recargar la configuracion anterior.
    const recarga = try carga.cargarArchivo(
        &d,
        ruta0,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        recarga.iguales,
    );

    try std.testing.expect(
        recarga.revision == null,
    );

    try std.testing.expectEqual(
        @as(?i64, r2),
        try d.revisionActual(),
    );

    // Comprobar el valor vigente.
    var q = try d.prep(
        "SELECT valor FROM es_funcional " ++
            "WHERE palabra='prueba' " ++
            "AND categoria='adv'",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "futuro",
        q.txt(0),
    );

    try std.testing.expect(!(try q.step()));

    // Comprobar las instantaneas historicas.
    var h = try d.prep(
        "SELECT revision_id,valor " ++
            "FROM funcional_revision " ++
            "WHERE palabra='prueba' " ++
            "AND categoria='adv' " ++
            "ORDER BY revision_id",
    );
    defer h.done();

    try std.testing.expect(try h.step());

    try std.testing.expectEqual(
        r1,
        h.int(0),
    );

    try std.testing.expectEqualStrings(
        "pasado",
        h.txt(1),
    );

    try std.testing.expect(try h.step());

    try std.testing.expectEqual(
        r2,
        h.int(0),
    );

    try std.testing.expectEqualStrings(
        "futuro",
        h.txt(1),
    );

    try std.testing.expect(!(try h.step()));
}
test "AXF-04: recarga del manual conserva cambios auxiliares" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const inicial = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    const r1 = inicial.revision.?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "actualizacion.txt",
        .data = "NUM|kethari|2|ti\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        u.alloc(),
        "actualizacion.txt",
    );

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    const r2 = cambio.revision.?;

    try std.testing.expect(r2 > r1);

    // Volver a cargar el manual original.
    const recarga = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga.nuevas,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        recarga.corregidas,
    );

    try std.testing.expect(
        recarga.revision == null,
    );

    try std.testing.expectEqual(
        @as(?i64, r2),
        try d.revisionActual(),
    );

    var q = try d.prep(
        "SELECT valor FROM numeros " ++
            "WHERE lengua='kethari' " ++
            "AND palabra='ti'",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqual(
        @as(i64, 2),
        q.int(0),
    );

    // Solo deben existir dos revisiones confirmadas.
    var revisiones = try d.prep(
        "SELECT COUNT(*) FROM revisiones",
    );
    defer revisiones.done();

    try std.testing.expect(
        try revisiones.step(),
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        revisiones.int(0),
    );
}
test "AXF-04: formatos de fecha validos" {
    const fechas = [_][]const u8{
        "2026-12-01",
        "2026-12-01 05:16:03",
        "2026-12-01 05:16:03.513",
        "2028-02-29",
        "2000-02-29",
        "2026-01-01 00:00:00.000",
        "2026-12-31 23:59:59.999",
    };

    for (fechas) |fecha| {
        try std.testing.expect(
            cli.fechaValida(fecha),
        );
    }
}
test "AXF-04: rechazo de fechas invalidas" {
    const fechas = [_][]const u8{
        "",
        "abc",
        "2026",
        "2026-2-01",
        "2026/12/01",
        "0000-01-01",
        "2026-00-01",
        "2026-13-01",
        "2026-01-00",
        "2026-01-32",
        "2026-04-31",
        "2026-02-29",
        "2026-02-30",
        "1900-02-29",
        "2026-12-01 24:00:00",
        "2026-12-01 05:60:00",
        "2026-12-01 05:16:60",
        "2026-12-01 05:16",
        "2026-12-01 05:16:03.5",
        "2026-12-01 05:16:03.51a",
        "2026-12-01T05:16:03",
        "2026-12-01 05:16:03Z",
    };

    var fallos: usize = 0;

    for (fechas) |fecha| {
        if (cli.fechaValida(fecha)) {
            std.debug.print(
                "\nAXF-04: fecha invalida aceptada: \"{s}\" (longitud: {d})\n",
                .{ fecha, fecha.len },
            );

            fallos += 1;
        }
    }

    try std.testing.expectEqual(
        @as(usize, 0),
        fallos,
    );
}
test "AXF-04: limites temporales de consultas" {
    try std.testing.expectEqualStrings(
        "2026-12-01 23:59:59.999",
        cli.fechaHasta("2026-12-01").?,
    );

    try std.testing.expectEqualStrings(
        "2026-12-01 05:16:03.999",
        cli.fechaHasta(
            "2026-12-01 05:16:03",
        ).?,
    );

    try std.testing.expectEqualStrings(
        "2026-12-01 05:16:03.513",
        cli.fechaHasta(
            "2026-12-01 05:16:03.513",
        ).?,
    );

    try std.testing.expectEqualStrings(
        "2026-12-01 00:00:00",
        cli.fechaDesde("2026-12-01").?,
    );

    try std.testing.expectEqualStrings(
        "2026-12-01 05:16:03",
        cli.fechaDesde(
            "2026-12-01 05:16:03",
        ).?,
    );

    try std.testing.expectEqualStrings(
        "2026-12-01 05:16:03.513",
        cli.fechaDesde(
            "2026-12-01 05:16:03.513",
        ).?,
    );

    try std.testing.expect(
        cli.fechaHasta("2026-02-30") == null,
    );

    try std.testing.expect(
        cli.fechaDesde("2026-13-01") == null,
    );
}
// ============================================================
// AXF-05: trazabilidad e historial de traducciones
// ============================================================

fn axf05CargarManual(d: *dbm.Db) !void {
    try d.inicializar();

    const resultado = try carga.cargarArchivo(
        d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        resultado.errores,
    );

    try std.testing.expect(
        resultado.revision != null,
    );

    try cargarReglasEs(d);
}

fn axf05Contiene(
    ids: []const i64,
    buscado: i64,
) bool {
    for (ids) |id| {
        if (id == buscado) return true;
    }

    return false;
}

fn axf05SinDuplicados(ids: []const i64) !void {
    for (ids, 0..) |id, i| {
        try std.testing.expect(id > 0);

        for (ids[0..i]) |anterior| {
            try std.testing.expect(id != anterior);
        }
    }
}

fn axf05VerificarUnion(
    total: []const i64,
    generacion: []const i64,
    validacion: []const i64,
) !void {
    try axf05SinDuplicados(total);
    try axf05SinDuplicados(generacion);
    try axf05SinDuplicados(validacion);

    for (generacion) |id| {
        try std.testing.expect(
            axf05Contiene(total, id),
        );
    }

    for (validacion) |id| {
        try std.testing.expect(
            axf05Contiene(total, id),
        );
    }

    for (total) |id| {
        try std.testing.expect(
            axf05Contiene(generacion, id) or
                axf05Contiene(validacion, id),
        );
    }
}

fn axf05Csv(ids: []const i64) []const u8 {
    var partes: u.List([]const u8) = .{};

    for (ids) |id| {
        partes.add(u.fmt("{d}", .{id}));
    }

    return std.mem.join(
        u.alloc(),
        ",",
        partes.slice(),
    ) catch unreachable;
}

fn axf05Cantidad(
    d: *dbm.Db,
    sql: []const u8,
    args: anytype,
) !i64 {
    var q = try d.prep(sql);
    defer q.done();

    try q.bind(args);

    try std.testing.expect(try q.step());

    return q.int(0);
}

fn axf05VerificarReglas(
    d: *dbm.Db,
    lengua: []const u8,
    ids: []const i64,
) !void {
    for (ids) |id| {
        var q = try d.prep(
            "SELECT lengua FROM reglas WHERE id=?",
        );
        defer q.done();

        try q.bind(.{id});

        try std.testing.expect(try q.step());

        const origen = q.txt(0);

        try std.testing.expect(
            u.eq(origen, lengua) or
                u.eq(origen, "es"),
        );
    }
}

fn axf05VerificarVigencia(
    d: *dbm.Db,
    tabla: []const u8,
    ids: []const i64,
    revision: i64,
) !void {
    const sql = u.fmt(
        "SELECT COUNT(*) FROM {s} " ++
            "WHERE id=? AND revision_desde<=? " ++
            "AND (revision_hasta IS NULL " ++
            "OR revision_hasta>?)",
        .{tabla},
    );

    for (ids) |id| {
        try std.testing.expectEqual(
            @as(i64, 1),
            try axf05Cantidad(
                d,
                sql,
                .{ id, revision, revision },
            ),
        );
    }
}
test "AXF-05 CP-01: registro lexico independiente por lengua" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    const cambio = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    var s = try traductor.iniciar(&d);

    const r = try traductor.traducir(
        &s,
        "Ellos no quieren territorios reclamados",
        false,
    );

    try std.testing.expectEqualStrings(
        "parcial",
        r.estado,
    );

    try std.testing.expect(r.kethari.valida);
    try std.testing.expect(!r.ozh.valida);

    try std.testing.expect(
        r.kethari.lexico_validacion_ids.len > 0,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.ozh.lexico_validacion_ids.len,
    );

    try axf05SinDuplicados(r.kethari.lexico_ids);
    try axf05SinDuplicados(r.ozh.lexico_ids);
}
test "AXF-05 CP-02: reglas realmente consultadas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    var s = try traductor.iniciar(&d);

    const r = try traductor.traducir(
        &s,
        "¿Dónde está la tierra?",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        r.estado,
    );

    const total = s.cx.reglas_ids.len;

    try std.testing.expect(
        r.kethari.reglas_ids.len > 0,
    );

    try std.testing.expect(
        r.ozh.reglas_ids.len > 0,
    );

    try std.testing.expect(
        r.kethari.reglas_ids.len < total,
    );

    try std.testing.expect(
        r.ozh.reglas_ids.len < total,
    );

    try axf05VerificarReglas(
        &d,
        "kethari",
        r.kethari.reglas_ids,
    );

    try axf05VerificarReglas(
        &d,
        "ozh",
        r.ozh.reglas_ids,
    );
}
test "AXF-05 CP-03: separacion de generacion y validacion" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    var s = try traductor.iniciar(&d);

    const r = try traductor.traducir(
        &s,
        "¿Dónde está la tierra?",
        false,
    );

    const salidas = [_]traductor.Salida{
        r.kethari,
        r.ozh,
    };

    for (salidas) |sal| {
        try std.testing.expect(sal.valida);

        try std.testing.expect(
            sal.validacion_ejecutada,
        );

        try std.testing.expect(
            sal.lexico_generacion_ids.len > 0,
        );

        try std.testing.expect(
            sal.reglas_generacion_ids.len > 0,
        );

        try std.testing.expect(
            sal.lexico_validacion_ids.len > 0,
        );

        try std.testing.expect(
            sal.reglas_validacion_ids.len > 0,
        );
    }

    try std.testing.expect(
        s.cx.registro_lexico == null,
    );

    try std.testing.expect(
        s.cx.registro_reglas == null,
    );
}
test "AXF-05 CP-04: consolidacion sin duplicados" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    var s = try traductor.iniciar(&d);

    const r = try traductor.traducir(
        &s,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        r.estado,
    );

    const salidas = [_]traductor.Salida{
        r.kethari,
        r.ozh,
    };

    for (salidas) |sal| {
        try axf05VerificarUnion(
            sal.lexico_ids,
            sal.lexico_generacion_ids,
            sal.lexico_validacion_ids,
        );

        try axf05VerificarUnion(
            sal.reglas_ids,
            sal.reglas_generacion_ids,
            sal.reglas_validacion_ids,
        );
    }
}
test "AXF-05 CP-05: independencia entre traducciones consecutivas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    var s = try traductor.iniciar(&d);

    const primera = try traductor.traducir(
        &s,
        "¿Dónde está la tierra?",
        false,
    );

    const segunda = try traductor.traducir(
        &s,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    const tercera = try traductor.traducir(
        &s,
        "¿Dónde está la tierra?",
        false,
    );

    try std.testing.expect(
        primera.id != segunda.id,
    );

    try std.testing.expect(
        segunda.id != tercera.id,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        segunda.estado,
    );

    const iniciales = [_]traductor.Salida{
        primera.kethari,
        primera.ozh,
    };

    const finales = [_]traductor.Salida{
        tercera.kethari,
        tercera.ozh,
    };

    for (iniciales, finales) |a, b| {
        try std.testing.expectEqualStrings(
            a.texto,
            b.texto,
        );

        try std.testing.expectEqualSlices(
            i64,
            a.lexico_ids,
            b.lexico_ids,
        );

        try std.testing.expectEqualSlices(
            i64,
            a.reglas_ids,
            b.reglas_ids,
        );

        try std.testing.expectEqualSlices(
            i64,
            a.lexico_generacion_ids,
            b.lexico_generacion_ids,
        );

        try std.testing.expectEqualSlices(
            i64,
            a.reglas_generacion_ids,
            b.reglas_generacion_ids,
        );

        try std.testing.expectEqualSlices(
            i64,
            a.lexico_validacion_ids,
            b.lexico_validacion_ids,
        );

        try std.testing.expectEqualSlices(
            i64,
            a.reglas_validacion_ids,
            b.reglas_validacion_ids,
        );
    }
}
test "AXF-05 CP-06: persistencia de referencias y fases" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    var s = try traductor.iniciar(&d);

    const r = try traductor.traducir(
        &s,
        "¿Dónde está la tierra?",
        false,
    );

    const lenguas = [_][]const u8{
        "kethari",
        "ozh",
    };

    const salidas = [_]traductor.Salida{
        r.kethari,
        r.ozh,
    };

    for (lenguas, salidas) |lengua, sal| {
        var q = try d.prep(
            "SELECT texto,valida,detalle," ++
                "lexico_ids,reglas_ids," ++
                "lexico_generacion_ids," ++
                "reglas_generacion_ids," ++
                "lexico_validacion_ids," ++
                "reglas_validacion_ids," ++
                "validacion_ejecutada," ++
                "trazabilidad_version " ++
                "FROM traducciones " ++
                "WHERE pregunta_id=? AND lengua=?",
        );
        defer q.done();

        try q.bind(.{ r.id, lengua });

        try std.testing.expect(try q.step());

        try std.testing.expectEqualStrings(
            sal.texto,
            q.txt(0),
        );

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(1),
        );

        try std.testing.expectEqualStrings(
            sal.detalle,
            q.txt(2),
        );

        try std.testing.expectEqualStrings(
            axf05Csv(sal.lexico_ids),
            q.txt(3),
        );

        try std.testing.expectEqualStrings(
            axf05Csv(sal.reglas_ids),
            q.txt(4),
        );

        try std.testing.expectEqualStrings(
            axf05Csv(sal.lexico_generacion_ids),
            q.txt(5),
        );

        try std.testing.expectEqualStrings(
            axf05Csv(sal.reglas_generacion_ids),
            q.txt(6),
        );

        try std.testing.expectEqualStrings(
            axf05Csv(sal.lexico_validacion_ids),
            q.txt(7),
        );

        try std.testing.expectEqualStrings(
            axf05Csv(sal.reglas_validacion_ids),
            q.txt(8),
        );

        try std.testing.expect(!q.isNull(9));

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(9),
        );

        try std.testing.expectEqual(
            @as(i64, 1),
            q.int(10),
        );

        try std.testing.expect(!(try q.step()));
    }

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=?",
            .{r.id},
        ),
    );
}
test "AXF-05 CP-07: traduccion parcial sin validacion inexistente" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    var s = try traductor.iniciar(&d);

    const r = try traductor.traducir(
        &s,
        "Ellos no quieren territorios reclamados",
        false,
    );

    try std.testing.expectEqualStrings(
        "parcial",
        r.estado,
    );

    try std.testing.expect(
        r.kethari.validacion_ejecutada,
    );

    try std.testing.expect(
        !r.ozh.validacion_ejecutada,
    );

    try std.testing.expect(!r.ozh.valida);

    try std.testing.expectEqualStrings(
        "",
        r.ozh.texto,
    );

    try std.testing.expect(
        r.ozh.detalle.len > 0,
    );

    var q = try d.prep(
        "SELECT valida,validacion_ejecutada," ++
            "lexico_validacion_ids," ++
            "reglas_validacion_ids," ++
            "trazabilidad_version " ++
            "FROM traducciones " ++
            "WHERE pregunta_id=? AND lengua='ozh'",
    );
    defer q.done();

    try q.bind(.{r.id});

    try std.testing.expect(try q.step());

    try std.testing.expectEqual(
        @as(i64, 0),
        q.int(0),
    );

    try std.testing.expect(!q.isNull(1));

    try std.testing.expectEqual(
        @as(i64, 0),
        q.int(1),
    );

    try std.testing.expectEqualStrings("", q.txt(2));
    try std.testing.expectEqualStrings("", q.txt(3));

    try std.testing.expectEqual(
        @as(i64, 1),
        q.int(4),
    );
}
test "AXF-05 CP-08: conservacion historica de teka" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    var s1 = try traductor.iniciar(&d);

    const anterior = try traductor.traducir(
        &s1,
        "¿Dónde está la tierra?",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        anterior.estado,
    );

    var q1 = try d.prep(
        "SELECT id FROM lexico " ++
            "WHERE es='tierra' AND kethari='teka' " ++
            "AND hasta IS NULL",
    );

    const id_anterior = bloque: {
        defer q1.done();

        try std.testing.expect(try q1.step());

        break :bloque q1.int(0);
    };

    try std.testing.expect(
        axf05Contiene(
            anterior.kethari.lexico_ids,
            id_anterior,
        ),
    );

    const cambio = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    var s2 = try traductor.iniciar(&d);

    const posterior = try traductor.traducir(
        &s2,
        "Ellos no quieren territorios reclamados",
        false,
    );

    try std.testing.expect(
        posterior.revision.? > anterior.revision.?,
    );

    var q2 = try d.prep(
        "SELECT es,kethari,ozh,revision_hasta " ++
            "FROM lexico WHERE id=?",
    );
    defer q2.done();

    try q2.bind(.{id_anterior});

    try std.testing.expect(try q2.step());

    try std.testing.expectEqualStrings(
        "tierra",
        q2.txt(0),
    );

    try std.testing.expectEqualStrings(
        "teka",
        q2.txt(1),
    );

    try std.testing.expectEqualStrings(
        "mak",
        q2.txt(2),
    );

    try std.testing.expectEqual(
        cambio.revision.?,
        q2.int(3),
    );

    try std.testing.expect(
        !axf05Contiene(
            posterior.kethari.lexico_ids,
            id_anterior,
        ),
    );

    var q3 = try d.prep(
        "SELECT lexico_ids FROM traducciones " ++
            "WHERE pregunta_id=? AND lengua='kethari'",
    );
    defer q3.done();

    try q3.bind(.{anterior.id});

    try std.testing.expect(try q3.step());

    try std.testing.expectEqualStrings(
        axf05Csv(anterior.kethari.lexico_ids),
        q3.txt(0),
    );
}
test "AXF-05 CP-09: conservacion historica de reglas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    var s1 = try traductor.iniciar(&d);

    const anterior = try traductor.traducir(
        &s1,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    const id_anterior =
        s1.cx.reglas_por_clave.get(
            "kethari.orden.afirmativa",
        ).?;

    try std.testing.expect(
        axf05Contiene(
            anterior.kethari.reglas_ids,
            id_anterior,
        ),
    );

    const valor_anterior = s1.cx.regla(
        "kethari",
        "orden.afirmativa",
    ).?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "regla.txt",
        .data = "REGLA|kethari|orden.afirmativa|V S O\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        u.alloc(),
        "regla.txt",
    );

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    try std.testing.expect(
        cambio.revision != null,
    );

    var s2 = try traductor.iniciar(&d);

    const posterior = try traductor.traducir(
        &s2,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    const id_nuevo =
        s2.cx.reglas_por_clave.get(
            "kethari.orden.afirmativa",
        ).?;

    try std.testing.expect(
        id_anterior != id_nuevo,
    );

    try std.testing.expect(
        axf05Contiene(
            posterior.kethari.reglas_ids,
            id_nuevo,
        ),
    );

    try std.testing.expect(
        !axf05Contiene(
            posterior.kethari.reglas_ids,
            id_anterior,
        ),
    );

    var q = try d.prep(
        "SELECT valor,revision_hasta " ++
            "FROM reglas WHERE id=?",
    );
    defer q.done();

    try q.bind(.{id_anterior});

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        valor_anterior,
        q.txt(0),
    );

    try std.testing.expectEqual(
        cambio.revision.?,
        q.int(1),
    );

    try axf05VerificarVigencia(
        &d,
        "reglas",
        anterior.kethari.reglas_ids,
        anterior.revision.?,
    );

    try axf05VerificarVigencia(
        &d,
        "reglas",
        posterior.kethari.reglas_ids,
        posterior.revision.?,
    );
}
test "AXF-05 CP-10: migracion sin inventar trazabilidad" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.exec(
        \\CREATE TABLE traducciones (
        \\    id INTEGER PRIMARY KEY,
        \\    pregunta_id INTEGER NOT NULL,
        \\    lengua TEXT NOT NULL,
        \\    texto TEXT NOT NULL,
        \\    valida INTEGER NOT NULL,
        \\    detalle TEXT NOT NULL DEFAULT '',
        \\    lexico_ids TEXT NOT NULL DEFAULT '',
        \\    reglas_ids TEXT NOT NULL DEFAULT ''
        \\);
    );

    try d.run(
        "INSERT INTO traducciones(" ++
            "id,pregunta_id,lengua,texto,valida," ++
            "detalle,lexico_ids,reglas_ids" ++
            ") VALUES(?,?,?,?,?,?,?,?)",
        .{
            @as(i64, 1),
            @as(i64, 1),
            "kethari",
            "texto anterior",
            @as(i64, 1),
            "detalle anterior",
            "10,20,30",
            "1,2,3",
        },
    );

    try d.migrarTrazabilidad();
    try d.migrarTrazabilidad();

    var q = try d.prep(
        "SELECT texto,valida,detalle," ++
            "lexico_ids,reglas_ids," ++
            "lexico_generacion_ids," ++
            "reglas_generacion_ids," ++
            "lexico_validacion_ids," ++
            "reglas_validacion_ids," ++
            "validacion_ejecutada," ++
            "trazabilidad_version " ++
            "FROM traducciones WHERE id=1",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "texto anterior",
        q.txt(0),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        q.int(1),
    );

    try std.testing.expectEqualStrings(
        "detalle anterior",
        q.txt(2),
    );

    try std.testing.expectEqualStrings(
        "10,20,30",
        q.txt(3),
    );

    try std.testing.expectEqualStrings(
        "1,2,3",
        q.txt(4),
    );

    try std.testing.expectEqualStrings("", q.txt(5));
    try std.testing.expectEqualStrings("", q.txt(6));
    try std.testing.expectEqualStrings("", q.txt(7));
    try std.testing.expectEqualStrings("", q.txt(8));

    try std.testing.expect(q.isNull(9));

    try std.testing.expectEqual(
        @as(i64, 0),
        q.int(10),
    );

    try std.testing.expect(!(try q.step()));
}
test "AXF-05 CP-11: pregunta retenida sin traducciones ficticias" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    var s = try traductor.iniciar(&d);

    const r = try traductor.traducir(
        &s,
        "Yo quieren agua",
        false,
    );

    try std.testing.expectEqualStrings(
        "retenida",
        r.estado,
    );

    try std.testing.expect(r.motivo.len > 0);

    try std.testing.expect(
        !r.kethari.validacion_ejecutada,
    );

    try std.testing.expect(
        !r.ozh.validacion_ejecutada,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.kethari.lexico_ids.len,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.ozh.lexico_ids.len,
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas " ++
                "WHERE id=? AND estado='retenida'",
            .{r.id},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=?",
            .{r.id},
        ),
    );
}
test "AXF-05 CP-12: vigencia temporal de referencias" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try axf05CargarManual(&d);

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    var s1 = try traductor.iniciar(&d);

    const anterior = try traductor.traducir(
        &s1,
        "¿Dónde está la tierra?",
        false,
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    var s2 = try traductor.iniciar(&d);

    const posterior = try traductor.traducir(
        &s2,
        "Ellos no quieren territorios reclamados",
        false,
    );

    const adicional = try traductor.traducir(
        &s2,
        "Nosotros vimos veintiséis estrellas",
        false,
    );

    const resultados = [_]traductor.Resultado{
        anterior,
        posterior,
        adicional,
    };

    for (resultados) |r| {
        try std.testing.expect(
            r.revision != null,
        );

        const revision = r.revision.?;

        const salidas = [_]traductor.Salida{
            r.kethari,
            r.ozh,
        };

        for (salidas) |sal| {
            try axf05VerificarVigencia(
                &d,
                "lexico",
                sal.lexico_ids,
                revision,
            );

            try axf05VerificarVigencia(
                &d,
                "reglas",
                sal.reglas_ids,
                revision,
            );

            try axf05VerificarUnion(
                sal.lexico_ids,
                sal.lexico_generacion_ids,
                sal.lexico_validacion_ids,
            );

            try axf05VerificarUnion(
                sal.reglas_ids,
                sal.reglas_generacion_ids,
                sal.reglas_validacion_ids,
            );
        }
    }

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas " ++
                "WHERE estado='procesando'",
            .{},
        ),
    );

    var integridad = try d.prep(
        "PRAGMA integrity_check",
    );
    defer integridad.done();

    try std.testing.expect(
        try integridad.step(),
    );

    try std.testing.expectEqualStrings(
        "ok",
        integridad.txt(0),
    );

    var fk = try d.prep(
        "PRAGMA foreign_key_check",
    );
    defer fk.done();

    try std.testing.expect(!(try fk.step()));
}
test "AXF-06 CP-01: evidencias del manual" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expectEqual(
        @as(i64, 88),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='manual'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 44),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='manual' AND lengua='kethari'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 44),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='manual' AND lengua='ozh'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='manual' AND " ++
                "(revision_id IS NULL OR linea IS NULL " ++
                "OR senal_id IS NOT NULL)",
            .{},
        ),
    );
}
test "AXF-06 CP-02: asociaciones de senales oficiales" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    try std.testing.expectEqual(
        @as(i64, 21),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM senales",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 20),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(DISTINCT senal_id) " ++
                "FROM evidencias_lexicas " ++
                "WHERE tipo='senal'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 74),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='senal'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas e " ++
                "JOIN senales s ON s.id=e.senal_id " ++
                "WHERE s.voz='desconocida'",
            .{},
        ),
    );
}
test "AXF-06 CP-03: certeza de las evidencias" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='senal' AND certeza='confirmada'",
            .{},
        ),
    );

    try std.testing.expect(
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='senal' AND certeza='ambigua'",
            .{},
        ) > 0,
    );

    try std.testing.expect(
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='senal' " ++
                "AND certeza='no_verificada'",
            .{},
        ) > 0,
    );
}
test "AXF-06 CP-04: correccion y herencia lexica" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='correccion' " ++
                "AND certeza='confirmada' " ++
                "AND lengua='kethari' " ++
                "AND palabra='teka' " ++
                "AND significado='territorio reclamado'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='herencia' " ++
                "AND certeza='no_verificada' " ++
                "AND lengua='ozh' " ++
                "AND palabra='mak' " ++
                "AND significado='tierra'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE es='territorio reclamado' " ++
                "AND ozh<>'' AND hasta IS NULL",
            .{},
        ),
    );
}
test "AXF-06 CP-05: recarga sin duplicar evidencias" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const archivos = [_][]const u8{
        "datos/manual_v0.7.txt",
        "datos/senales_semana1.txt",
        "datos/senales_semana2.txt",
    };

    for (archivos) |ruta| {
        _ = try carga.cargarArchivo(&d, ruta);
    }

    const evidencias_antes = try axf05Cantidad(
        &d,
        "SELECT COUNT(*) FROM evidencias_lexicas",
        .{},
    );

    const revisiones_antes = try axf05Cantidad(
        &d,
        "SELECT COUNT(*) FROM revisiones",
        .{},
    );

    try std.testing.expectEqual(
        @as(i64, 164),
        evidencias_antes,
    );

    for (archivos) |ruta| {
        const resultado = try carga.cargarArchivo(
            &d,
            ruta,
        );

        try std.testing.expect(
            resultado.revision == null,
        );
    }

    try std.testing.expectEqual(
        evidencias_antes,
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas",
            .{},
        ),
    );

    try std.testing.expectEqual(
        revisiones_antes,
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM revisiones",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 21),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM senales",
            .{},
        ),
    );
}
test "AXF-06 CP-06: migracion de evidencias antiguas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    try d.run(
        "INSERT INTO lexico(" ++
            "clase,es,sentido,kethari,ozh," ++
            "desde,hasta,origen) " ++
            "VALUES(?,?,?,?,?,?,NULL,?)",
        .{
            "noun",
            "tierra",
            "suelo",
            "teka",
            "mak",
            "2026-11-25 10:00:00",
            "manual_anterior.txt",
        },
    );

    try d.migrarEvidencias();
    try d.migrarEvidencias();

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='legado' " ++
                "AND certeza='no_verificada' " ++
                "AND revision_id IS NULL " ++
                "AND senal_id IS NULL " ++
                "AND linea IS NULL " ++
                "AND origen='manual_anterior.txt'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM lexico",
            .{},
        ),
    );
}
test "AXF-06 CP-07: integridad de evidencias lexicas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas e " ++
                "JOIN lexico l ON l.id=e.lexico_id " ++
                "WHERE e.significado<>l.es " ++
                "OR (e.lengua='kethari' " ++
                "AND e.palabra<>l.kethari) " ++
                "OR (e.lengua='ozh' " ++
                "AND e.palabra<>l.ozh)",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas e " ++
                "JOIN senales s ON s.id=e.senal_id " ++
                "WHERE e.lengua<>s.voz " ++
                "OR e.revision_id IS NOT s.revision_id",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas e " ++
                "JOIN lexico l ON l.id=e.lexico_id " ++
                "WHERE e.revision_id IS NOT NULL " ++
                "AND (l.revision_desde IS NULL " ++
                "OR e.revision_id<l.revision_desde " ++
                "OR (l.revision_hasta IS NOT NULL " ++
                "AND e.revision_id>=l.revision_hasta))",
            .{},
        ),
    );

    var integridad = try d.prep(
        "PRAGMA integrity_check",
    );
    defer integridad.done();

    try std.testing.expect(try integridad.step());

    try std.testing.expectEqualStrings(
        "ok",
        integridad.txt(0),
    );

    var fk = try d.prep(
        "PRAGMA foreign_key_check",
    );
    defer fk.done();

    try std.testing.expect(!(try fk.step()));
}
test "AXF-06 CP-08: incorporacion de nuevas senales externas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "senales_nuevas.txt",
        .data =
        \\SENAL|11|kethari|anul parn thal|Nosotros queremos paz.
        \\SENAL|11|ozh|lom tho oruvi ilu|Ellos quieren paz.
        \\SENAL|11|desconocida||Senal sintetica sin transcripcion.
        ,
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "senales_nuevas.txt",
    );
    defer std.testing.allocator.free(ruta);

    const resultado = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        resultado.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 3),
        resultado.senales,
    );

    const revision = resultado.revision.?;

    try std.testing.expectEqual(
        @as(i64, 4),
        revision,
    );

    try std.testing.expectEqual(
        @as(i64, 24),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM senales",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(DISTINCT senal_id) " ++
                "FROM evidencias_lexicas " ++
                "WHERE tipo='senal' AND revision_id=?",
            .{revision},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas e " ++
                "JOIN senales s ON s.id=e.senal_id " ++
                "WHERE s.voz='desconocida'",
            .{},
        ),
    );

    const recarga = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(
        recarga.revision == null,
    );

    try std.testing.expectEqual(
        @as(i64, 24),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM senales",
            .{},
        ),
    );
}
test "AXF-06 CP-09: correccion por categoria gramatical" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "inicial.txt",
        .data =
        \\LEX|noun|concepto inicial|testa|testo|
        \\LEX|verb|concepto inicial|testa|testu|
        \\LEX|noun|concepto nuevo|testa|testi|
        ,
    });

    try tmp.dir.writeFile(.{
        .sub_path = "correccion.txt",
        .data =
        \\CORRECCION|kethari|testa|concepto inicial|concepto nuevo
        ,
    });

    const ruta_inicial = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "inicial.txt",
    );
    defer std.testing.allocator.free(ruta_inicial);

    const ruta_correccion = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "correccion.txt",
    );
    defer std.testing.allocator.free(ruta_correccion);

    const inicial = try carga.cargarArchivo(
        &d,
        ruta_inicial,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        inicial.errores,
    );

    const cambio = try carga.cargarArchivo(
        &d,
        ruta_correccion,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 2),
        cambio.corregidas,
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(DISTINCT clase) FROM lexico " ++
                "WHERE es='concepto nuevo' " ++
                "AND kethari='testa' " ++
                "AND hasta IS NULL",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE es='concepto inicial' " ++
                "AND kethari='testa' " ++
                "AND hasta IS NULL",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='correccion' " ++
                "AND palabra='testa' " ++
                "AND significado='concepto nuevo'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='herencia' " ++
                "AND lengua='ozh'",
            .{},
        ),
    );
}
test "AXF-06 CP-10: procedencia de correcciones sucesivas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const archivos = [_][]const u8{
        "inicial.txt",
        "correccion1.txt",
        "correccion2.txt",
    };

    const contenidos = [_][]const u8{
        "LEX|noun|concepto inicial|testa|testo|\n",
        "CORRECCION|kethari|testa|concepto inicial|concepto intermedio\n",
        "CORRECCION|kethari|testa|concepto intermedio|concepto definitivo\n",
    };

    for (archivos, contenidos) |archivo, contenido| {
        try tmp.dir.writeFile(.{
            .sub_path = archivo,
            .data = contenido,
        });

        const ruta = try tmp.dir.realpathAlloc(
            std.testing.allocator,
            archivo,
        );
        defer std.testing.allocator.free(ruta);

        const resultado = try carga.cargarArchivo(
            &d,
            ruta,
        );

        try std.testing.expectEqual(
            @as(u32, 0),
            resultado.errores,
        );

        try std.testing.expect(
            resultado.revision != null,
        );
    }

    try std.testing.expectEqual(
        @as(i64, 3),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM revisiones",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 3),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE kethari='testa'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='correccion' " ++
                "AND palabra='testa'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE es='concepto definitivo' " ++
                "AND kethari='testa' " ++
                "AND hasta IS NULL",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE es='concepto intermedio' " ++
                "AND revision_desde=2 " ++
                "AND revision_hasta=3",
            .{},
        ),
    );
}
test "AXF-06 CP-11: conservar senales no interpretables" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "senal_desconocida.txt",
        .data =
        \\SENAL|11|kethari|zzqx zzqy zzqz|Interpretacion sintetica.
        ,
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "senal_desconocida.txt",
    );
    defer std.testing.allocator.free(ruta);

    const resultado = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        resultado.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        resultado.senales,
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM senales " ++
                "WHERE transcripcion='zzqx zzqy zzqz'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM evidencias_lexicas " ++
                "WHERE tipo='senal'",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf05Cantidad(
            &d,
            "SELECT COUNT(*) FROM lexico " ++
                "WHERE kethari IN ('zzqx','zzqy','zzqz')",
            .{},
        ),
    );
}
test "AXF-07 CP-01: normalizacion de caracteres espanoles" {
    const n = norm.base(
        "ÁÉÍÓÚ áéíóú Ññ Üü",
    );

    try std.testing.expectEqualStrings(
        "aeiou aeiou nn uu",
        n.texto,
    );

    try std.testing.expectEqual(
        n.texto.len,
        n.orig.len,
    );

    try std.testing.expectEqual(
        n.texto.len,
        n.mayus.len,
    );

    try std.testing.expectEqual(
        n.texto.len,
        n.acento.len,
    );

    // Vocales mayusculas con tilde.
    for (0..5) |i| {
        try std.testing.expect(n.mayus[i]);
        try std.testing.expect(n.acento[i]);
    }

    // Vocales minusculas con tilde.
    for (6..11) |i| {
        try std.testing.expect(!n.mayus[i]);
        try std.testing.expect(n.acento[i]);
    }

    // Ñ y ñ.
    try std.testing.expect(n.mayus[12]);
    try std.testing.expect(!n.mayus[13]);

    // Ü y ü.
    try std.testing.expect(n.mayus[15]);
    try std.testing.expect(!n.mayus[16]);

    try std.testing.expect(!n.pregunta);
}
test "AXF-07 CP-02: posiciones originales UTF-8" {
    const original = "¿Tú ves Ñ?";

    const n = norm.base(original);

    try std.testing.expectEqualStrings(
        " tu ves n?",
        n.texto,
    );

    const posiciones = [_]usize{
        0,
        2,
        3,
        5,
        6,
        7,
        8,
        9,
        10,
        12,
    };

    try std.testing.expectEqualSlices(
        usize,
        &posiciones,
        n.orig,
    );

    try std.testing.expect(n.pregunta);

    // T de Tú.
    try std.testing.expect(n.mayus[1]);

    // ú de Tú.
    try std.testing.expect(n.acento[2]);

    // Ñ original.
    try std.testing.expect(n.mayus[8]);

    for (n.orig) |pos| {
        try std.testing.expect(
            pos < original.len,
        );
    }
}
test "AXF-07 CP-03: metadatos de palabras ambiguas" {
    const n = norm.base("Tú tu Él el Tierra tierra");

    try std.testing.expectEqualStrings(
        "tu tu el el tierra tierra",
        n.texto,
    );

    // Tú.
    try std.testing.expect(n.mayus[0]);
    try std.testing.expect(n.acento[1]);

    // tu.
    try std.testing.expect(!n.mayus[3]);
    try std.testing.expect(!n.acento[4]);

    // Él.
    try std.testing.expect(n.mayus[6]);
    try std.testing.expect(n.acento[6]);

    // el.
    try std.testing.expect(!n.mayus[9]);
    try std.testing.expect(!n.acento[9]);

    // Tierra.
    try std.testing.expect(n.mayus[12]);

    // tierra.
    try std.testing.expect(!n.mayus[19]);
}
test "AXF-07 CP-04: entradas vacias y UTF-8 invalido" {
    const vacia = norm.base("");

    try std.testing.expectEqual(
        @as(usize, 0),
        vacia.texto.len,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        vacia.orig.len,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        vacia.mayus.len,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        vacia.acento.len,
    );

    try std.testing.expect(!vacia.pregunta);

    // Byte inicial UTF-8 sin continuacion valida.
    const invalida = norm.base("\xC3A");

    try std.testing.expectEqualStrings(
        " a",
        invalida.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        invalida.orig[1],
    );

    try std.testing.expect(invalida.mayus[1]);

    // Secuencia incompleta al final.
    const incompleta = norm.base("a\xC3");

    try std.testing.expectEqualStrings(
        "a ",
        incompleta.texto,
    );

    // Simbolo no perteneciente al alfabeto espanol.
    const simbolo = norm.base("a🙂b");

    try std.testing.expectEqualStrings(
        "a    b",
        simbolo.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 5),
        simbolo.orig[5],
    );
}
test "AXF-07 CP-05: numeros en letras con interrogacion" {
    const s = try preparar();

    const Caso = struct {
        entrada: []const u8,
        esperado: []const u8,
    };

    const casos = [_]Caso{
        .{
            .entrada = "quince?",
            .esperado = "15?",
        },
        .{
            .entrada = "veintiséis?",
            .esperado = "26?",
        },
        .{
            .entrada = "treinta y dos?",
            .esperado = "32?",
        },
        .{
            .entrada = "dos mil quince?",
            .esperado = "2015?",
        },
        .{
            .entrada = "¿quince?",
            .esperado = " 15?",
        },
        .{
            .entrada = "una nave?",
            .esperado = "una nave?",
        },
        .{
            .entrada = "un mensaje?",
            .esperado = "un mensaje?",
        },
    };

    for (casos) |caso| {
        const n = norm.normalizar(
            s.cx,
            caso.entrada,
        );

        try std.testing.expectEqualStrings(
            caso.esperado,
            n.texto,
        );

        try std.testing.expect(n.pregunta);

        try std.testing.expectEqual(
            n.texto.len,
            n.orig.len,
        );

        try std.testing.expectEqual(
            n.texto.len,
            n.mayus.len,
        );

        try std.testing.expectEqual(
            n.texto.len,
            n.acento.len,
        );
    }
}
test "AXF-07 CP-06: posiciones tras conversion numerica" {
    const s = try preparar();

    const original = "¿dos mil quince NAVES?";

    const n = norm.normalizar(
        s.cx,
        original,
    );

    try std.testing.expectEqualStrings(
        " 2015 naves?",
        n.texto,
    );

    const posiciones = [_]usize{
        0,
        2,
        2,
        2,
        2,
        16,
        17,
        18,
        19,
        20,
        21,
        22,
    };

    try std.testing.expectEqualSlices(
        usize,
        &posiciones,
        n.orig,
    );

    try std.testing.expect(n.pregunta);

    // Los digitos generados conservan el inicio
    // de la expresion numerica original.
    for (1..5) |i| {
        try std.testing.expectEqual(
            @as(usize, 2),
            n.orig[i],
        );

        try std.testing.expect(!n.mayus[i]);
        try std.testing.expect(!n.acento[i]);
    }

    // Las letras de NAVES conservan su mayuscula.
    for (6..11) |i| {
        try std.testing.expect(n.mayus[i]);
    }

    for (n.orig) |pos| {
        try std.testing.expect(
            pos < original.len,
        );
    }
}
test "AXF-07 CP-07: reconocimiento de clases lexicas" {
    const n = norm.base("¿Tú ves 26 estrellas?");

    const tokens = lexer.analizar(n);

    try std.testing.expectEqual(
        @as(usize, 5),
        tokens.len,
    );

    const clases = [_]lexer.Clase{
        .palabra,
        .palabra,
        .numero,
        .palabra,
        .pregunta,
    };

    const lexemas = [_][]const u8{
        "tu",
        "ves",
        "26",
        "estrellas",
        "?",
    };

    for (tokens, 0..) |t, i| {
        try std.testing.expectEqual(
            clases[i],
            t.clase,
        );

        try std.testing.expectEqualStrings(
            lexemas[i],
            t.lexema,
        );
    }
}
test "AXF-07 CP-08: posiciones de tokens UTF-8" {
    const original = "¿Tú ves Ñ?";

    const n = norm.base(original);
    const tokens = lexer.analizar(n);

    try std.testing.expectEqual(
        @as(usize, 4),
        tokens.len,
    );

    const inicios = [_]usize{ 1, 4, 8, 9 };
    const finales = [_]usize{ 3, 7, 9, 10 };
    const originales = [_]usize{ 2, 6, 10, 12 };

    for (tokens, 0..) |t, i| {
        try std.testing.expectEqual(
            inicios[i],
            t.ini,
        );

        try std.testing.expectEqual(
            finales[i],
            t.fin,
        );

        try std.testing.expectEqual(
            originales[i],
            t.orig,
        );

        try std.testing.expectEqualStrings(
            n.texto[t.ini..t.fin],
            t.lexema,
        );

        try std.testing.expect(t.ini < t.fin);
        try std.testing.expect(t.fin <= n.texto.len);
        try std.testing.expect(t.orig < original.len);
    }
}
test "AXF-07 CP-09: metadatos lexicos de palabras ambiguas" {
    const n = norm.base(
        "Tú tu Él el Tierra tierra",
    );

    const tokens = lexer.analizar(n);

    try std.testing.expectEqual(
        @as(usize, 6),
        tokens.len,
    );

    const mayusculas = [_]bool{
        true,
        false,
        true,
        false,
        true,
        false,
    };

    const acentos = [_]bool{
        true,
        false,
        true,
        false,
        false,
        false,
    };

    for (tokens, 0..) |t, i| {
        try std.testing.expectEqual(
            mayusculas[i],
            t.mayus,
        );

        try std.testing.expectEqual(
            acentos[i],
            t.acento,
        );
    }

    try std.testing.expectEqualStrings(
        tokens[0].lexema,
        tokens[1].lexema,
    );

    try std.testing.expectEqualStrings(
        tokens[2].lexema,
        tokens[3].lexema,
    );

    try std.testing.expectEqualStrings(
        tokens[4].lexema,
        tokens[5].lexema,
    );
}
test "AXF-07 CP-10: transiciones del automata lexico" {
    const n = norm.base("abc123def45??");

    const tokens = lexer.analizar(n);

    try std.testing.expectEqual(
        @as(usize, 6),
        tokens.len,
    );

    const clases = [_]lexer.Clase{
        .palabra,
        .numero,
        .palabra,
        .numero,
        .pregunta,
        .pregunta,
    };

    const lexemas = [_][]const u8{
        "abc",
        "123",
        "def",
        "45",
        "?",
        "?",
    };

    const inicios = [_]usize{
        0, 3, 6, 9, 11, 12,
    };

    const finales = [_]usize{
        3, 6, 9, 11, 12, 13,
    };

    for (tokens, 0..) |t, i| {
        try std.testing.expectEqual(
            clases[i],
            t.clase,
        );

        try std.testing.expectEqualStrings(
            lexemas[i],
            t.lexema,
        );

        try std.testing.expectEqual(
            inicios[i],
            t.ini,
        );

        try std.testing.expectEqual(
            finales[i],
            t.fin,
        );
    }
}
test "AXF-07 CP-11: entradas vacias y cierre lexico" {
    const vacia = lexer.analizar(
        norm.base(""),
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        vacia.len,
    );

    const espacios = lexer.analizar(
        norm.base("   \t\r\n   "),
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        espacios.len,
    );

    const palabra = lexer.analizar(
        norm.base("agua"),
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        palabra.len,
    );

    try std.testing.expectEqual(
        lexer.Clase.palabra,
        palabra[0].clase,
    );

    try std.testing.expectEqualStrings(
        "agua",
        palabra[0].lexema,
    );

    const numero = lexer.analizar(
        norm.base("9999"),
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        numero.len,
    );

    try std.testing.expectEqual(
        lexer.Clase.numero,
        numero[0].clase,
    );

    try std.testing.expectEqualStrings(
        "9999",
        numero[0].lexema,
    );

    const pregunta = lexer.analizar(
        norm.base("?"),
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        pregunta.len,
    );

    try std.testing.expectEqual(
        lexer.Clase.pregunta,
        pregunta[0].clase,
    );
}
test "AXF-07 CP-12: reconocimiento de errores lexicos" {
    const n = norm.Norm{
        .texto = "ab@12#?",
        .orig = &[_]usize{
            0, 1, 2, 3, 4, 5, 6,
        },
        .mayus = &[_]bool{
            false, false, false, false,
            false, false, false,
        },
        .acento = &[_]bool{
            false, false, false, false,
            false, false, false,
        },
        .pregunta = true,
    };

    const tokens = lexer.analizar(n);

    try std.testing.expectEqual(
        @as(usize, 5),
        tokens.len,
    );

    const clases = [_]lexer.Clase{
        .palabra,
        .error_,
        .numero,
        .error_,
        .pregunta,
    };

    const lexemas = [_][]const u8{
        "ab",
        "@",
        "12",
        "#",
        "?",
    };

    const posiciones = [_]usize{
        0, 2, 3, 5, 6,
    };

    for (tokens, 0..) |t, i| {
        try std.testing.expectEqual(
            clases[i],
            t.clase,
        );

        try std.testing.expectEqualStrings(
            lexemas[i],
            t.lexema,
        );

        try std.testing.expectEqual(
            posiciones[i],
            t.orig,
        );
    }
}
fn axf07PrepararAislado(
    d: *dbm.Db,
) !traductor.Sistema {
    try d.inicializar();

    _ = try carga.cargarArchivo(
        d,
        "datos/manual_v0.7.txt",
    );

    try cargarReglasEs(d);

    return try traductor.iniciar(d);
}

fn axf07Vocabulario(
    palabras: []const []const u8,
) !corrector.Vocab {
    var vocab = corrector.Vocab.init(u.alloc());

    for (palabras) |palabra| {
        try vocab.put(palabra, {});
    }

    return vocab;
}

fn axf07ContieneDiagnostico(
    diagnosticos: []const []const u8,
    fragmento: []const u8,
) bool {
    for (diagnosticos) |d| {
        if (std.mem.indexOf(
            u8,
            d,
            fragmento,
        ) != null) {
            return true;
        }
    }

    return false;
}
test "AXF-07 CP-13: operaciones de Levenshtein" {
    const Caso = struct {
        a: []const u8,
        b: []const u8,
        distancia: u32,
    };

    const casos = [_]Caso{
        .{ .a = "", .b = "", .distancia = 0 },
        .{ .a = "", .b = "agua", .distancia = 4 },
        .{ .a = "agua", .b = "", .distancia = 4 },
        .{ .a = "agua", .b = "agua", .distancia = 0 },
        .{ .a = "aga", .b = "agua", .distancia = 1 },
        .{ .a = "aguas", .b = "agua", .distancia = 1 },
        .{ .a = "agva", .b = "agua", .distancia = 1 },
        .{ .a = "agau", .b = "agua", .distancia = 2 },
        .{ .a = "kitten", .b = "sitting", .distancia = 3 },
    };

    for (casos) |caso| {
        try std.testing.expectEqual(
            caso.distancia,
            corrector.levenshtein(
                caso.a,
                caso.b,
            ),
        );

        try std.testing.expectEqual(
            caso.distancia,
            corrector.levenshtein(
                caso.b,
                caso.a,
            ),
        );
    }
}
test "AXF-07 CP-14: conservar palabras validas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{ "agua", "aguas", "nave" },
    );
    defer vocab.deinit();

    const n = norm.base("agua nave 26?");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expect(r.configuracion_valida);

    try std.testing.expectEqualStrings(
        "agua nave 26?",
        r.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.cambios.len,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.dudosas.len,
    );
}
test "AXF-07 CP-15: candidato unico" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{ "agua", "nave" },
    );
    defer vocab.deinit();

    const n = norm.base("agva nave?");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expect(r.configuracion_valida);

    try std.testing.expectEqualStrings(
        "agua nave?",
        r.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        r.cambios.len,
    );

    try std.testing.expectEqualStrings(
        "agva",
        r.cambios[0].original,
    );

    try std.testing.expectEqualStrings(
        "agua",
        r.cambios[0].corregida,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        r.cambios[0].dist,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.dudosas.len,
    );
}
test "AXF-07 CP-16: rechazo de empates" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{ "casa", "cama" },
    );
    defer vocab.deinit();

    const n = norm.base("cata");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqualStrings(
        "cata",
        r.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.cambios.len,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        r.dudosas.len,
    );

    try std.testing.expect(
        axf07ContieneDiagnostico(
            r.dudosas,
            "empate entre 2 candidatos",
        ),
    );
}
test "AXF-07 CP-17: diagnosticos de palabras desconocidas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{"agua"},
    );
    defer vocab.deinit();

    const n = norm.base("zzqx xy agau");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqualStrings(
        "zzqx xy agau",
        r.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.cambios.len,
    );

    try std.testing.expectEqual(
        @as(usize, 3),
        r.dudosas.len,
    );

    try std.testing.expect(
        axf07ContieneDiagnostico(
            r.dudosas,
            "zzqx (sin candidato",
        ),
    );

    try std.testing.expect(
        axf07ContieneDiagnostico(
            r.dudosas,
            "xy (palabra desconocida demasiado corta)",
        ),
    );

    try std.testing.expect(
        axf07ContieneDiagnostico(
            r.dudosas,
            "agau (sin candidato",
        ),
    );
}
test "AXF-07 CP-18: configuracion externa del corrector" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    const cfg =
        corrector.obtenerConfiguracion(s.cx) orelse
        return error.ConfiguracionAusente;

    try std.testing.expectEqual(
        @as(u32, 5),
        cfg.largo_corto,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        cfg.dist_corta,
    );

    try std.testing.expectEqual(
        @as(u32, 2),
        cfg.dist_larga,
    );
}
test "AXF-07 CP-19: umbrales externos modificables" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{"agua"},
    );
    defer vocab.deinit();

    const n = norm.base("agau");
    const toks = lexer.analizar(n);

    const antes = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        antes.cambios.len,
    );

    try s.cx.reglas.put(
        "es.corrector.dist_corta",
        "2",
    );

    const despues = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqualStrings(
        "agua",
        despues.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        despues.cambios.len,
    );

    try std.testing.expectEqual(
        @as(u32, 2),
        despues.cambios[0].dist,
    );

    // Una distancia cero desactiva las sustituciones.
    try s.cx.reglas.put(
        "es.corrector.dist_corta",
        "0",
    );

    const desactivada = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expect(
        desactivada.configuracion_valida,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        desactivada.cambios.len,
    );
}
test "AXF-07 CP-20: configuracion ausente o invalida" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);

    var vocab = try axf07Vocabulario(
        &.{"agua"},
    );
    defer vocab.deinit();

    const n = norm.base("agva");
    const toks = lexer.analizar(n);

    const invalidos = [_][]const u8{
        "",
        "-1",
        "abc",
        "1.5",
        "4294967296",
    };

    for (invalidos) |valor| {
        try s.cx.reglas.put(
            "es.corrector.dist_corta",
            valor,
        );

        const r = corrector.corregir(
            s.cx,
            &vocab,
            n,
            toks,
        );

        try std.testing.expect(
            !r.configuracion_valida,
        );

        try std.testing.expectEqualStrings(
            "agva",
            r.texto,
        );

        try std.testing.expectEqual(
            @as(usize, 0),
            r.cambios.len,
        );

        try std.testing.expect(
            r.motivo_configuracion.len > 0,
        );

        try std.testing.expect(
            axf07ContieneDiagnostico(
                r.dudosas,
                "correccion automatica desactivada",
            ),
        );
    }

    try s.cx.reglas.put(
        "es.corrector.dist_corta",
        "1",
    );

    // Eliminar una regla obligatoria.
    _ = s.cx.reglas.remove(
        "es.corrector.dist_larga",
    );

    const ausente = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expect(
        !ausente.configuracion_valida,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        ausente.cambios.len,
    );

    // Restaurar la regla para probar una longitud invalida.
    try s.cx.reglas.put(
        "es.corrector.dist_larga",
        "2",
    );

    try s.cx.reglas.put(
        "es.corrector.largo_corto",
        "0",
    );

    try std.testing.expect(
        corrector.obtenerConfiguracion(s.cx) == null,
    );
}
test "AXF-07 CP-21: posiciones originales despues de corregir" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{ "agua", "nave" },
    );
    defer vocab.deinit();

    const n = norm.base("¿Aga nave?");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqual(
        @as(?u32, 5),
        s.cx.reglaIntEstricta(
            "es",
            "corrector.largo_corto",
        ),
    );

    try std.testing.expectEqual(
        @as(?u32, 1),
        s.cx.reglaIntEstricta(
            "es",
            "corrector.dist_corta",
        ),
    );

    try std.testing.expectEqual(
        @as(?u32, 2),
        s.cx.reglaIntEstricta(
            "es",
            "corrector.dist_larga",
        ),
    );

    try std.testing.expect(
        r.configuracion_valida,
    );

    try std.testing.expectEqualStrings(
        " agua nave?",
        r.normalizado.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        r.cambios.len,
    );

    const nuevos = lexer.analizar(
        r.normalizado,
    );

    try std.testing.expectEqual(
        @as(usize, 3),
        nuevos.len,
    );

    try std.testing.expectEqualStrings(
        "agua",
        nuevos[0].lexema,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        nuevos[0].ini,
    );

    try std.testing.expectEqual(
        @as(usize, 2),
        nuevos[0].orig,
    );

    try std.testing.expect(
        nuevos[0].mayus,
    );

    try std.testing.expectEqualStrings(
        "nave",
        nuevos[1].lexema,
    );

    try std.testing.expectEqual(
        @as(usize, 6),
        nuevos[1].ini,
    );

    try std.testing.expectEqual(
        @as(usize, 6),
        nuevos[1].orig,
    );

    try std.testing.expectEqual(
        toks[2].orig,
        nuevos[2].orig,
    );

    try std.testing.expect(
        r.normalizado.pregunta,
    );
}
test "AXF-07 CP-22: conservar tildes y mayusculas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{ "tu", "agua", "el" },
    );
    defer vocab.deinit();

    const n = norm.base("¿Tú agva Él?");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expect(
        r.configuracion_valida,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        r.cambios.len,
    );

    try std.testing.expectEqualStrings(
        " tu agua el?",
        r.normalizado.texto,
    );

    const nuevos = lexer.analizar(r.normalizado);

    try std.testing.expectEqual(
        @as(usize, 4),
        nuevos.len,
    );

    try std.testing.expect(nuevos[0].mayus);
    try std.testing.expect(nuevos[0].acento);

    try std.testing.expect(
        !nuevos[1].mayus,
    );

    try std.testing.expect(
        !nuevos[1].acento,
    );

    try std.testing.expect(nuevos[2].mayus);
    try std.testing.expect(nuevos[2].acento);

    try std.testing.expectEqual(
        toks[0].orig,
        nuevos[0].orig,
    );

    try std.testing.expectEqual(
        toks[2].orig,
        nuevos[2].orig,
    );

    try std.testing.expect(
        r.normalizado.pregunta,
    );
}
test "AXF-07 CP-23: integridad de metadatos corregidos" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{ "agua", "nave" },
    );
    defer vocab.deinit();

    const n = norm.base("¿Ága navesx 26?");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    const m = r.normalizado;

    try std.testing.expect(
        r.configuracion_valida,
    );

    try std.testing.expectEqualStrings(
        " agua nave 26?",
        m.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 2),
        r.cambios.len,
    );

    try std.testing.expectEqual(
        m.texto.len,
        m.orig.len,
    );

    try std.testing.expectEqual(
        m.texto.len,
        m.mayus.len,
    );

    try std.testing.expectEqual(
        m.texto.len,
        m.acento.len,
    );

    const nuevos = lexer.analizar(m);

    try std.testing.expectEqual(
        @as(usize, 4),
        nuevos.len,
    );

    try std.testing.expect(nuevos[0].mayus);
    try std.testing.expect(nuevos[0].acento);

    try std.testing.expectEqual(
        toks[2].orig,
        nuevos[2].orig,
    );

    try std.testing.expectEqualStrings(
        "26",
        nuevos[2].lexema,
    );

    try std.testing.expectEqual(
        toks[3].orig,
        nuevos[3].orig,
    );

    try std.testing.expect(m.pregunta);
}
test "AXF-07 CP-24: no sustituir por expresiones compuestas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{"dos palabras"},
    );
    defer vocab.deinit();

    const n = norm.base("dospalabras");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expect(
        r.configuracion_valida,
    );

    try std.testing.expectEqualStrings(
        "dospalabras",
        r.texto,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.cambios.len,
    );

    try std.testing.expect(
        axf07ContieneDiagnostico(
            r.dudosas,
            "sin candidato dentro del umbral",
        ),
    );
}
test "AXF-07 CP-25: identidad de metadatos sin correcciones" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{ "tu", "agua", "el" },
    );
    defer vocab.deinit();

    const n = norm.base("¿Tú agua Él 26?");
    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r.cambios.len,
    );

    try std.testing.expectEqualStrings(
        n.texto,
        r.normalizado.texto,
    );

    try std.testing.expectEqualSlices(
        usize,
        n.orig,
        r.normalizado.orig,
    );

    try std.testing.expectEqualSlices(
        bool,
        n.mayus,
        r.normalizado.mayus,
    );

    try std.testing.expectEqualSlices(
        bool,
        n.acento,
        r.normalizado.acento,
    );

    try std.testing.expectEqual(
        n.pregunta,
        r.normalizado.pregunta,
    );
}
test "AXF-07 CP-26: conversion numerica despues de corregir" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{ "quince", "naves" },
    );
    defer vocab.deinit();

    const n = norm.normalizar(
        s.cx,
        "¿Quinze naves?",
    );

    const toks = lexer.analizar(n);

    const r = corrector.corregir(
        s.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expect(
        r.configuracion_valida,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        r.cambios.len,
    );

    try std.testing.expectEqualStrings(
        " quince naves?",
        r.normalizado.texto,
    );

    const final = norm.numerosEnLetras(
        s.cx,
        r.normalizado,
    );

    try std.testing.expectEqualStrings(
        " 15 naves?",
        final.texto,
    );

    const nuevos = lexer.analizar(final);

    try std.testing.expectEqual(
        @as(usize, 3),
        nuevos.len,
    );

    try std.testing.expectEqual(
        lexer.Clase.numero,
        nuevos[0].clase,
    );

    try std.testing.expectEqualStrings(
        "15",
        nuevos[0].lexema,
    );

    try std.testing.expectEqual(
        @as(usize, 2),
        nuevos[0].orig,
    );

    try std.testing.expectEqual(
        @as(usize, 9),
        nuevos[1].orig,
    );

    try std.testing.expectEqual(
        @as(usize, 14),
        nuevos[2].orig,
    );

    try std.testing.expect(final.pregunta);

    try std.testing.expectEqual(
        final.texto.len,
        final.orig.len,
    );

    try std.testing.expectEqual(
        final.texto.len,
        final.mayus.len,
    );

    try std.testing.expectEqual(
        final.texto.len,
        final.acento.len,
    );
}
test "AXF-07 CP-27: traduccion integrada de numero corregido" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const referencia = try traductor.traducir(
        &s,
        "Quince naves llegaron",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        referencia.estado,
    );

    const resultado = try traductor.traducir(
        &s,
        "Quinze naves llegaron",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        resultado.estado,
    );

    try std.testing.expect(
        resultado.kethari.valida,
    );

    try std.testing.expect(
        resultado.ozh.valida,
    );

    try std.testing.expectEqualStrings(
        referencia.kethari.texto,
        resultado.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        referencia.ozh.texto,
        resultado.ozh.texto,
    );

    try std.testing.expectEqualStrings(
        "ra-sel kumesh vinok",
        resultado.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "15 naves llegaron",
        resultado.corregido,
    );

    try std.testing.expectEqual(
        @as(usize, 3),
        resultado.tokens.len,
    );

    try std.testing.expectEqual(
        lexer.Clase.numero,
        resultado.tokens[0].clase,
    );

    try std.testing.expectEqualStrings(
        "15",
        resultado.tokens[0].lexema,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        resultado.tokens[0].orig,
    );

    try std.testing.expectEqual(
        @as(usize, 7),
        resultado.tokens[1].orig,
    );
}
test "AXF-07 CP-28: umbrales mediante carga externa" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const antes = try axf07PrepararAislado(&d);

    var vocab = try axf07Vocabulario(
        &.{"agua"},
    );
    defer vocab.deinit();

    const n = norm.base("agau");
    const toks = lexer.analizar(n);

    const r1 = corrector.corregir(
        antes.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r1.cambios.len,
    );

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "reglas_corrector.txt",
        .data = "REGLA|es|corrector.dist_corta|2\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        u.alloc(),
        "reglas_corrector.txt",
    );

    const stats = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(
        stats.revision != null,
    );

    const despues = try traductor.iniciar(&d);

    try std.testing.expectEqual(
        @as(?u32, 2),
        despues.cx.reglaIntEstricta(
            "es",
            "corrector.dist_corta",
        ),
    );

    const r2 = corrector.corregir(
        despues.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        r2.cambios.len,
    );

    try std.testing.expectEqualStrings(
        "agua",
        r2.texto,
    );

    try std.testing.expectEqual(
        @as(u32, 2),
        r2.cambios[0].dist,
    );

    const r3 = corrector.corregir(
        antes.cx,
        &vocab,
        n,
        toks,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        r3.cambios.len,
    );
}
test "AXF-07 CP-29: traduccion sin correccion automatica" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    _ = s.cx.reglas.remove(
        "es.corrector.dist_corta",
    );

    try std.testing.expect(
        corrector.obtenerConfiguracion(s.cx) == null,
    );

    const resultado = try traductor.traducir(
        &s,
        "Quince naves llegaron",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        resultado.estado,
    );

    try std.testing.expect(
        resultado.kethari.valida,
    );

    try std.testing.expect(
        resultado.ozh.valida,
    );

    try std.testing.expectEqualStrings(
        "ra-sel kumesh vinok",
        resultado.kethari.texto,
    );

    const n = norm.base("agva");

    var vocab = try axf07Vocabulario(
        &.{"agua"},
    );
    defer vocab.deinit();

    const corr = corrector.corregir(
        s.cx,
        &vocab,
        n,
        lexer.analizar(n),
    );

    try std.testing.expect(
        !corr.configuracion_valida,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        corr.cambios.len,
    );

    try std.testing.expectEqualStrings(
        "agva",
        corr.texto,
    );

    try std.testing.expect(
        corr.motivo_configuracion.len > 0,
    );
}
fn axf08ContieneAnalisis(
    analisis: []const morfo.Analisis,
    lema: []const u8,
    tiempo: ir.Tiempo,
    persona: u8,
    plural: bool,
) bool {
    for (analisis) |a| {
        if (u.eq(a.lema, lema) and
            a.tiempo == tiempo and
            a.persona == persona and
            a.plural == plural)
        {
            return true;
        }
    }

    return false;
}
test "AXF-08 CP-01: conjugaciones regulares en presente" {
    const s = try preparar();

    const Caso = struct {
        forma: []const u8,
        lema: []const u8,
        persona: u8,
        plural: bool,
    };

    const casos = [_]Caso{
        .{
            .forma = "envio",
            .lema = "enviar",
            .persona = 1,
            .plural = false,
        },
        .{
            .forma = "envias",
            .lema = "enviar",
            .persona = 2,
            .plural = false,
        },
        .{
            .forma = "envia",
            .lema = "enviar",
            .persona = 3,
            .plural = false,
        },
        .{
            .forma = "enviamos",
            .lema = "enviar",
            .persona = 1,
            .plural = true,
        },
        .{
            .forma = "envian",
            .lema = "enviar",
            .persona = 3,
            .plural = true,
        },
    };

    for (casos) |c| {
        const a = morfo.analizar(
            s.cx,
            c.forma,
            false,
        );

        try std.testing.expect(
            axf08ContieneAnalisis(
                a,
                c.lema,
                .presente,
                c.persona,
                c.plural,
            ),
        );
    }
}
test "AXF-08 CP-02: conjugaciones regulares en pasado" {
    const s = try preparar();

    const Caso = struct {
        forma: []const u8,
        persona: u8,
        plural: bool,
        acento: bool,
    };

    const casos = [_]Caso{
        .{ .forma = "envie", .persona = 1, .plural = false, .acento = true },
        .{ .forma = "enviaste", .persona = 2, .plural = false, .acento = false },
        .{ .forma = "envio", .persona = 3, .plural = false, .acento = true },
        .{ .forma = "enviamos", .persona = 1, .plural = true, .acento = false },
        .{ .forma = "enviaron", .persona = 3, .plural = true, .acento = false },
    };

    for (casos) |c| {
        const a = morfo.analizar(
            s.cx,
            c.forma,
            c.acento,
        );

        try std.testing.expect(
            axf08ContieneAnalisis(
                a,
                "enviar",
                .pasado,
                c.persona,
                c.plural,
            ),
        );
    }
}
test "AXF-08 CP-03: conjugaciones regulares en futuro" {
    const s = try preparar();

    const Caso = struct {
        forma: []const u8,
        persona: u8,
        plural: bool,
    };

    const casos = [_]Caso{
        .{ .forma = "enviare", .persona = 1, .plural = false },
        .{ .forma = "enviaras", .persona = 2, .plural = false },
        .{ .forma = "enviara", .persona = 3, .plural = false },
        .{ .forma = "enviaremos", .persona = 1, .plural = true },
        .{ .forma = "enviaran", .persona = 3, .plural = true },
    };

    for (casos) |c| {
        const a = morfo.analizar(
            s.cx,
            c.forma,
            false,
        );

        try std.testing.expect(
            axf08ContieneAnalisis(
                a,
                "enviar",
                .futuro,
                c.persona,
                c.plural,
            ),
        );
    }
}
test "AXF-08 CP-04: reconocimiento de verbos irregulares" {
    const s = try preparar();

    const Caso = struct {
        forma: []const u8,
        lema: []const u8,
        tiempo: ir.Tiempo,
        persona: u8,
        plural: bool,
    };

    const casos = [_]Caso{
        .{ .forma = "vendran", .lema = "venir", .tiempo = .futuro, .persona = 3, .plural = true },
        .{ .forma = "vimos", .lema = "ver", .tiempo = .pasado, .persona = 1, .plural = true },
        .{ .forma = "viste", .lema = "ver", .tiempo = .pasado, .persona = 2, .plural = false },
        .{ .forma = "quieren", .lema = "querer", .tiempo = .presente, .persona = 3, .plural = true },
        .{ .forma = "quisieron", .lema = "querer", .tiempo = .pasado, .persona = 3, .plural = true },
        .{ .forma = "querran", .lema = "querer", .tiempo = .futuro, .persona = 3, .plural = true },
        .{ .forma = "soy", .lema = "ser", .tiempo = .presente, .persona = 1, .plural = false },
        .{ .forma = "estuvieron", .lema = "estar", .tiempo = .pasado, .persona = 3, .plural = true },
        .{ .forma = "van", .lema = "ir", .tiempo = .presente, .persona = 3, .plural = true },
    };

    for (casos) |c| {
        const a = morfo.analizar(
            s.cx,
            c.forma,
            false,
        );

        try std.testing.expect(
            axf08ContieneAnalisis(
                a,
                c.lema,
                c.tiempo,
                c.persona,
                c.plural,
            ),
        );
    }
}
test "AXF-08 CP-05: rechazo de regularizaciones incorrectas" {
    const s = try preparar();

    const incorrectas = [_][]const u8{
        "quero",
        "queren",
        "veno",
        "venen",
        "veniran",
        "quereran",
        "llege",
    };

    for (incorrectas) |forma| {
        const a = morfo.analizar(
            s.cx,
            forma,
            false,
        );

        if (a.len != 0) {
            std.debug.print(
                "\nForma incorrecta aceptada: {s}\n",
                .{forma},
            );
        }

        try std.testing.expectEqual(
            @as(usize, 0),
            a.len,
        );
    }
}
test "AXF-08 CP-06: prioridad de lecturas por acento" {
    const s = try preparar();

    const sin_tilde = morfo.analizar(
        s.cx,
        "envio",
        false,
    );

    const con_tilde = morfo.analizar(
        s.cx,
        "envio",
        true,
    );

    try std.testing.expect(sin_tilde.len >= 2);
    try std.testing.expect(con_tilde.len >= 2);

    try std.testing.expectEqual(
        ir.Tiempo.presente,
        sin_tilde[0].tiempo,
    );

    try std.testing.expectEqual(
        @as(u8, 1),
        sin_tilde[0].persona,
    );

    try std.testing.expectEqual(
        ir.Tiempo.pasado,
        con_tilde[0].tiempo,
    );

    try std.testing.expectEqual(
        @as(u8, 3),
        con_tilde[0].persona,
    );

    try std.testing.expect(
        axf08ContieneAnalisis(
            con_tilde,
            "enviar",
            .presente,
            1,
            false,
        ),
    );
}
test "AXF-08 CP-07: ambiguedad temporal de enviamos" {
    const s = try preparar();

    const a = morfo.analizar(
        s.cx,
        "enviamos",
        false,
    );

    try std.testing.expect(
        axf08ContieneAnalisis(
            a,
            "enviar",
            .presente,
            1,
            true,
        ),
    );

    try std.testing.expect(
        axf08ContieneAnalisis(
            a,
            "enviar",
            .pasado,
            1,
            true,
        ),
    );
}
test "AXF-08 CP-08: formas verbales desconocidas" {
    const s = try preparar();

    const palabras = [_][]const u8{
        "",
        "zzqx",
        "zzqxaron",
        "zzqxemos",
        "zzqxiran",
    };

    for (palabras) |palabra| {
        const a = morfo.analizar(
            s.cx,
            palabra,
            false,
        );

        try std.testing.expectEqual(
            @as(usize, 0),
            a.len,
        );
    }
}
test "AXF-08 CP-09: reglas morfologicas invalidas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const s = try traductor.iniciar(&d);

    var reglas = u.List(
        @import("ctx.zig").Morfo,
    ){};

    for (s.cx.morfo) |m| {
        reglas.add(m);
    }

    // Regla con tiempo inexistente.
    reglas.add(.{
        .irregular = true,
        .forma = "zzqx",
        .lema = "enviar",
        .tiempo = "desconocido",
        .persona = 1,
        .plural = false,
        .acento = false,
    });

    // Regla con persona gramatical inexistente.
    reglas.add(.{
        .irregular = true,
        .forma = "zzqy",
        .lema = "enviar",
        .tiempo = "pres",
        .persona = 4,
        .plural = false,
        .acento = false,
    });

    s.cx.morfo = reglas.slice();

    try std.testing.expectEqual(
        @as(usize, 0),
        morfo.analizar(
            s.cx,
            "zzqx",
            false,
        ).len,
    );

    try std.testing.expectEqual(
        @as(usize, 0),
        morfo.analizar(
            s.cx,
            "zzqy",
            false,
        ).len,
    );

    // El contexto sigue reconociendo formas validas.
    try std.testing.expect(
        axf08ContieneAnalisis(
            morfo.analizar(
                s.cx,
                "enviaron",
                false,
            ),
            "enviar",
            .pasado,
            3,
            true,
        ),
    );
}
fn axf08Parsear(
    cx: *@import("ctx.zig").Ctx,
    texto: []const u8,
) parser.Resultado {
    const n = norm.normalizar(cx, texto);
    const tokens = lexer.analizar(n);

    var hay_mayus = false;

    for (tokens) |t| {
        if (t.mayus) {
            hay_mayus = true;
        }
    }

    const clasificados = parser.clasificar(
        cx,
        tokens,
    );

    return parser.parsear(
        cx,
        clasificados,
        n.pregunta,
        hay_mayus,
    );
}

fn axf08EsperarIR(
    cx: *@import("ctx.zig").Ctx,
    texto: []const u8,
) !ir.IR {
    const resultado = axf08Parsear(
        cx,
        texto,
    );

    switch (resultado) {
        .ok => |r| return r,
        .err => |motivo| {
            std.debug.print(
                "\nOracion rechazada: {s}\nMotivo: {s}\n",
                .{ texto, motivo },
            );

            return error.TestUnexpectedResult;
        },
    }
}

fn axf08EsperarError(
    cx: *@import("ctx.zig").Ctx,
    texto: []const u8,
    fragmento: []const u8,
) !void {
    const resultado = axf08Parsear(
        cx,
        texto,
    );

    switch (resultado) {
        .ok => |r| {
            std.debug.print(
                "\nOracion incorrectamente aceptada: {s}\nIR: {s}\n",
                .{ texto, ir.arbol(r) },
            );

            return error.TestUnexpectedResult;
        },
        .err => |motivo| {
            if (std.mem.indexOf(
                u8,
                motivo,
                fragmento,
            ) == null) {
                std.debug.print(
                    "\nOracion: {s}\nError esperado: {s}\nError obtenido: {s}\n",
                    .{ texto, fragmento, motivo },
                );

                return error.TestUnexpectedResult;
            }
        },
    }
}
test "AXF-08 CP-10: concordancia pronominal singular" {
    const s = try preparar();

    const Caso = struct {
        texto: []const u8,
        pronombre: []const u8,
    };

    const casos = [_]Caso{
        .{ .texto = "Yo quiero paz", .pronombre = "yo" },
        .{ .texto = "Tú quieres paz", .pronombre = "tu" },
        .{ .texto = "Usted quiere paz", .pronombre = "usted" },
        .{ .texto = "Él quiere paz", .pronombre = "el" },
        .{ .texto = "Ella quiere paz", .pronombre = "ella" },
    };

    for (casos) |c| {
        const r = try axf08EsperarIR(
            s.cx,
            c.texto,
        );

        try std.testing.expect(r.sujeto != null);
        try std.testing.expect(r.sujeto.?.pron != null);

        try std.testing.expectEqualStrings(
            c.pronombre,
            r.sujeto.?.pron.?,
        );

        try std.testing.expectEqualStrings(
            "querer",
            r.verbo,
        );

        try std.testing.expectEqual(
            ir.Tiempo.presente,
            r.tiempo,
        );

        try std.testing.expect(!r.pregunta);
        try std.testing.expect(!r.neg);
    }
}
test "AXF-08 CP-11: rechazo de discordancia singular" {
    const s = try preparar();

    const casos = [_][]const u8{
        "Yo quiere paz",
        "Yo quieres paz",
        "Tú quiere paz",
        "Tú quiero paz",
        "Usted quieres paz",
        "Él quieres paz",
        "Ella quieres paz",
        "Ella quiero paz",
    };

    for (casos) |texto| {
        try axf08EsperarError(
            s.cx,
            texto,
            "no concuerda",
        );
    }
}
test "AXF-08 CP-12: concordancia pronominal plural" {
    const s = try preparar();

    const Caso = struct {
        texto: []const u8,
        pronombre: []const u8,
    };

    const casos = [_]Caso{
        .{ .texto = "Nosotros queremos paz", .pronombre = "nosotros" },
        .{ .texto = "Ustedes quieren paz", .pronombre = "ustedes" },
        .{ .texto = "Ellos quieren paz", .pronombre = "ellos" },
        .{ .texto = "Ellas quieren paz", .pronombre = "ellas" },
    };

    for (casos) |c| {
        const r = try axf08EsperarIR(
            s.cx,
            c.texto,
        );

        try std.testing.expect(r.sujeto != null);
        try std.testing.expect(r.sujeto.?.pron != null);

        try std.testing.expectEqualStrings(
            c.pronombre,
            r.sujeto.?.pron.?,
        );

        try std.testing.expectEqualStrings(
            "querer",
            r.verbo,
        );
    }
}
test "AXF-08 CP-13: rechazo de discordancia plural" {
    const s = try preparar();

    const casos = [_][]const u8{
        "Nosotros quieren paz",
        "Nosotros quiere paz",
        "Ustedes queremos paz",
        "Ustedes quiere paz",
        "Ellos queremos paz",
        "Ellas quiere paz",
        "Yo quieren paz",
    };

    for (casos) |texto| {
        try axf08EsperarError(
            s.cx,
            texto,
            "no concuerda",
        );
    }
}
test "AXF-08 CP-14: concordancia de sujetos nominales" {
    const s = try preparar();

    const singular = try axf08EsperarIR(
        s.cx,
        "La nave llegará",
    );

    try std.testing.expect(
        singular.sujeto != null,
    );

    try std.testing.expectEqualStrings(
        "nave",
        singular.sujeto.?.nombre.?,
    );

    try std.testing.expect(
        !singular.sujeto.?.plural,
    );

    const plural = try axf08EsperarIR(
        s.cx,
        "Las naves llegarán",
    );

    try std.testing.expect(
        plural.sujeto != null,
    );

    try std.testing.expectEqualStrings(
        "nave",
        plural.sujeto.?.nombre.?,
    );

    try std.testing.expect(
        plural.sujeto.?.plural,
    );

    try axf08EsperarError(
        s.cx,
        "La nave llegarán",
        "no concuerda",
    );

    try axf08EsperarError(
        s.cx,
        "Las naves llegará",
        "no concuerda",
    );
}
test "AXF-08 CP-15: futuro perifrastico" {
    const s = try preparar();

    const Caso = struct {
        texto: []const u8,
        pronombre: []const u8,
    };

    const casos = [_]Caso{
        .{ .texto = "Yo voy a llegar", .pronombre = "yo" },
        .{ .texto = "Tú vas a llegar", .pronombre = "tu" },
        .{ .texto = "Él va a llegar", .pronombre = "el" },
        .{ .texto = "Nosotros vamos a llegar", .pronombre = "nosotros" },
        .{ .texto = "Ustedes van a llegar", .pronombre = "ustedes" },
    };

    for (casos) |c| {
        const r = try axf08EsperarIR(
            s.cx,
            c.texto,
        );

        try std.testing.expectEqual(
            ir.Tiempo.futuro,
            r.tiempo,
        );

        try std.testing.expectEqualStrings(
            "llegar",
            r.verbo,
        );

        try std.testing.expectEqualStrings(
            c.pronombre,
            r.sujeto.?.pron.?,
        );
    }

    try axf08EsperarError(
        s.cx,
        "Tú va a llegar",
        "no concuerda",
    );

    try axf08EsperarError(
        s.cx,
        "Nosotros van a llegar",
        "no concuerda",
    );
}
test "AXF-08 CP-16: negacion verbal" {
    const s = try preparar();

    const afirmativa = try axf08EsperarIR(
        s.cx,
        "Nosotros queremos paz",
    );

    const negativa = try axf08EsperarIR(
        s.cx,
        "Nosotros no queremos paz",
    );

    try std.testing.expect(!afirmativa.neg);
    try std.testing.expect(negativa.neg);

    try std.testing.expectEqualStrings(
        afirmativa.verbo,
        negativa.verbo,
    );

    try std.testing.expectEqualStrings(
        afirmativa.sujeto.?.pron.?,
        negativa.sujeto.?.pron.?,
    );

    try std.testing.expectEqualStrings(
        "paz",
        negativa.objeto.?.nombre.?,
    );

    const futuro = try axf08EsperarIR(
        s.cx,
        "Nosotros no vamos a llegar",
    );

    try std.testing.expect(futuro.neg);

    try std.testing.expectEqual(
        ir.Tiempo.futuro,
        futuro.tiempo,
    );
}
test "AXF-08 CP-17: preguntas cerradas" {
    const s = try preparar();

    const pregunta = try axf08EsperarIR(
        s.cx,
        "¿Ustedes quieren paz?",
    );

    try std.testing.expect(pregunta.pregunta);
    try std.testing.expect(pregunta.interr == null);
    try std.testing.expect(!pregunta.neg);

    const afirmacion = try axf08EsperarIR(
        s.cx,
        "Ustedes quieren paz",
    );

    try std.testing.expect(!afirmacion.pregunta);
    try std.testing.expect(afirmacion.interr == null);

    const negativa = try axf08EsperarIR(
        s.cx,
        "¿Ustedes no quieren paz?",
    );

    try std.testing.expect(negativa.pregunta);
    try std.testing.expect(negativa.neg);
}
test "AXF-08 CP-18: interrogativos adverbiales" {
    const s = try preparar();

    const cuando = try axf08EsperarIR(
        s.cx,
        "¿Cuándo vendrán ustedes?",
    );

    try std.testing.expect(cuando.pregunta);
    try std.testing.expect(cuando.interr != null);

    try std.testing.expectEqualStrings(
        "cuando",
        cuando.interr.?.palabra,
    );

    try std.testing.expectEqual(
        ir.Rol.adv,
        cuando.interr.?.rol,
    );

    try std.testing.expectEqual(
        ir.Tiempo.futuro,
        cuando.tiempo,
    );

    const donde = try axf08EsperarIR(
        s.cx,
        "¿Dónde está la nave?",
    );

    try std.testing.expect(donde.pregunta);
    try std.testing.expect(donde.interr != null);

    try std.testing.expectEqualStrings(
        "donde",
        donde.interr.?.palabra,
    );

    try std.testing.expectEqual(
        ir.Rol.adv,
        donde.interr.?.rol,
    );

    try std.testing.expectEqualStrings(
        "nave",
        donde.sujeto.?.nombre.?,
    );
}
test "AXF-08 CP-19: consumo completo de la entrada" {
    const s = try preparar();

    const valida = try axf08EsperarIR(
        s.cx,
        "¿Ustedes quieren paz??",
    );

    try std.testing.expect(valida.pregunta);

    try axf08EsperarError(
        s.cx,
        "¿Ustedes quieren paz? Nosotros queremos paz",
        "después del signo de pregunta",
    );

    try axf08EsperarError(
        s.cx,
        "Ustedes quieren paz nave",
        "sobran palabras",
    );

    try axf08EsperarError(
        s.cx,
        "Ustedes",
        "verbo",
    );

    try axf08EsperarError(
        s.cx,
        "Ustedes quieren zzqx",
        "palabras sin significado conocido",
    );
}
test "AXF-08 CP-20: interrogativo de sujeto" {
    const s = try preparar();

    const r = try axf08EsperarIR(
        s.cx,
        "¿Quién envió el mensaje?",
    );

    try std.testing.expect(r.pregunta);
    try std.testing.expect(r.interr != null);

    try std.testing.expectEqualStrings(
        "quien",
        r.interr.?.palabra,
    );

    try std.testing.expectEqual(
        ir.Rol.sujeto,
        r.interr.?.rol,
    );

    try std.testing.expectEqual(
        ir.Tiempo.pasado,
        r.tiempo,
    );

    try std.testing.expectEqualStrings(
        "enviar",
        r.verbo,
    );

    try std.testing.expect(r.sujeto == null);
    try std.testing.expect(r.objeto != null);

    try std.testing.expectEqualStrings(
        "mensaje",
        r.objeto.?.nombre.?,
    );
}
test "AXF-08 CP-21: interrogativo de objeto" {
    const s = try preparar();

    const quien = try axf08EsperarIR(
        s.cx,
        "¿A quién escuchan ustedes?",
    );

    try std.testing.expect(quien.pregunta);
    try std.testing.expect(quien.interr != null);

    try std.testing.expectEqualStrings(
        "quien",
        quien.interr.?.palabra,
    );

    try std.testing.expectEqual(
        ir.Rol.objeto,
        quien.interr.?.rol,
    );

    try std.testing.expectEqualStrings(
        "escuchar",
        quien.verbo,
    );

    try std.testing.expectEqualStrings(
        "ustedes",
        quien.sujeto.?.pron.?,
    );

    try std.testing.expect(quien.objeto == null);

    const que = try axf08EsperarIR(
        s.cx,
        "¿Qué quieren ustedes?",
    );

    try std.testing.expect(que.pregunta);
    try std.testing.expect(que.interr != null);

    try std.testing.expectEqualStrings(
        "que",
        que.interr.?.palabra,
    );

    try std.testing.expectEqual(
        ir.Rol.objeto,
        que.interr.?.rol,
    );

    try std.testing.expectEqualStrings(
        "ustedes",
        que.sujeto.?.pron.?,
    );

    try std.testing.expect(que.objeto == null);
}
test "AXF-08 CP-22: interrogacion de cantidad como sujeto" {
    const s = try preparar();

    const r = try axf08EsperarIR(
        s.cx,
        "¿Cuántas naves llegaron?",
    );

    try std.testing.expect(r.pregunta);
    try std.testing.expect(r.interr != null);

    try std.testing.expectEqualStrings(
        "cuantos",
        r.interr.?.palabra,
    );

    try std.testing.expectEqual(
        ir.Rol.sujeto,
        r.interr.?.rol,
    );

    try std.testing.expect(r.sujeto != null);

    try std.testing.expectEqualStrings(
        "nave",
        r.sujeto.?.nombre.?,
    );

    try std.testing.expect(r.sujeto.?.cuantos);
    try std.testing.expect(r.sujeto.?.plural);
    try std.testing.expect(r.sujeto.?.num == null);
    try std.testing.expect(r.objeto == null);

    try std.testing.expectEqual(
        ir.Tiempo.pasado,
        r.tiempo,
    );
}
test "AXF-08 CP-23: interrogacion de cantidad como objeto" {
    const s = try preparar();

    const r = try axf08EsperarIR(
        s.cx,
        "¿Cuántas estrellas vimos nosotros?",
    );

    try std.testing.expect(r.pregunta);
    try std.testing.expect(r.interr != null);

    try std.testing.expectEqualStrings(
        "cuantos",
        r.interr.?.palabra,
    );

    try std.testing.expectEqual(
        ir.Rol.objeto,
        r.interr.?.rol,
    );

    try std.testing.expectEqualStrings(
        "nosotros",
        r.sujeto.?.pron.?,
    );

    try std.testing.expect(r.objeto != null);

    try std.testing.expectEqualStrings(
        "estrella",
        r.objeto.?.nombre.?,
    );

    try std.testing.expect(r.objeto.?.cuantos);
    try std.testing.expect(r.objeto.?.plural);
    try std.testing.expect(r.objeto.?.num == null);
}
test "AXF-08 CP-24: sujeto omitido mediante reglas externas" {
    const s = try preparar();

    const Caso = struct {
        texto: []const u8,
        regla: []const u8,
    };

    const casos = [_]Caso{
        .{
            .texto = "Quiero paz",
            .regla = "omitido.1s",
        },
        .{
            .texto = "Quieres paz",
            .regla = "omitido.2s",
        },
        .{
            .texto = "Quiere paz",
            .regla = "omitido.3s",
        },
        .{
            .texto = "Queremos paz",
            .regla = "omitido.1p",
        },
        .{
            .texto = "Quieren paz",
            .regla = "omitido.3p",
        },
    };

    for (casos) |c| {
        const esperado = s.cx.regla(
            "es",
            c.regla,
        ) orelse return error.TestUnexpectedResult;

        const r = try axf08EsperarIR(
            s.cx,
            c.texto,
        );

        try std.testing.expect(r.sujeto != null);
        try std.testing.expect(r.sujeto.?.pron != null);

        try std.testing.expectEqualStrings(
            esperado,
            r.sujeto.?.pron.?,
        );

        var aviso_encontrado = false;

        for (r.avisos) |aviso| {
            if (std.mem.indexOf(
                u8,
                aviso,
                "sujeto omitido",
            ) != null) {
                aviso_encontrado = true;
            }
        }

        try std.testing.expect(aviso_encontrado);
    }
}
test "AXF-08 CP-25: sujeto omitido sin regla disponible" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    try std.testing.expect(
        s.cx.reglas.remove("es.omitido.1s"),
    );

    try axf08EsperarError(
        s.cx,
        "Quiero paz",
        "sujeto omitido y no hay regla",
    );

    const explicito = try axf08EsperarIR(
        s.cx,
        "Yo quiero paz",
    );

    try std.testing.expectEqualStrings(
        "yo",
        explicito.sujeto.?.pron.?,
    );
}
test "AXF-08 CP-26: conservacion de posesivos" {
    const s = try preparar();

    const r = try axf08EsperarIR(
        s.cx,
        "Ellos visitaron nuestro mundo",
    );

    try std.testing.expectEqualStrings(
        "ellos",
        r.sujeto.?.pron.?,
    );

    try std.testing.expectEqualStrings(
        "visitar",
        r.verbo,
    );

    try std.testing.expectEqual(
        ir.Tiempo.pasado,
        r.tiempo,
    );

    try std.testing.expect(r.objeto != null);

    try std.testing.expectEqualStrings(
        "mundo",
        r.objeto.?.nombre.?,
    );

    try std.testing.expect(
        r.objeto.?.poseedor != null,
    );

    try std.testing.expectEqualStrings(
        "nosotros",
        r.objeto.?.poseedor.?,
    );

    const arbol = ir.arbol(r);

    try std.testing.expect(
        std.mem.indexOf(
            u8,
            arbol,
            "poseedor=nosotros",
        ) != null,
    );
}
test "AXF-08 CP-27: determinante negativo en IR y arbol" {
    const s = try preparar();

    const r = try axf08EsperarIR(
        s.cx,
        "Nosotros no vimos ninguna nave",
    );

    try std.testing.expect(r.neg);
    try std.testing.expect(r.objeto != null);

    try std.testing.expectEqualStrings(
        "nave",
        r.objeto.?.nombre.?,
    );

    try std.testing.expect(
        r.objeto.?.determinante_negativo,
    );

    const arbol = ir.arbol(r);

    try std.testing.expect(
        std.mem.indexOf(
            u8,
            arbol,
            "determinante_negativo",
        ) != null,
    );

    try std.testing.expect(
        std.mem.indexOf(
            u8,
            arbol,
            "neg=si",
        ) != null,
    );

    const afirmativa = try axf08EsperarIR(
        s.cx,
        "Nosotros vimos una nave",
    );

    try std.testing.expect(!afirmativa.neg);

    try std.testing.expect(
        !afirmativa.objeto.?.determinante_negativo,
    );
}
test "AXF-08 CP-28: cantidad y numero gramatical en IR" {
    const s = try preparar();

    const plural = try axf08EsperarIR(
        s.cx,
        "Nosotros vimos veintiséis estrellas",
    );

    try std.testing.expect(plural.objeto != null);
    try std.testing.expect(plural.objeto.?.num != null);

    try std.testing.expectEqual(
        @as(u32, 26),
        plural.objeto.?.num.?,
    );

    try std.testing.expect(
        plural.objeto.?.plural,
    );

    try std.testing.expectEqualStrings(
        "estrella",
        plural.objeto.?.nombre.?,
    );

    const singular = try axf08EsperarIR(
        s.cx,
        "Nosotros vimos 1 estrella",
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        singular.objeto.?.num.?,
    );

    try std.testing.expect(
        !singular.objeto.?.plural,
    );

    const arbol = ir.arbol(plural);

    try std.testing.expect(
        std.mem.indexOf(
            u8,
            arbol,
            "num=26",
        ) != null,
    );
}
test "AXF-08 CP-29: representacion de atributos nominales" {
    const nominal = ir.NP{
        .nombre = "estrella",
        .hint = "sentido_prueba",
        .plural = true,
        .num = 26,
        .poseedor = "nosotros",
    };

    const texto = ir.npTexto(nominal);

    const fragmentos = [_][]const u8{
        "nombre=estrella",
        "sentido=sentido_prueba",
        "plural",
        "num=26",
        "poseedor=nosotros",
    };

    for (fragmentos) |fragmento| {
        try std.testing.expect(
            std.mem.indexOf(
                u8,
                texto,
                fragmento,
            ) != null,
        );
    }

    const interrogativo = ir.NP{
        .nombre = "nave",
        .plural = true,
        .cuantos = true,
    };

    try std.testing.expect(
        std.mem.indexOf(
            u8,
            ir.npTexto(interrogativo),
            "cuantos",
        ) != null,
    );

    const negativo = ir.NP{
        .nombre = "nave",
        .determinante_negativo = true,
    };

    try std.testing.expect(
        std.mem.indexOf(
            u8,
            ir.npTexto(negativo),
            "determinante_negativo",
        ) != null,
    );

    try std.testing.expectEqualStrings(
        "(np pron=yo)",
        ir.npTexto(ir.NP{ .pron = "yo" }),
    );

    try std.testing.expectEqualStrings(
        "-",
        ir.npTexto(null),
    );
}
test "AXF-08 CP-30: representacion completa de una oracion" {
    const r = ir.IR{
        .pregunta = true,
        .interr = .{
            .palabra = "cuantos",
            .rol = .objeto,
        },
        .neg = true,
        .tiempo = .futuro,
        .verbo = "ver",
        .sujeto = .{
            .pron = "nosotros",
            .hint = "excl",
        },
        .objeto = .{
            .nombre = "estrella",
            .plural = true,
            .cuantos = true,
        },
    };

    const esperado =
        "(oracion tipo=pregunta interr=cuantos:objeto neg=si tiempo=futuro verbo=ver raiz=- persona=- numero=- futuro_perifrastico=no sujeto=(np pron=nosotros sentido=excl) objeto=(np nombre=estrella plural cuantos))";

    try std.testing.expectEqualStrings(
        esperado,
        ir.arbol(r),
    );
}
test "AXF-08 CP-31: coherencia entre morfologia y vocabulario" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    const formas = morfo.formas(s.cx);

    try std.testing.expect(formas.len > 0);

    var conjugaciones: usize = 0;

    for (formas) |forma| {
        // Los infinitivos pertenecen al vocabulario,
        // pero no necesitan una lectura conjugada.
        if (morfo.esInfinitivo(s.cx, forma)) {
            continue;
        }

        const lecturas = morfo.analizar(
            s.cx,
            forma,
            false,
        );

        if (lecturas.len == 0) {
            std.debug.print(
                "\nForma sin analisis morfologico: {s}\n",
                .{forma},
            );

            return error.TestUnexpectedResult;
        }

        for (lecturas) |lectura| {
            try std.testing.expect(
                lectura.persona >= 1 and
                    lectura.persona <= 3,
            );
        }

        conjugaciones += 1;
    }

    try std.testing.expect(conjugaciones > 0);
}
// ============================================================
// AXF-09: errores y estados de procesamiento.
// ============================================================

fn axf09Cantidad(
    d: *dbm.Db,
    sql: []const u8,
    args: anytype,
) !i64 {
    var q = try d.prep(sql);
    defer q.done();

    try q.bind(args);

    if (!try q.step()) {
        return error.TestUnexpectedResult;
    }

    return q.int(0);
}

fn axf09VerificarEstado(
    d: *dbm.Db,
    id: i64,
    estado: []const u8,
    original: []const u8,
) !void {
    var q = try d.prep(
        "SELECT estado,original,motivo,fecha " ++
            "FROM preguntas WHERE id=?",
    );

    defer q.done();

    try q.bind(.{id});

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        estado,
        q.txt(0),
    );

    try std.testing.expectEqualStrings(
        original,
        q.txt(1),
    );

    try std.testing.expect(q.txt(3).len > 0);

    if (u.eq(estado, "error")) {
        try std.testing.expect(q.txt(2).len > 0);
    }
}

fn axf09VerificarError(
    d: *dbm.Db,
    r: traductor.Resultado,
    original: []const u8,
) !void {
    try std.testing.expectEqualStrings(
        "error",
        r.estado,
    );

    try std.testing.expect(r.id > 0);
    try std.testing.expect(r.motivo.len > 0);

    try std.testing.expect(!r.kethari.valida);
    try std.testing.expect(!r.ozh.valida);

    try std.testing.expect(d.enAutocommit());

    try axf09VerificarEstado(
        d,
        r.id,
        "error",
        original,
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=?",
            .{r.id},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            d,
            "SELECT COUNT(*) FROM correcciones " ++
                "WHERE pregunta_id=?",
            .{r.id},
        ),
    );
}
test "AXF-09 CP-01: persistencia completa de una traduccion" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const original = "Nosotros queremos paz";

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        r.estado,
    );

    try std.testing.expect(r.kethari.valida);
    try std.testing.expect(r.ozh.valida);
    try std.testing.expect(d.enAutocommit());

    try axf09VerificarEstado(
        &d,
        r.id,
        "traducida",
        original,
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=? AND valida=1 " ++
                "AND validacion_ejecutada=1",
            .{r.id},
        ),
    );
}
test "AXF-09 CP-02: fallo al persistir Kethari" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_fallo_kethari
        \\BEFORE INSERT ON traducciones
        \\WHEN NEW.lengua = 'kethari'
        \\BEGIN
        \\    SELECT RAISE(ABORT, 'fallo Kethari');
        \\END;
    );

    const original = "Nosotros queremos paz";

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try axf09VerificarError(
        &d,
        r,
        original,
    );
}
test "AXF-09 CP-03: fallo Ozh revierte Kethari" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_fallo_ozh
        \\BEFORE INSERT ON traducciones
        \\WHEN NEW.lengua = 'ozh'
        \\BEGIN
        \\    SELECT RAISE(ABORT, 'fallo Ozh');
        \\END;
    );

    const original = "Nosotros queremos paz";

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try axf09VerificarError(
        &d,
        r,
        original,
    );

    // El sistema debe continuar funcionando
    // despues de eliminar el fallo controlado.
    try d.exec("DROP TRIGGER axf09_fallo_ozh");

    const siguiente = try traductor.traducir(
        &s,
        original,
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        siguiente.estado,
    );

    try std.testing.expect(siguiente.id != r.id);

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=? AND valida=1",
            .{siguiente.id},
        ),
    );
}
test "AXF-09 CP-04: fallo del estado final revierte traducciones" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_fallo_estado
        \\BEFORE UPDATE OF estado ON preguntas
        \\WHEN NEW.estado = 'traducida'
        \\BEGIN
        \\    SELECT RAISE(ABORT, 'fallo estado final');
        \\END;
    );

    const original = "Nosotros queremos paz";

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try axf09VerificarError(
        &d,
        r,
        original,
    );
}
test "AXF-09 CP-05: fallo al persistir correcciones" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const original = "Nosotross queremos paz";

    // Comprobar primero que la entrada realmente
    // produce una correccion ortografica.
    const referencia = try traductor.traducir(
        &s,
        original,
        false,
    );

    try std.testing.expect(
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM correcciones " ++
                "WHERE pregunta_id=?",
            .{referencia.id},
        ) > 0,
    );

    try d.exec(
        \\CREATE TRIGGER axf09_fallo_correccion
        \\BEFORE INSERT ON correcciones
        \\BEGIN
        \\    SELECT RAISE(ABORT, 'fallo correccion');
        \\END;
    );

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try axf09VerificarError(
        &d,
        r,
        original,
    );
}
test "AXF-09 CP-06: rollback automatico de SQLite" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_rollback_automatico
        \\BEFORE INSERT ON traducciones
        \\WHEN NEW.lengua = 'ozh'
        \\BEGIN
        \\    SELECT RAISE(ROLLBACK, 'rollback automatico');
        \\END;
    );

    const original = "Nosotros queremos paz";

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try axf09VerificarError(
        &d,
        r,
        original,
    );
}
test "AXF-09 CP-07: fallo del registro inicial" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_fallo_registro
        \\BEFORE INSERT ON preguntas
        \\BEGIN
        \\    SELECT RAISE(ABORT, 'fallo registro');
        \\END;
    );

    try std.testing.expectError(
        error.Sql,
        traductor.traducir(
            &s,
            "Nosotros queremos paz",
            false,
        ),
    );

    try std.testing.expect(d.enAutocommit());

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones",
            .{},
        ),
    );
}
test "AXF-09 CP-08: rechazo de transaccion externa activa" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec("BEGIN IMMEDIATE");
    defer d.revertirTransaccion() catch {};

    try std.testing.expectError(
        error.TransaccionActiva,
        traductor.traducir(
            &s,
            "Nosotros queremos paz",
            false,
        ),
    );

    try std.testing.expect(!d.enAutocommit());

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas",
            .{},
        ),
    );

    try d.revertirTransaccion();

    try std.testing.expect(d.enAutocommit());
}
fn axf09CrearPendiente(
    d: *dbm.Db,
    original: []const u8,
    revision: ?i64,
) !i64 {
    try d.run(
        "INSERT INTO preguntas(" ++
            "fecha,original,estado,revision_id" ++
            ") VALUES(?,?,'procesando',?)",
        .{
            "2026-12-01 12:00:00.000",
            original,
            revision,
        },
    );

    return d.lastId();
}

fn axf09CrearDatosIncompletos(
    d: *dbm.Db,
    id: i64,
) !void {
    try d.run(
        "INSERT INTO traducciones(" ++
            "pregunta_id,lengua,texto,valida" ++
            ") VALUES(?,?,?,?)",
        .{
            id,
            "kethari",
            "anul parn thal",
            @as(i64, 1),
        },
    );

    try d.run(
        "INSERT INTO correcciones(" ++
            "pregunta_id,original,corregida,distancia" ++
            ") VALUES(?,?,?,?)",
        .{
            id,
            "Nosotross",
            "Nosotros",
            @as(i64, 1),
        },
    );
}
test "AXF-09 CP-09: recuperar pregunta interrumpida" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    _ = try axf07PrepararAislado(&d);

    const revision = try d.revisionActual();

    try std.testing.expect(revision != null);

    const original = "Nosotros queremos paz";

    const id = try axf09CrearPendiente(
        &d,
        original,
        revision,
    );

    try axf09VerificarEstado(
        &d,
        id,
        "procesando",
        original,
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try d.recuperarProcesamientos(),
    );

    try axf09VerificarEstado(
        &d,
        id,
        "error",
        original,
    );

    try std.testing.expect(d.enAutocommit());

    // Verificar que se conserva la fecha original
    // y la revision del conocimiento.
    var q = try d.prep(
        "SELECT fecha,revision_id,motivo " ++
            "FROM preguntas WHERE id=?",
    );

    defer q.done();

    try q.bind(.{id});

    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "2026-12-01 12:00:00.000",
        q.txt(0),
    );

    try std.testing.expect(!q.isNull(1));

    try std.testing.expectEqual(
        revision.?,
        q.int(1),
    );

    try std.testing.expect(
        std.mem.indexOf(
            u8,
            q.txt(2),
            "Procesamiento interrumpido",
        ) != null,
    );
}
test "AXF-09 CP-10: eliminar resultados incompletos" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    _ = try axf07PrepararAislado(&d);

    const original = "Nosotross queremos paz";

    const id = try axf09CrearPendiente(
        &d,
        original,
        try d.revisionActual(),
    );

    try axf09CrearDatosIncompletos(
        &d,
        id,
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=?",
            .{id},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM correcciones " ++
                "WHERE pregunta_id=?",
            .{id},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try d.recuperarProcesamientos(),
    );

    try axf09VerificarEstado(
        &d,
        id,
        "error",
        original,
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=?",
            .{id},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM correcciones " ++
                "WHERE pregunta_id=?",
            .{id},
        ),
    );

    try std.testing.expect(d.enAutocommit());
}
test "AXF-09 CP-11: recuperacion idempotente" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    _ = try axf07PrepararAislado(&d);

    const revision = try d.revisionActual();

    const id1 = try axf09CrearPendiente(
        &d,
        "Nosotros queremos paz",
        revision,
    );

    const id2 = try axf09CrearPendiente(
        &d,
        "Ellos quieren paz",
        revision,
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try d.recuperarProcesamientos(),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try d.recuperarProcesamientos(),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try d.recuperarProcesamientos(),
    );

    try axf09VerificarEstado(
        &d,
        id1,
        "error",
        "Nosotros queremos paz",
    );

    try axf09VerificarEstado(
        &d,
        id2,
        "error",
        "Ellos quieren paz",
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas " ++
                "WHERE estado='procesando'",
            .{},
        ),
    );

    try std.testing.expect(d.enAutocommit());
}
test "AXF-09 CP-12: conservar preguntas finalizadas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const traducida = try traductor.traducir(
        &s,
        "Nosotross queremos paz",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        traducida.estado,
    );

    const retenida = try traductor.traducir(
        &s,
        "Yo quieren agua",
        false,
    );

    try std.testing.expectEqualStrings(
        "retenida",
        retenida.estado,
    );

    const revision = try d.revisionActual();

    // Simular una pregunta parcial ya finalizada.
    const parcial = try axf09CrearPendiente(
        &d,
        "Pregunta parcial anterior",
        revision,
    );

    try d.run(
        "UPDATE preguntas SET estado='parcial' " ++
            "WHERE id=?",
        .{parcial},
    );

    try axf09CrearDatosIncompletos(
        &d,
        parcial,
    );

    // Simular un error tecnico previamente registrado.
    const error_previo = try axf09CrearPendiente(
        &d,
        "Pregunta con error anterior",
        revision,
    );

    try d.run(
        "UPDATE preguntas SET estado='error'," ++
            "motivo='Error anterior' WHERE id=?",
        .{error_previo},
    );

    const traducciones_antes = try axf09Cantidad(
        &d,
        "SELECT COUNT(*) FROM traducciones",
        .{},
    );

    const correcciones_antes = try axf09Cantidad(
        &d,
        "SELECT COUNT(*) FROM correcciones",
        .{},
    );

    // Crear el unico procesamiento pendiente.
    const pendiente = try axf09CrearPendiente(
        &d,
        "Pregunta interrumpida",
        revision,
    );

    try axf09CrearDatosIncompletos(
        &d,
        pendiente,
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try d.recuperarProcesamientos(),
    );

    try axf09VerificarEstado(
        &d,
        traducida.id,
        "traducida",
        "Nosotross queremos paz",
    );

    try axf09VerificarEstado(
        &d,
        retenida.id,
        "retenida",
        "Yo quieren agua",
    );

    try axf09VerificarEstado(
        &d,
        parcial,
        "parcial",
        "Pregunta parcial anterior",
    );

    try axf09VerificarEstado(
        &d,
        error_previo,
        "error",
        "Pregunta con error anterior",
    );

    try axf09VerificarEstado(
        &d,
        pendiente,
        "error",
        "Pregunta interrumpida",
    );

    try std.testing.expectEqual(
        traducciones_antes,
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones",
            .{},
        ),
    );

    try std.testing.expectEqual(
        correcciones_antes,
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM correcciones",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 2),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=? AND valida=1",
            .{traducida.id},
        ),
    );

    try std.testing.expect(d.enAutocommit());
}
test "AXF-09 CP-13: rollback de recuperacion fallida" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    _ = try axf07PrepararAislado(&d);

    const original = "Nosotross queremos paz";

    const id = try axf09CrearPendiente(
        &d,
        original,
        try d.revisionActual(),
    );

    try axf09CrearDatosIncompletos(
        &d,
        id,
    );

    try d.exec(
        \\CREATE TRIGGER axf09_fallo_recuperacion
        \\BEFORE UPDATE OF estado ON preguntas
        \\WHEN OLD.estado='procesando'
        \\AND NEW.estado='error'
        \\BEGIN
        \\    SELECT RAISE(ABORT, 'fallo recuperacion');
        \\END;
    );

    try std.testing.expectError(
        error.Sql,
        d.recuperarProcesamientos(),
    );

    try std.testing.expect(d.enAutocommit());

    try axf09VerificarEstado(
        &d,
        id,
        "procesando",
        original,
    );

    // Los DELETE anteriores deben haberse revertido.
    try std.testing.expectEqual(
        @as(i64, 1),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=?",
            .{id},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM correcciones " ++
                "WHERE pregunta_id=?",
            .{id},
        ),
    );

    // Eliminar el fallo y comprobar la recuperacion.
    try d.exec(
        "DROP TRIGGER axf09_fallo_recuperacion",
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try d.recuperarProcesamientos(),
    );

    try axf09VerificarEstado(
        &d,
        id,
        "error",
        original,
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones " ++
                "WHERE pregunta_id=?",
            .{id},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM correcciones " ++
                "WHERE pregunta_id=?",
            .{id},
        ),
    );
}
test "AXF-09 CP-14: fallo al registrar diagnostico tecnico" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_fallo_traduccion
        \\BEFORE INSERT ON traducciones
        \\WHEN NEW.lengua='ozh'
        \\BEGIN
        \\    SELECT RAISE(ABORT, 'fallo traduccion');
        \\END;
    );

    try d.exec(
        \\CREATE TRIGGER axf09_fallo_diagnostico
        \\BEFORE UPDATE OF estado ON preguntas
        \\WHEN NEW.estado='error'
        \\BEGIN
        \\    SELECT RAISE(ABORT, 'fallo diagnostico');
        \\END;
    );

    const original = "Nosotros queremos paz";

    try std.testing.expectError(
        error.Sql,
        traductor.traducir(
            &s,
            original,
            false,
        ),
    );

    try std.testing.expect(d.enAutocommit());

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas " ++
                "WHERE estado='procesando' AND original=?",
            .{original},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM traducciones",
            .{},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM correcciones",
            .{},
        ),
    );

    try d.exec(
        "DROP TRIGGER axf09_fallo_diagnostico",
    );

    try d.exec(
        "DROP TRIGGER axf09_fallo_traduccion",
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try d.recuperarProcesamientos(),
    );

    try std.testing.expectEqual(
        @as(i64, 1),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas " ++
                "WHERE estado='error' AND original=?",
            .{original},
        ),
    );

    try std.testing.expectEqual(
        @as(i64, 0),
        try axf09Cantidad(
            &d,
            "SELECT COUNT(*) FROM preguntas " ++
                "WHERE estado='procesando'",
            .{},
        ),
    );
}
test "AXF-09 CP-15: detectar traduccion omitida" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_ignorar_ozh
        \\BEFORE INSERT ON traducciones
        \\WHEN NEW.lengua='ozh'
        \\BEGIN
        \\    SELECT RAISE(IGNORE);
        \\END;
    );

    const original = "Nosotros queremos paz";

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try axf09VerificarError(
        &d,
        r,
        original,
    );

    try std.testing.expect(
        !try d.transmisionAutorizada(r.id),
    );
}
test "AXF-09 CP-16: detectar correccion omitida" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_ignorar_correccion
        \\BEFORE INSERT ON correcciones
        \\BEGIN
        \\    SELECT RAISE(IGNORE);
        \\END;
    );

    const original = "Nosotross queremos paz";

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try axf09VerificarError(
        &d,
        r,
        original,
    );

    try std.testing.expect(
        !try d.transmisionAutorizada(r.id),
    );
}
test "AXF-09 CP-17: detectar estado final omitido" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    try d.exec(
        \\CREATE TRIGGER axf09_ignorar_estado
        \\BEFORE UPDATE OF estado ON preguntas
        \\WHEN NEW.estado='traducida'
        \\BEGIN
        \\    SELECT RAISE(IGNORE);
        \\END;
    );

    const original = "Nosotros queremos paz";

    const r = try traductor.traducir(
        &s,
        original,
        false,
    );

    try axf09VerificarError(
        &d,
        r,
        original,
    );

    try std.testing.expect(
        !try d.transmisionAutorizada(r.id),
    );
}
test "AXF-09 CP-18: autorizar traduccion completa" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const r = try traductor.traducir(
        &s,
        "Nosotros queremos paz",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        r.estado,
    );

    try std.testing.expect(
        try d.transmisionAutorizada(r.id),
    );

    // Un identificador inexistente no debe autorizarse.
    try std.testing.expect(
        !try d.transmisionAutorizada(-1),
    );
}
test "AXF-09 CP-19: rechazar historial inconsistente" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const r = try traductor.traducir(
        &s,
        "Nosotros queremos paz",
        false,
    );

    try std.testing.expect(
        try d.transmisionAutorizada(r.id),
    );

    const modificaciones = [_][]const u8{
        // Falta una de las lenguas.
        "DELETE FROM traducciones " ++
            "WHERE pregunta_id=? AND lengua='ozh'",

        // Una traduccion no fue aprobada.
        "UPDATE traducciones SET valida=0 " ++
            "WHERE pregunta_id=? AND lengua='ozh'",

        // Una traduccion no contiene texto.
        "UPDATE traducciones SET texto='' " ++
            "WHERE pregunta_id=? AND lengua='ozh'",

        // Ambas traducciones pertenecen a la misma lengua.
        "UPDATE traducciones SET lengua='kethari' " ++
            "WHERE pregunta_id=? AND lengua='ozh'",

        // Una traduccion no paso por el validador.
        "UPDATE traducciones SET validacion_ejecutada=0 " ++
            "WHERE pregunta_id=? AND lengua='ozh'",

        // Validacion desconocida en un registro detallado.
        "UPDATE traducciones SET validacion_ejecutada=NULL " ++
            "WHERE pregunta_id=? AND lengua='ozh'",

        // Lengua desconocida.
        "UPDATE traducciones SET lengua='desconocida' " ++
            "WHERE pregunta_id=? AND lengua='ozh'",

        // Una traduccion adicional duplicada.
        "INSERT INTO traducciones(" ++
            "pregunta_id,lengua,texto,valida" ++
            ") SELECT pregunta_id,lengua,texto,valida " ++
            "FROM traducciones WHERE pregunta_id=? " ++
            "AND lengua='kethari'",
    };

    for (modificaciones) |sql| {
        try d.exec("SAVEPOINT axf09_inconsistencia");

        try d.run(sql, .{r.id});

        try std.testing.expect(
            !try d.transmisionAutorizada(r.id),
        );

        try d.exec(
            "ROLLBACK TO axf09_inconsistencia",
        );

        try d.exec(
            "RELEASE axf09_inconsistencia",
        );

        // Restaurado el registro original, debe
        // volver a cumplir las condiciones.
        try std.testing.expect(
            try d.transmisionAutorizada(r.id),
        );
    }

    // Compatibilidad con registros historicos anteriores
    // a la trazabilidad detallada.
    try d.run(
        "UPDATE traducciones SET " ++
            "trazabilidad_version=0, " ++
            "validacion_ejecutada=NULL " ++
            "WHERE pregunta_id=?",
        .{r.id},
    );

    try std.testing.expect(
        try d.transmisionAutorizada(r.id),
    );

    try std.testing.expect(d.enAutocommit());
}
test "AXF-09 CP-20: bloquear estados no autorizados" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const r = try traductor.traducir(
        &s,
        "Nosotros queremos paz",
        false,
    );

    try std.testing.expect(
        try d.transmisionAutorizada(r.id),
    );

    const estados = [_][]const u8{
        "procesando",
        "parcial",
        "retenida",
        "error",
        "desconocido",
    };

    for (estados) |estado| {
        try d.run(
            "UPDATE preguntas SET estado=? WHERE id=?",
            .{
                estado,
                r.id,
            },
        );

        // Aunque existan ambas traducciones,
        // el estado impide autorizar la transmision.
        try std.testing.expect(
            !try d.transmisionAutorizada(r.id),
        );
    }

    try d.run(
        "UPDATE preguntas SET estado='traducida' " ++
            "WHERE id=?",
        .{r.id},
    );

    try std.testing.expect(
        try d.transmisionAutorizada(r.id),
    );
}
// ============================================================
// AXF-10: Pruebas de regresion linguistica
// ============================================================

const Axf10Lectura = struct {
    texto: []const u8,
    fragmentos: []const []const u8,
};

fn axf10VerificarLecturas(
    s: *traductor.Sistema,
    lengua: []const u8,
    casos: []const Axf10Lectura,
) !void {
    for (casos) |caso| {
        const resultado = valid.retrotraducir(
            s.cx,
            lengua,
            caso.texto,
        );

        if (!resultado.ok) {
            std.debug.print(
                "\nAXF-10: lectura rechazada\n" ++
                    "Lengua: {s}\n" ++
                    "Texto: {s}\n" ++
                    "Motivo: {s}\n",
                .{
                    lengua,
                    caso.texto,
                    resultado.motivo,
                },
            );
        }

        try std.testing.expect(resultado.ok);

        for (caso.fragmentos) |fragmento| {
            const encontrado = std.mem.indexOf(
                u8,
                resultado.glosa,
                fragmento,
            ) != null;

            if (!encontrado) {
                std.debug.print(
                    "\nAXF-10: diferencia semantica\n" ++
                        "Lengua: {s}\n" ++
                        "Texto: {s}\n" ++
                        "Fragmento esperado: {s}\n" ++
                        "Lectura obtenida: {s}\n",
                    .{
                        lengua,
                        caso.texto,
                        fragmento,
                        resultado.glosa,
                    },
                );
            }

            try std.testing.expect(encontrado);
        }
    }
}
test "AXF-10 CP-01: significado de las siete senales Kethari semana 1" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_]Axf10Lectura{
        .{
            .texto = "anir ombraesh salok",
            .fragmentos = &.{
                "AFIRMACION enviar (pasado)",
                "sujeto=nosotros",
                "objeto=mensaje(pl)",
            },
        },
        .{
            .texto = "anul parn thal",
            .fragmentos = &.{
                "AFIRMACION querer (presente)",
                "sujeto=nosotros",
                "objeto=paz",
            },
        },
        .{
            .texto = "ra-sel kumesh vinok",
            .fragmentos = &.{
                "AFIRMACION",
                "venir/llegar (pasado)",
                "sujeto=15 nave(pl)",
                "objeto=-",
            },
        },
        .{
            .texto = "anir ulesh nukorok",
            .fragmentos = &.{
                "AFIRMACION NO ver (pasado)",
                "sujeto=nosotros",
                "objeto=ustedes",
            },
        },
        .{
            .texto = "kom ulesh vinime ka",
            .fragmentos = &.{
                "PREGUNTA",
                "interr=cuando(adv)",
                "venir/llegar (futuro)",
                "sujeto=ustedes",
                "objeto=-",
            },
        },
        .{
            .texto = "sem ombra salok ka",
            .fragmentos = &.{
                "PREGUNTA",
                "interr=quien(sujeto)",
                "enviar (pasado)",
                "objeto=mensaje",
            },
        },
        .{
            .texto = "anul ti-vo lunesh tepime",
            .fragmentos = &.{
                "AFIRMACION esperar (futuro)",
                "sujeto=nosotros",
                "objeto=6 ciclo(pl)",
            },
        },
    };

    try axf10VerificarLecturas(
        &s,
        "kethari",
        &casos,
    );

    try std.testing.expectEqual(
        @as(usize, 7),
        casos.len,
    );
}
test "AXF-10 CP-02: significado de las siete senales Ozh semana 1" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_]Axf10Lectura{
        .{
            .texto = "ʔoka dra zi ʔenka vesh",
            .fragmentos = &.{
                "AFIRMACION enviar (pasado)",
                "sujeto=nosotros",
                "objeto=mensaje",
            },
        },
        .{
            .texto = "lom tho oruvi ilu",
            .fragmentos = &.{
                "AFIRMACION querer (presente)",
                "sujeto=ellos/ellas",
                "objeto=paz",
            },
        },
        .{
            .texto = "venu sur tho ois-ulo gor",
            .fragmentos = &.{
                "AFIRMACION",
                "venir/llegar (futuro)",
                "sujeto=15 nave",
                "objeto=-",
            },
        },
        .{
            .texto = "ne ʔim zi ʔenka gor",
            .fragmentos = &.{
                "AFIRMACION NO ver (presente)",
                "sujeto=nosotros",
                "objeto=nave",
            },
        },
        .{
            .texto = "ʔasur mar shavi wem",
            .fragmentos = &.{
                "PREGUNTA",
                "interr=cuando(adv)",
                "venir/llegar (presente)",
                "sujeto=ustedes",
                "objeto=-",
            },
        },
        .{
            .texto = "ne tal mar shavi",
            .fragmentos = &.{
                "AFIRMACION NO hablar (presente)",
                "sujeto=ustedes",
                "objeto=-",
            },
        },
        .{
            .texto = "bo mar ʔen sab drüm",
            .fragmentos = &.{
                "AFIRMACION esperar (presente)",
                "sujeto=yo",
                "objeto=6 ciclo",
            },
        },
    };

    try axf10VerificarLecturas(
        &s,
        "ozh",
        &casos,
    );

    try std.testing.expectEqual(
        @as(usize, 7),
        casos.len,
    );
}
test "AXF-10 CP-03: independencia de particulas y tiempo en Ozh" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    const particulas = [_][]const u8{
        "zi",
        "mar",
        "tho",
    };

    const tiempos = [_]struct {
        marca: []const u8,
        esperado: []const u8,
    }{
        .{
            .marca = "",
            .esperado = "presente",
        },
        .{
            .marca = "ʔoka ",
            .esperado = "pasado",
        },
        .{
            .marca = "venu ",
            .esperado = "futuro",
        },
    };

    var verificadas: usize = 0;

    for (tiempos) |tiempo| {
        for (particulas) |particula| {
            const texto = u.fmt(
                "{s}lom {s} oruvi ilu",
                .{
                    tiempo.marca,
                    particula,
                },
            );

            const lectura = valid.retrotraducir(
                s.cx,
                "ozh",
                texto,
            );

            if (!lectura.ok) {
                std.debug.print(
                    "\nAXF-10: combinacion rechazada: {s}\n" ++
                        "Motivo: {s}\n",
                    .{
                        texto,
                        lectura.motivo,
                    },
                );
            }

            try std.testing.expect(lectura.ok);

            const esperada = u.fmt(
                "AFIRMACION querer ({s}) " ++
                    "sujeto=ellos/ellas objeto=paz",
                .{tiempo.esperado},
            );

            try std.testing.expectEqualStrings(
                esperada,
                lectura.glosa,
            );

            verificadas += 1;
        }
    }

    try std.testing.expectEqual(
        @as(usize, 9),
        verificadas,
    );
}
test "AXF-10 CP-04: rechazo de particulas invalidas en Ozh" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    const invalidas = [_][]const u8{
        // Particula ausente.
        "lom oruvi ilu",

        // Particula inexistente.
        "lom zzqx oruvi ilu",

        // Dos particulas iguales.
        "lom mar mar oruvi ilu",

        // Dos particulas diferentes.
        "lom zi tho oruvi ilu",

        // Particula antes del verbo.
        "mar lom oruvi ilu",

        // Particula despues del sujeto.
        "lom oruvi mar ilu",

        // Particula al final.
        "lom oruvi ilu mar",

        // Pasado sin particula.
        "ʔoka lom oruvi ilu",

        // Futuro sin particula.
        "venu lom oruvi ilu",

        // Pregunta sin particula.
        "ʔalom oruvi ilu",
    };

    var rechazadas: usize = 0;

    for (invalidas) |texto| {
        const lectura = valid.retrotraducir(
            s.cx,
            "ozh",
            texto,
        );

        if (lectura.ok) {
            std.debug.print(
                "\nAXF-10: frase invalida aceptada\n" ++
                    "Texto: {s}\n" ++
                    "Lectura: {s}\n",
                .{
                    texto,
                    lectura.glosa,
                },
            );
        }

        try std.testing.expect(!lectura.ok);

        try std.testing.expect(
            lectura.motivo.len > 0,
        );

        rechazadas += 1;
    }

    try std.testing.expectEqual(
        @as(usize, 10),
        rechazadas,
    );
}
const Axf10Traduccion = struct {
    original: []const u8,
    kethari: []const u8,
    ozh: []const u8,
};

fn axf10VerificarTraducciones(
    s: *traductor.Sistema,
    casos: []const Axf10Traduccion,
) !void {
    for (casos) |caso| {
        const r = try traductor.traducir(
            s,
            caso.original,
            false,
        );

        if (!u.eq(r.estado, "traducida") or
            !u.eq(r.kethari.texto, caso.kethari) or
            !u.eq(r.ozh.texto, caso.ozh))
        {
            std.debug.print(
                "\nAXF-10: diferencia de traduccion\n" ++
                    "Original: {s}\n" ++
                    "Estado: {s}\n" ++
                    "Kethari esperado: {s}\n" ++
                    "Kethari obtenido: {s}\n" ++
                    "Ozh esperado: {s}\n" ++
                    "Ozh obtenido: {s}\n" ++
                    "Motivo: {s}\n",
                .{
                    caso.original,
                    r.estado,
                    caso.kethari,
                    r.kethari.texto,
                    caso.ozh,
                    r.ozh.texto,
                    r.motivo,
                },
            );
        }

        try std.testing.expectEqualStrings(
            "traducida",
            r.estado,
        );

        try std.testing.expectEqualStrings(
            caso.kethari,
            r.kethari.texto,
        );

        try std.testing.expectEqualStrings(
            caso.ozh,
            r.ozh.texto,
        );

        try std.testing.expect(r.kethari.valida);
        try std.testing.expect(r.ozh.valida);

        try std.testing.expect(
            r.kethari.validacion_ejecutada,
        );

        try std.testing.expect(
            r.ozh.validacion_ejecutada,
        );

        try std.testing.expect(
            try s.db.transmisionAutorizada(r.id),
        );

        const lectura_k = valid.retrotraducir(
            s.cx,
            "kethari",
            r.kethari.texto,
        );

        const lectura_o = valid.retrotraducir(
            s.cx,
            "ozh",
            r.ozh.texto,
        );

        try std.testing.expect(lectura_k.ok);
        try std.testing.expect(lectura_o.ok);
    }
}
test "AXF-10 CP-05: convenciones temporales del generador" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_]Axf10Traduccion{
        .{
            .original = "Ellos quieren paz",
            .kethari = "iresh parn thal",
            .ozh = "lom mar oruvi ilu",
        },
        .{
            .original = "Ellos quisieron paz",
            .kethari = "iresh parn thalok",
            .ozh = "ʔoka lom zi oruvi ilu",
        },
        .{
            .original = "Ellos querrán paz",
            .kethari = "iresh parn thalime",
            .ozh = "venu lom tho oruvi ilu",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-06: negacion en presente pasado y futuro" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_]Axf10Traduccion{
        .{
            .original = "Ellos no quieren paz",
            .kethari = "iresh parn nuthal",
            .ozh = "ne lom mar oruvi ilu",
        },
        .{
            .original = "Ellos no quisieron paz",
            .kethari = "iresh parn nuthalok",
            .ozh = "ʔoka ne lom zi oruvi ilu",
        },
        .{
            .original = "Ellos no querrán paz",
            .kethari = "iresh parn nuthalime",
            .ozh = "venu ne lom tho oruvi ilu",
        },
        .{
            .original = "Nosotros no vimos ninguna nave",
            .kethari = "anir kum nukorok",
            .ozh = "ʔoka ne ʔim zi ʔenka gor",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-07: posesion pluralizacion y cantidades" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_]Axf10Traduccion{
        .{
            .original = "Antes ellos visitaron nuestro mundo",
            .kethari = "iresh anir vael dunok",
            .ozh = "ʔoka kesh zi oruvi thüm ʔenka",
        },
        .{
            .original = "¿Ven nuestro mundo?",
            .kethari = "ulesh anir vael kor ka",
            .ozh = "ʔaʔim mar shavi thüm ʔenka",
        },
        .{
            .original = "Nosotros vimos veintiséis estrellas",
            .kethari = "anir mok-ra sorinesh korok",
            .ozh = "ʔoka ʔim zi ʔenka dav-sab ral",
        },
        .{
            .original = "Llegaron quince naves",
            .kethari = "ra-sel kumesh vinok",
            .ozh = "ʔoka sur zi ois-ulo gor",
        },
        .{
            .original = "Nosotros esperaremos seis ciclos",
            .kethari = "anir ti-vo lunesh tepime",
            .ozh = "venu bo tho ʔenka sab drüm",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-08: regresion de estructuras interrogativas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_]Axf10Traduccion{
        .{
            .original = "¿Quién envió el mensaje?",
            .kethari = "sem ombra salok ka",
            .ozh = "ʔoka ʔadra zi vesh wis",
        },
        .{
            .original = "¿A quién escuchan ustedes?",
            .kethari = "sem ulesh rhu ka",
            .ozh = "ʔanem mar shavi wis",
        },
        .{
            .original = "¿Qué quieren ustedes?",
            .kethari = "kel ulesh thal ka",
            .ozh = "ʔalom mar shavi wu",
        },
        .{
            .original = "¿Cuándo vendrán ustedes?",
            .kethari = "kom ulesh vinime ka",
            .ozh = "venu ʔasur tho shavi wem",
        },
        .{
            .original = "¿Cuántas naves llegaron?",
            .kethari = "kai kumesh vinok ka",
            .ozh = "ʔoka ʔasur zi gor wak",
        },
        .{
            .original = "¿Cuántos ciclos esperarán ustedes?",
            .kethari = "kai lunesh ulesh tepime ka",
            .ozh = "venu ʔabo tho shavi drüm wak",
        },
        .{
            .original = "¿Ustedes quieren paz?",
            .kethari = "ulesh parn thal ka",
            .ozh = "ʔalom mar shavi ilu",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-09: distincion semantica de tierra y Tierra" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_]Axf10Traduccion{
        .{
            .original = "¿Dónde está la tierra?",
            .kethari = "dor teka mi ka",
            .ozh = "ʔaha mar mak wor",
        },
        .{
            .original = "¿Dónde está la Tierra?",
            .kethari = "dor vael mi ka",
            .ozh = "ʔaha mar thüm wor",
        },
        .{
            .original = "¿Dónde está su planeta?",
            .kethari = "dor ulesh vael mi ka",
            .ozh = "ʔaha mar thüm shavi wor",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-10: traducciones completas despues de semana 2" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try cargarReglasEs(&d);

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    const semana2 = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        semana2.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 6),
        semana2.senales,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        semana2.corregidas,
    );

    var s = try traductor.iniciar(&d);

    const casos = [_]Axf10Traduccion{
        .{
            .original = "Antes ellos visitaron nuestro mundo",
            .kethari = "iresh anir vael dunok",
            .ozh = "ʔoka kesh zi oruvi thüm ʔenka",
        },
        .{
            .original = "¿Es él una criatura?",
            .kethari = "ir yorr mi ka",
            .ozh = "ʔaha mar oru fen",
        },
        .{
            .original = "¿A quién escuchan ustedes?",
            .kethari = "sem ulesh rhu ka",
            .ozh = "ʔanem mar shavi wis",
        },
        .{
            .original = "Nosotros vimos veintiséis estrellas",
            .kethari = "anir mok-ra sorinesh korok",
            .ozh = "ʔoka ʔim zi ʔenka dav-sab ral",
        },
        .{
            .original = "Ellos no quieren paz",
            .kethari = "iresh parn nuthal",
            .ozh = "ne lom mar oruvi ilu",
        },
        .{
            .original = "¿Dónde está la Tierra?",
            .kethari = "dor vael mi ka",
            .ozh = "ʔaha mar thüm wor",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-11: no inventar equivalencias despues de correccion" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    _ = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try cargarReglasEs(&d);

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    _ = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    var s = try traductor.iniciar(&d);

    const tierra = try traductor.traducir(
        &s,
        "¿Dónde está la tierra?",
        false,
    );

    try std.testing.expectEqualStrings(
        "parcial",
        tierra.estado,
    );

    try std.testing.expect(!tierra.kethari.valida);
    try std.testing.expect(tierra.ozh.valida);

    try std.testing.expect(
        !tierra.kethari.validacion_ejecutada,
    );

    try std.testing.expectEqualStrings(
        "",
        tierra.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "ʔaha mar mak wor",
        tierra.ozh.texto,
    );

    try std.testing.expect(
        !try d.transmisionAutorizada(tierra.id),
    );

    const territorio = try traductor.traducir(
        &s,
        "Ellos no quieren territorios reclamados",
        false,
    );

    try std.testing.expectEqualStrings(
        "parcial",
        territorio.estado,
    );

    try std.testing.expect(territorio.kethari.valida);
    try std.testing.expect(!territorio.ozh.valida);

    try std.testing.expect(
        !territorio.ozh.validacion_ejecutada,
    );

    try std.testing.expectEqualStrings(
        "iresh tekaesh nuthal",
        territorio.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "",
        territorio.ozh.texto,
    );

    try std.testing.expect(
        !try d.transmisionAutorizada(territorio.id),
    );

    const planeta = try traductor.traducir(
        &s,
        "¿Dónde está la Tierra?",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        planeta.estado,
    );

    try std.testing.expectEqualStrings(
        "dor vael mi ka",
        planeta.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "ʔaha mar thüm wor",
        planeta.ozh.texto,
    );

    try std.testing.expect(
        try d.transmisionAutorizada(planeta.id),
    );
}
test "AXF-10 CP-12: regresion integral y autorizacion de los 52 pares" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const texto = try u.lee("pruebas/pares.txt");

    var lineas = std.mem.splitScalar(
        u8,
        texto,
        '\n',
    );

    var total: usize = 0;
    var traducidas: usize = 0;
    var retenidas: usize = 0;

    while (lineas.next()) |linea_original| {
        const linea = u.trim(linea_original);

        if (linea.len == 0 or linea[0] == '#') {
            continue;
        }

        var campos = std.mem.splitScalar(
            u8,
            linea,
            '|',
        );

        const original = campos.next() orelse
            return error.ParIncompleto;

        const esperado_k = campos.next() orelse
            return error.ParIncompleto;

        const esperado_o = campos.next() orelse
            return error.ParIncompleto;

        try std.testing.expect(campos.next() == null);

        const r = try traductor.traducir(
            &s,
            original,
            false,
        );

        total += 1;

        if (u.eq(esperado_k, "-")) {
            try std.testing.expectEqualStrings(
                "-",
                esperado_o,
            );

            try std.testing.expectEqualStrings(
                "retenida",
                r.estado,
            );

            try std.testing.expect(r.motivo.len > 0);

            try std.testing.expect(
                !try d.transmisionAutorizada(r.id),
            );

            var q = try d.prep(
                "SELECT COUNT(*) FROM traducciones " ++
                    "WHERE pregunta_id=?",
            );
            defer q.done();

            try q.bind(.{r.id});
            try std.testing.expect(try q.step());

            try std.testing.expectEqual(
                @as(i64, 0),
                q.int(0),
            );

            retenidas += 1;
        } else {
            try std.testing.expectEqualStrings(
                "traducida",
                r.estado,
            );

            try std.testing.expectEqualStrings(
                esperado_k,
                r.kethari.texto,
            );

            try std.testing.expectEqualStrings(
                esperado_o,
                r.ozh.texto,
            );

            try std.testing.expect(r.kethari.valida);
            try std.testing.expect(r.ozh.valida);

            try std.testing.expect(
                r.kethari.validacion_ejecutada,
            );

            try std.testing.expect(
                r.ozh.validacion_ejecutada,
            );

            try std.testing.expect(
                try d.transmisionAutorizada(r.id),
            );

            traducidas += 1;
        }
    }

    try std.testing.expectEqual(
        @as(usize, 52),
        total,
    );

    try std.testing.expectEqual(
        @as(usize, 45),
        traducidas,
    );

    try std.testing.expectEqual(
        @as(usize, 7),
        retenidas,
    );

    var q = try d.prep(
        "SELECT COUNT(*) FROM preguntas",
    );
    defer q.done();

    try std.testing.expect(try q.step());

    try std.testing.expectEqual(
        @as(i64, 52),
        q.int(0),
    );

    var t = try d.prep(
        "SELECT COUNT(*) FROM traducciones",
    );
    defer t.done();

    try std.testing.expect(try t.step());

    try std.testing.expectEqual(
        @as(i64, 90),
        t.int(0),
    );

    std.debug.print(
        "\nAXF-10: regresion integral: {d} pares\n" ++
            "AXF-10: traducidas y autorizadas: {d}\n" ++
            "AXF-10: retenidas y no autorizadas: {d}\n",
        .{
            total,
            traducidas,
            retenidas,
        },
    );
}
test "AXF-10 CP-13: distincion entre pronombre y articulo" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const masculino = try axf08EsperarIR(
        s.cx,
        "Él quiere paz",
    );

    try std.testing.expect(masculino.sujeto != null);

    try std.testing.expectEqualStrings(
        "el",
        masculino.sujeto.?.pron.?,
    );

    try std.testing.expect(
        masculino.sujeto.?.nombre == null,
    );

    const femenino = try axf08EsperarIR(
        s.cx,
        "Ella quiere paz",
    );

    try std.testing.expectEqualStrings(
        "ella",
        femenino.sujeto.?.pron.?,
    );

    const articulo = try axf08EsperarIR(
        s.cx,
        "¿Quién envió el mensaje?",
    );

    try std.testing.expect(articulo.objeto != null);

    try std.testing.expectEqualStrings(
        "mensaje",
        articulo.objeto.?.nombre.?,
    );

    try std.testing.expect(
        articulo.objeto.?.pron == null,
    );

    const casos = [_]Axf10Traduccion{
        .{
            .original = "Él quiere paz",
            .kethari = "ir parn thal",
            .ozh = "lom mar oru ilu",
        },
        .{
            .original = "Ella quiere paz",
            .kethari = "ir parn thal",
            .ozh = "lom mar oru ilu",
        },
        .{
            .original = "¿Quién envió el mensaje?",
            .kethari = "sem ombra salok ka",
            .ozh = "ʔoka ʔadra zi vesh wis",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-14: distincion entre pronombre y posesivo" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const pronombre = try axf08EsperarIR(
        s.cx,
        "Tú quieres paz",
    );

    try std.testing.expect(
        pronombre.sujeto != null,
    );

    try std.testing.expectEqualStrings(
        "tu",
        pronombre.sujeto.?.pron.?,
    );

    try std.testing.expect(
        pronombre.sujeto.?.poseedor == null,
    );

    const posesivo = try axf08EsperarIR(
        s.cx,
        "Nosotros vimos tu nave",
    );

    try std.testing.expect(
        posesivo.objeto != null,
    );

    try std.testing.expectEqualStrings(
        "nave",
        posesivo.objeto.?.nombre.?,
    );

    try std.testing.expectEqualStrings(
        "tu",
        posesivo.objeto.?.poseedor.?,
    );

    try std.testing.expect(
        posesivo.objeto.?.pron == null,
    );

    const casos = [_]Axf10Traduccion{
        .{
            .original = "Tú quieres paz",
            .kethari = "ul parn thal",
            .ozh = "lom mar sha ilu",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-15: articulos indefinidos y cantidades explicitas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const articulo = try axf08EsperarIR(
        s.cx,
        "Llegó una nave",
    );

    try std.testing.expectEqualStrings(
        "nave",
        articulo.sujeto.?.nombre.?,
    );

    try std.testing.expect(
        articulo.sujeto.?.num == null,
    );

    try std.testing.expect(
        !articulo.sujeto.?.plural,
    );

    const unidad = try axf08EsperarIR(
        s.cx,
        "Llegó 1 nave",
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        unidad.sujeto.?.num.?,
    );

    try std.testing.expect(
        !unidad.sujeto.?.plural,
    );

    const cantidad = try axf08EsperarIR(
        s.cx,
        "Llegaron quince naves",
    );

    try std.testing.expectEqual(
        @as(u32, 15),
        cantidad.sujeto.?.num.?,
    );

    try std.testing.expect(
        cantidad.sujeto.?.plural,
    );

    const casos = [_]Axf10Traduccion{
        .{
            .original = "Llegó una nave",
            .kethari = "kum vinok",
            .ozh = "ʔoka sur zi gor",
        },
        .{
            .original = "Llegó 1 nave",
            .kethari = "ti kum vinok",
            .ozh = "ʔoka sur zi ois gor",
        },
        .{
            .original = "Llegaron quince naves",
            .kethari = "ra-sel kumesh vinok",
            .ozh = "ʔoka sur zi ois-ulo gor",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-16: construcciones copulativas con sujeto explicito" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const entradas = [_][]const u8{
        "¿Es él una criatura?",
        "Él es una criatura",
        "¿Es ella una criatura?",
    };

    for (entradas, 0..) |entrada, i| {
        const r = try axf08EsperarIR(
            s.cx,
            entrada,
        );

        try std.testing.expectEqualStrings(
            "ser",
            r.verbo,
        );

        try std.testing.expectEqual(
            i != 1,
            r.pregunta,
        );

        try std.testing.expect(!r.neg);

        try std.testing.expect(
            r.sujeto != null,
        );

        try std.testing.expect(
            r.objeto != null,
        );

        try std.testing.expectEqualStrings(
            if (i == 2) "ella" else "el",
            r.sujeto.?.pron.?,
        );

        try std.testing.expect(
            r.sujeto.?.nombre == null,
        );

        try std.testing.expectEqualStrings(
            "criatura",
            r.objeto.?.nombre.?,
        );

        try std.testing.expect(
            r.objeto.?.num == null,
        );

        try std.testing.expect(
            r.objeto.?.pron == null,
        );
    }

    const casos = [_]Axf10Traduccion{
        .{
            .original = "¿Es él una criatura?",
            .kethari = "ir yorr mi ka",
            .ozh = "ʔaha mar oru fen",
        },
        .{
            .original = "Él es una criatura",
            .kethari = "ir yorr mi",
            .ozh = "ha mar oru fen",
        },
        .{
            .original = "¿Es ella una criatura?",
            .kethari = "ir yorr mi ka",
            .ozh = "ʔaha mar oru fen",
        },
    };

    try axf10VerificarTraducciones(&s, &casos);
}
test "AXF-10 CP-17: sentido inclusivo y exclusivo configurable" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const exclusivo = try traductor.traducir(
        &s,
        "Nosotros queremos paz",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        exclusivo.estado,
    );

    try std.testing.expectEqualStrings(
        "anir parn thal",
        exclusivo.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "lom mar ʔenka ilu",
        exclusivo.ozh.texto,
    );

    try std.testing.expect(
        try d.transmisionAutorizada(exclusivo.id),
    );

    const revision_anterior = exclusivo.revision.?;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "sentido.txt",
        .data = "REGLA|es|sentido.nosotros|incl\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "sentido.txt",
    );
    defer std.testing.allocator.free(ruta);

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    try std.testing.expect(cambio.revision != null);

    try std.testing.expect(
        cambio.revision.? > revision_anterior,
    );

    var actualizado = try traductor.iniciar(&d);

    const inclusivo = try traductor.traducir(
        &actualizado,
        "Nosotros queremos paz",
        false,
    );

    try std.testing.expectEqualStrings(
        "traducida",
        inclusivo.estado,
    );

    try std.testing.expectEqualStrings(
        "anul parn thal",
        inclusivo.kethari.texto,
    );

    try std.testing.expectEqualStrings(
        "lom mar ʔenka ilu",
        inclusivo.ozh.texto,
    );

    try std.testing.expect(
        inclusivo.revision.? > revision_anterior,
    );

    try std.testing.expect(
        try d.transmisionAutorizada(inclusivo.id),
    );

    const representacion = try axf08EsperarIR(
        actualizado.cx,
        "Nosotros queremos paz",
    );

    try std.testing.expectEqualStrings(
        "incl",
        representacion.sujeto.?.hint.?,
    );

    var q = try d.prep(
        "SELECT texto FROM traducciones " ++
            "WHERE pregunta_id=? AND lengua='kethari'",
    );
    defer q.done();

    try q.bind(.{exclusivo.id});
    try std.testing.expect(try q.step());

    try std.testing.expectEqualStrings(
        "anir parn thal",
        q.txt(0),
    );

    try std.testing.expect(
        try d.transmisionAutorizada(exclusivo.id),
    );
}
test "AXF-10 CP-18: integridad de las 21 senales oficiales" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const manual = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    const semana1 = try carga.cargarArchivo(
        &d,
        "datos/senales_semana1.txt",
    );

    const semana2 = try carga.cargarArchivo(
        &d,
        "datos/senales_semana2.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        manual.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        semana1.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        semana2.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 15),
        semana1.senales,
    );

    try std.testing.expectEqual(
        @as(u32, 6),
        semana2.senales,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        semana2.corregidas,
    );

    const s = try traductor.iniciar(&d);

    var q = try d.prep(
        "SELECT dia, voz, transcripcion " ++
            "FROM senales ORDER BY dia, id",
    );
    defer q.done();

    var total: usize = 0;
    var kethari: usize = 0;
    var ozh: usize = 0;
    var desconocidas: usize = 0;
    var interpretadas: usize = 0;

    while (try q.step()) {
        const dia = q.int(0);
        const voz = q.txt(1);
        const transcripcion = q.txt(2);

        total += 1;

        if (u.eq(voz, "desconocida")) {
            desconocidas += 1;

            try std.testing.expectEqual(
                @as(i64, 6),
                dia,
            );

            try std.testing.expectEqualStrings(
                "",
                transcripcion,
            );

            continue;
        }

        if (u.eq(voz, "kethari")) {
            kethari += 1;
        } else if (u.eq(voz, "ozh")) {
            ozh += 1;
        } else {
            return error.VozNoReconocida;
        }

        try std.testing.expect(
            transcripcion.len > 0,
        );

        const lectura = valid.retrotraducir(
            s.cx,
            voz,
            transcripcion,
        );

        if (!lectura.ok) {
            std.debug.print(
                "\nAXF-10: senal no interpretable\n" ++
                    "Dia: {d}\n" ++
                    "Voz: {s}\n" ++
                    "Transcripcion: {s}\n",
                .{ dia, voz, transcripcion },
            );
        }

        try std.testing.expect(lectura.ok);

        interpretadas += 1;
    }

    try std.testing.expectEqual(
        @as(usize, 21),
        total,
    );

    try std.testing.expectEqual(
        @as(usize, 10),
        kethari,
    );

    try std.testing.expectEqual(
        @as(usize, 10),
        ozh,
    );

    try std.testing.expectEqual(
        @as(usize, 1),
        desconocidas,
    );

    try std.testing.expectEqual(
        @as(usize, 20),
        interpretadas,
    );

    var evidencias = try d.prep(
        "SELECT COUNT(*) FROM evidencias_lexicas e " ++
            "JOIN senales s ON s.id=e.senal_id " ++
            "WHERE s.voz='desconocida'",
    );
    defer evidencias.done();

    try std.testing.expect(try evidencias.step());

    try std.testing.expectEqual(
        @as(i64, 0),
        evidencias.int(0),
    );

    std.debug.print(
        "\nAXF-10: senales oficiales: {d}\n" ++
            "AXF-10: senales kethari: {d}\n" ++
            "AXF-10: senales ozh: {d}\n" ++
            "AXF-10: senales interpretadas: {d}\n" ++
            "AXF-10: senales sin transcripcion: {d}\n",
        .{
            total,
            kethari,
            ozh,
            interpretadas,
            desconocidas,
        },
    );
}
test "AXF-12 CP-01: identificacion de raices lexicas" {
    const Caso = struct {
        lema: []const u8,
        raiz: []const u8,
    };

    const casos = [_]Caso{
        .{ .lema = "enviar", .raiz = "envi" },
        .{ .lema = "venir", .raiz = "ven" },
        .{ .lema = "querer", .raiz = "quer" },
        .{ .lema = "llegar", .raiz = "lleg" },
        .{ .lema = "esperar", .raiz = "esper" },
        .{ .lema = "hablar", .raiz = "habl" },
        .{ .lema = "escuchar", .raiz = "escuch" },
        .{ .lema = "ver", .raiz = "v" },
    };

    for (casos) |caso| {
        try std.testing.expectEqualStrings(
            caso.raiz,
            morfo.raizInfinitivo(caso.lema),
        );
    }
}
test "AXF-12 CP-02: raiz persona numero y tiempo de verbos regulares" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    const analisis = morfo.analizar(
        s.cx,
        "enviaron",
        false,
    );

    var encontrado = false;

    for (analisis) |a| {
        if (u.eq(a.lema, "enviar") and
            a.tiempo == .pasado and
            a.persona == 3 and
            a.plural)
        {
            try std.testing.expectEqualStrings(
                "envi",
                a.raiz,
            );

            encontrado = true;
        }
    }

    try std.testing.expect(encontrado);
}
test "AXF-12 CP-03: raiz persona numero y tiempo de verbos irregulares" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    const Caso = struct {
        forma: []const u8,
        lema: []const u8,
        raiz: []const u8,
        tiempo: ir.Tiempo,
        persona: u8,
        plural: bool,
        acento: bool,
    };

    const casos = [_]Caso{
        .{
            .forma = "vendran",
            .lema = "venir",
            .raiz = "ven",
            .tiempo = .futuro,
            .persona = 3,
            .plural = true,
            .acento = true,
        },
        .{
            .forma = "quieren",
            .lema = "querer",
            .raiz = "quer",
            .tiempo = .presente,
            .persona = 3,
            .plural = true,
            .acento = false,
        },
        .{
            .forma = "vimos",
            .lema = "ver",
            .raiz = "v",
            .tiempo = .pasado,
            .persona = 1,
            .plural = true,
            .acento = false,
        },
    };

    for (casos) |caso| {
        const analisis = morfo.analizar(
            s.cx,
            caso.forma,
            caso.acento,
        );

        var encontrado = false;

        for (analisis) |a| {
            if (u.eq(a.lema, caso.lema) and
                a.tiempo == caso.tiempo and
                a.persona == caso.persona and
                a.plural == caso.plural)
            {
                try std.testing.expectEqualStrings(
                    caso.raiz,
                    a.raiz,
                );

                encontrado = true;
            }
        }

        if (!encontrado) {
            std.debug.print(
                "\nAnalisis morfologico no encontrado: {s}\n",
                .{caso.forma},
            );
        }

        try std.testing.expect(encontrado);
    }
}
test "AXF-12 CP-04: carga completa de reglas complementarias" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    const s = try axf07PrepararAislado(&d);

    const Regla = struct {
        clave: []const u8,
        valor: []const u8,
    };

    const reglas = [_]Regla{
        .{ .clave = "concordancia.yo", .valor = "1s" },
        .{ .clave = "concordancia.tu", .valor = "2s" },
        .{ .clave = "concordancia.usted", .valor = "3s" },
        .{ .clave = "concordancia.el", .valor = "3s" },
        .{ .clave = "concordancia.ella", .valor = "3s" },
        .{ .clave = "concordancia.nosotros", .valor = "1p" },
        .{ .clave = "concordancia.ustedes", .valor = "3p" },
        .{ .clave = "concordancia.ellos", .valor = "3p" },
        .{ .clave = "concordancia.ellas", .valor = "3p" },
        .{ .clave = "concordancia.nominal.singular", .valor = "3s" },
        .{ .clave = "concordancia.nominal.plural", .valor = "3p" },
        .{ .clave = "concordancia.interrogativo", .valor = "3s" },
        .{ .clave = "perifrasis.auxiliar", .valor = "ir" },
        .{ .clave = "perifrasis.preposicion", .valor = "a" },
        .{ .clave = "perifrasis.tiempo_auxiliar", .valor = "presente" },
    };

    for (reglas) |regla| {
        const valor = s.cx.regla("es", regla.clave);

        try std.testing.expect(valor != null);

        try std.testing.expectEqualStrings(
            regla.valor,
            valor.?,
        );
    }
}
test "AXF-12 CP-05: recarga idempotente de reglas complementarias" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    _ = try axf07PrepararAislado(&d);

    const revision_anterior = try d.revisionActual();

    try std.testing.expect(revision_anterior != null);

    const resultado = try carga.cargarArchivo(
        &d,
        "datos/reglas_es.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        resultado.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        resultado.nuevas,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        resultado.corregidas,
    );

    try std.testing.expect(resultado.revision == null);

    try std.testing.expectEqual(
        revision_anterior,
        try d.revisionActual(),
    );
}
test "AXF-12 CP-06: reglas invalidas revierten la carga completa" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    _ = try axf07PrepararAislado(&d);

    const revision_anterior = try d.revisionActual();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "reglas_invalidas.txt",
        .data =
        \\REGLA|es|concordancia.yo|3p
        \\REGLA|es|concordancia.ellos|9x
        ,
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "reglas_invalidas.txt",
    );
    defer std.testing.allocator.free(ruta);

    const resultado = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expect(resultado.errores > 0);

    try std.testing.expect(resultado.revision == null);

    try std.testing.expectEqual(
        revision_anterior,
        try d.revisionActual(),
    );

    const posterior = try traductor.iniciar(&d);

    try std.testing.expectEqualStrings(
        "1s",
        posterior.cx.regla("es", "concordancia.yo").?,
    );

    try std.testing.expectEqualStrings(
        "3p",
        posterior.cx.regla("es", "concordancia.ellos").?,
    );
}
test "AXF-12 CP-07: actualizacion externa de concordancia" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var anterior = try axf07PrepararAislado(&d);

    const revision_anterior = try d.revisionActual();

    const inicial = try traductor.traducir(
        &anterior,
        "Ellos quieren paz",
        false,
    );

    try std.testing.expect(
        u.eq(inicial.estado, "traducida"),
    );

    try std.testing.expect(
        try d.transmisionAutorizada(inicial.id),
    );

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "concordancia.txt",
        .data = "REGLA|es|concordancia.ellos|1s\n",
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "concordancia.txt",
    );
    defer std.testing.allocator.free(ruta);

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        cambio.corregidas,
    );

    try std.testing.expect(cambio.revision != null);

    try std.testing.expect(
        cambio.revision.? > revision_anterior.?,
    );

    var posterior = try traductor.iniciar(&d);

    try std.testing.expectEqualStrings(
        "1s",
        posterior.cx.regla("es", "concordancia.ellos").?,
    );

    const nueva = try traductor.traducir(
        &posterior,
        "Ellos quieren paz",
        false,
    );

    try std.testing.expect(
        u.eq(nueva.estado, "retenida"),
    );

    try std.testing.expect(
        !try d.transmisionAutorizada(nueva.id),
    );

    try std.testing.expect(
        try d.transmisionAutorizada(inicial.id),
    );
}
test "AXF-12 CP-08: concordancia pronominal mediante reglas externas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const validas = [_][]const u8{
        "Yo quiero paz",
        "Tu quieres paz",
        "Usted quiere paz",
        "El quiere paz",
        "Ella quiere paz",
        "Nosotros queremos paz",
        "Ustedes quieren paz",
        "Ellos quieren paz",
        "Ellas quieren paz",
    };

    for (validas) |original| {
        const r = try traductor.traducir(
            &s,
            original,
            false,
        );

        if (!u.eq(r.estado, "traducida")) {
            std.debug.print(
                "\nAXF-12 CP-08: traduccion valida rechazada: {s}\n",
                .{original},
            );
        }

        try std.testing.expect(
            u.eq(r.estado, "traducida"),
        );

        try std.testing.expect(
            try d.transmisionAutorizada(r.id),
        );
    }

    const invalidas = [_][]const u8{
        "Yo quieren paz",
        "Tu queremos paz",
        "Usted quiero paz",
        "Ella quieren paz",
        "Nosotros quiere paz",
        "Ustedes quiero paz",
        "Ellos queremos paz",
        "Ellas quieres paz",
    };

    for (invalidas) |original| {
        const r = try traductor.traducir(
            &s,
            original,
            false,
        );

        if (!u.eq(r.estado, "retenida")) {
            std.debug.print(
                "\nAXF-12 CP-08: concordancia invalida aceptada: {s}\n",
                .{original},
            );
        }

        try std.testing.expect(
            u.eq(r.estado, "retenida"),
        );

        try std.testing.expect(
            !try d.transmisionAutorizada(r.id),
        );
    }
}
test "AXF-12 CP-09: concordancia nominal e interrogativa" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const validas = [_][]const u8{
        "La nave llego",
        "Las naves llegaron",
        "Llegaron quince naves",
        "¿Quién envió el mensaje?",
    };

    for (validas) |original| {
        const r = try traductor.traducir(
            &s,
            original,
            false,
        );

        if (!u.eq(r.estado, "traducida")) {
            std.debug.print(
                "\nAXF-12 CP-09: oracion valida rechazada: {s}\n",
                .{original},
            );
        }

        try std.testing.expect(
            u.eq(r.estado, "traducida"),
        );

        try std.testing.expect(
            try d.transmisionAutorizada(r.id),
        );
    }

    const invalidas = [_][]const u8{
        "La nave llegaron",
        "Las naves llego",
        "¿Quién enviaron el mensaje?",
    };

    for (invalidas) |original| {
        const r = try traductor.traducir(
            &s,
            original,
            false,
        );

        if (!u.eq(r.estado, "retenida")) {
            std.debug.print(
                "\nAXF-12 CP-09: concordancia invalida aceptada: {s}\n",
                .{original},
            );
        }

        try std.testing.expect(
            u.eq(r.estado, "retenida"),
        );

        try std.testing.expect(
            !try d.transmisionAutorizada(r.id),
        );
    }
}
test "AXF-12 CP-10: futuro perifrastico valido" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_][]const u8{
        "Ellos van a llegar",
        "Nosotros vamos a enviar mensajes",
        "Ellos van a querer paz",
    };

    for (casos) |original| {
        const r = try traductor.traducir(
            &s,
            original,
            false,
        );

        if (!u.eq(r.estado, "traducida")) {
            std.debug.print(
                "\nAXF-12 CP-10: perifrasis valida rechazada: {s}\n",
                .{original},
            );
        }

        try std.testing.expect(
            u.eq(r.estado, "traducida"),
        );

        try std.testing.expect(
            try d.transmisionAutorizada(r.id),
        );
    }
}
test "AXF-12 CP-11: futuro perifrastico negativo" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_][]const u8{
        "Ellos no van a llegar",
        "Nosotros no vamos a enviar mensajes",
        "Ellos no van a querer paz",
    };

    for (casos) |original| {
        const r = try traductor.traducir(
            &s,
            original,
            false,
        );

        if (!u.eq(r.estado, "traducida")) {
            std.debug.print(
                "\nAXF-12 CP-11: perifrasis negativa rechazada: {s}\n",
                .{original},
            );
        }

        try std.testing.expect(
            u.eq(r.estado, "traducida"),
        );

        try std.testing.expect(
            try d.transmisionAutorizada(r.id),
        );
    }
}
test "AXF-12 CP-12: rechazo de perifrasis incorrectas o incompletas" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const casos = [_][]const u8{
        "Ellos van de llegar",
        "Ellos van a",
        "Ellos van a llegaron",
        "Yo van a llegar",
        "Nosotros va a llegar",
        "Ellos vamos a querer paz",
        "Ellos fueron a llegar",
    };

    for (casos) |original| {
        const r = try traductor.traducir(
            &s,
            original,
            false,
        );

        if (!u.eq(r.estado, "retenida")) {
            std.debug.print(
                "\nAXF-12 CP-12: perifrasis invalida aceptada: {s}\n",
                .{original},
            );
        }

        try std.testing.expect(
            u.eq(r.estado, "retenida"),
        );

        try std.testing.expect(
            !try d.transmisionAutorizada(r.id),
        );
    }
}
test "AXF-12 CP-13: informacion morfologica en la representacion intermedia" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var s = try axf07PrepararAislado(&d);

    const Caso = struct {
        original: []const u8,
        lema: []const u8,
        raiz: []const u8,
        persona: u8,
        plural: bool,
        tiempo: ir.Tiempo,
        perifrastico: bool,
        negacion: bool,
        pregunta: bool,
    };

    const casos = [_]Caso{
        .{
            .original = "Nosotros enviamos mensajes",
            .lema = "enviar",
            .raiz = "envi",
            .persona = 1,
            .plural = true,
            .tiempo = .presente,
            .perifrastico = false,
            .negacion = false,
            .pregunta = false,
        },
        .{
            .original = "Ellos quieren paz",
            .lema = "querer",
            .raiz = "quer",
            .persona = 3,
            .plural = true,
            .tiempo = .presente,
            .perifrastico = false,
            .negacion = false,
            .pregunta = false,
        },
        .{
            .original = "Nosotros vimos estrellas",
            .lema = "ver",
            .raiz = "v",
            .persona = 1,
            .plural = true,
            .tiempo = .pasado,
            .perifrastico = false,
            .negacion = false,
            .pregunta = false,
        },
        .{
            .original = "¿Cuándo vendrán ustedes?",
            .lema = "venir",
            .raiz = "ven",
            .persona = 3,
            .plural = true,
            .tiempo = .futuro,
            .perifrastico = false,
            .negacion = false,
            .pregunta = true,
        },
        .{
            .original = "Ellos van a llegar",
            .lema = "llegar",
            .raiz = "lleg",
            .persona = 3,
            .plural = true,
            .tiempo = .futuro,
            .perifrastico = true,
            .negacion = false,
            .pregunta = false,
        },
        .{
            .original = "Nosotros no vamos a enviar mensajes",
            .lema = "enviar",
            .raiz = "envi",
            .persona = 1,
            .plural = true,
            .tiempo = .futuro,
            .perifrastico = true,
            .negacion = true,
            .pregunta = false,
        },
    };

    for (casos) |caso| {
        const representacion = try axf08EsperarIR(
            s.cx,
            caso.original,
        );

        std.debug.print(
            "\nAXF-12 CP-13: {s}\nIR: {s}\n",
            .{
                caso.original,
                ir.arbol(representacion),
            },
        );

        try std.testing.expectEqualStrings(
            caso.lema,
            representacion.verbo,
        );

        try std.testing.expectEqualStrings(
            caso.raiz,
            representacion.raiz,
        );

        try std.testing.expectEqual(
            @as(?u8, caso.persona),
            representacion.persona,
        );

        try std.testing.expectEqual(
            @as(?bool, caso.plural),
            representacion.plural_verbal,
        );

        try std.testing.expectEqual(
            caso.tiempo,
            representacion.tiempo,
        );

        try std.testing.expectEqual(
            caso.perifrastico,
            representacion.futuro_perifrastico,
        );

        try std.testing.expectEqual(
            caso.negacion,
            representacion.neg,
        );

        try std.testing.expectEqual(
            caso.pregunta,
            representacion.pregunta,
        );

        const r = try traductor.traducir(
            &s,
            caso.original,
            false,
        );

        try std.testing.expect(
            u.eq(r.estado, "traducida"),
        );

        try std.testing.expect(
            try d.transmisionAutorizada(r.id),
        );
    }
}
test "AXF-12 CP-14: actualizacion externa del futuro perifrastico" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var anterior = try axf07PrepararAislado(&d);

    const revision_anterior = try d.revisionActual();

    const inicial = try traductor.traducir(
        &anterior,
        "Ellos van a llegar",
        false,
    );

    try std.testing.expect(
        u.eq(inicial.estado, "traducida"),
    );

    try std.testing.expect(
        try d.transmisionAutorizada(inicial.id),
    );

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "perifrasis.txt",
        .data =
        \\FUN|de|prep|
        \\REGLA|es|perifrasis.preposicion|de
        ,
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "perifrasis.txt",
    );
    defer std.testing.allocator.free(ruta);

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        cambio.corregidas,
    );

    try std.testing.expectEqual(
        @as(u32, 1),
        cambio.nuevas,
    );

    try std.testing.expect(cambio.revision != null);

    try std.testing.expect(
        cambio.revision.? > revision_anterior.?,
    );

    var posterior = try traductor.iniciar(&d);

    try std.testing.expectEqualStrings(
        "de",
        posterior.cx.regla(
            "es",
            "perifrasis.preposicion",
        ).?,
    );

    const rechazada = try traductor.traducir(
        &posterior,
        "Ellos van a llegar",
        false,
    );

    try std.testing.expect(
        u.eq(rechazada.estado, "retenida"),
    );

    try std.testing.expect(
        !try d.transmisionAutorizada(rechazada.id),
    );

    const aceptada = try traductor.traducir(
        &posterior,
        "Ellos van de llegar",
        false,
    );

    try std.testing.expect(
        u.eq(aceptada.estado, "traducida"),
    );

    try std.testing.expect(
        try d.transmisionAutorizada(aceptada.id),
    );

    try std.testing.expect(
        try d.transmisionAutorizada(inicial.id),
    );
}
test "AXF-12 CP-15: ausencia de reglas complementarias" {
    var d = try dbm.Db.open(":memory:");
    defer d.close();

    try d.inicializar();

    const manual = try carga.cargarArchivo(
        &d,
        "datos/manual_v0.7.txt",
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        manual.errores,
    );

    // No cargar las reglas complementarias todavia.
    var incompleto = try traductor.iniciar(&d);

    try std.testing.expect(
        incompleto.cx.regla(
            "es",
            "concordancia.ellos",
        ) == null,
    );

    try std.testing.expect(
        incompleto.cx.regla(
            "es",
            "perifrasis.auxiliar",
        ) == null,
    );

    const casos = [_][]const u8{
        "Ellos quieren paz",
        "Ellos van a llegar",
    };

    for (casos) |original| {
        const r = try traductor.traducir(
            &incompleto,
            original,
            false,
        );

        try std.testing.expect(
            u.eq(r.estado, "retenida"),
        );

        try std.testing.expect(
            !try d.transmisionAutorizada(r.id),
        );
    }

    // Completar el conocimiento sin recompilar.
    try cargarReglasEs(&d);

    var completo = try traductor.iniciar(&d);

    for (casos) |original| {
        const r = try traductor.traducir(
            &completo,
            original,
            false,
        );

        try std.testing.expect(
            u.eq(r.estado, "traducida"),
        );

        try std.testing.expect(
            try d.transmisionAutorizada(r.id),
        );
    }
}
test "AXF-12 CP-16: conservacion historica de reglas complementarias" {
    const Ctx = @import("ctx.zig").Ctx;

    var d = try dbm.Db.open(":memory:");
    defer d.close();

    var anterior = try axf07PrepararAislado(&d);

    const r1 = (try d.revisionActual()).?;

    try std.testing.expectEqualStrings(
        "3p",
        anterior.cx.regla(
            "es",
            "concordancia.ellos",
        ).?,
    );

    try std.testing.expectEqualStrings(
        "a",
        anterior.cx.regla(
            "es",
            "perifrasis.preposicion",
        ).?,
    );

    const primera = try traductor.traducir(
        &anterior,
        "Ellos quieren paz",
        false,
    );

    try std.testing.expect(
        u.eq(primera.estado, "traducida"),
    );

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(.{
        .sub_path = "actualizacion.txt",
        .data =
        \\REGLA|es|concordancia.ellos|1s
        \\REGLA|es|perifrasis.preposicion|de
        ,
    });

    const ruta = try tmp.dir.realpathAlloc(
        std.testing.allocator,
        "actualizacion.txt",
    );
    defer std.testing.allocator.free(ruta);

    const cambio = try carga.cargarArchivo(
        &d,
        ruta,
    );

    try std.testing.expectEqual(
        @as(u32, 0),
        cambio.errores,
    );

    try std.testing.expectEqual(
        @as(u32, 2),
        cambio.corregidas,
    );

    const r2 = cambio.revision.?;

    try std.testing.expect(r2 > r1);

    var posterior = try traductor.iniciar(&d);

    // Conocimiento vigente.
    try std.testing.expectEqualStrings(
        "1s",
        posterior.cx.regla(
            "es",
            "concordancia.ellos",
        ).?,
    );

    try std.testing.expectEqualStrings(
        "de",
        posterior.cx.regla(
            "es",
            "perifrasis.preposicion",
        ).?,
    );

    // El contexto anterior conserva su conocimiento.
    try std.testing.expectEqualStrings(
        "3p",
        anterior.cx.regla(
            "es",
            "concordancia.ellos",
        ).?,
    );

    try std.testing.expectEqualStrings(
        "a",
        anterior.cx.regla(
            "es",
            "perifrasis.preposicion",
        ).?,
    );

    const segunda = try traductor.traducir(
        &posterior,
        "Ellos quieren paz",
        false,
    );

    try std.testing.expect(
        u.eq(segunda.estado, "retenida"),
    );

    try std.testing.expect(
        try d.transmisionAutorizada(primera.id),
    );

    try std.testing.expect(
        !try d.transmisionAutorizada(segunda.id),
    );

    try std.testing.expectEqual(
        @as(?i64, r1),
        primera.revision,
    );

    try std.testing.expectEqual(
        @as(?i64, r2),
        segunda.revision,
    );

    // Reconstruir ambas revisiones directamente desde SQLite.
    const historico_anterior = try Ctx.cargarRevision(
        &d,
        r1,
    );

    const historico_posterior = try Ctx.cargarRevision(
        &d,
        r2,
    );

    // Verificar la identidad de las revisiones reconstruidas.
    try std.testing.expectEqual(
        @as(?i64, r1),
        historico_anterior.revision,
    );

    try std.testing.expectEqual(
        @as(?i64, r2),
        historico_posterior.revision,
    );

    // Verificar el conocimiento de la primera revision.
    try std.testing.expectEqualStrings(
        "3p",
        historico_anterior.regla(
            "es",
            "concordancia.ellos",
        ).?,
    );

    try std.testing.expectEqualStrings(
        "a",
        historico_anterior.regla(
            "es",
            "perifrasis.preposicion",
        ).?,
    );

    // Verificar el conocimiento de la segunda revision.
    try std.testing.expectEqualStrings(
        "1s",
        historico_posterior.regla(
            "es",
            "concordancia.ellos",
        ).?,
    );

    try std.testing.expectEqualStrings(
        "de",
        historico_posterior.regla(
            "es",
            "perifrasis.preposicion",
        ).?,
    );
}
