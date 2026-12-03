//! Interfaz de línea de comandos del traductor Axios.
const std = @import("std");
const u = @import("util.zig");
const dbm = @import("db.zig");
const carga = @import("carga.zig");
const norm = @import("norm.zig");
const traductor = @import("traductor.zig");
const valid = @import("valid.zig");

const ayuda =
    \\Traductor Axios — español → Kethari y Ozh
    \\
    \\Uso: axios [--bd archivo.db] [--traza] <orden> ...
    \\  traducir "<pregunta>"           traduce a las dos lenguas y lo registra todo
    \\  cargar <archivo>                incorpora el manual, una corrección o un archivo de señales
    \\  historial [desde <fecha>]       lista las preguntas, resultados y revisiones utilizadas
    \\  recuperar                      recupera preguntas con procesamiento interrumpido
    \\                                 ejecutar sin otras instancias traduciendo
    \\  revisiones                     lista las revisiones del conocimiento disponibles
    \\  palabra <término>              consulta todas las versiones conocidas de una palabra
    \\  palabra <término> en <fecha>   consulta el significado en una fecha (AAAA-MM-DD)
    \\  palabra <término> revision <id> consulta el significado en una revisión específica
    \\  evidencias <término>             consulta la procedencia histórica de una palabra
    \\  evidencias <término> revision <id> consulta evidencias disponibles hasta una revisión
    \\  evidencias <término> en <fecha>   consulta evidencias disponibles hasta una fecha UTC
    \\  leer <kethari|ozh> "<texto>"    relee una frase alienígena y la retrotraduce al español
    \\Sin orden: consola interactiva (:traza, :arbol, :tokens, salir).
    \\Diagnóstico: -a/--arbol, --tokens; -d/--destino kethari|ozh filtra la salida.
    \\Opciones: --traza  muestra la salida de cada fase;  --bd  base de datos (por defecto axios.db)
    \\Carga inicial del conocimiento:
    \\  axios cargar datos/manual_v0.7.txt
    \\  axios cargar datos/reglas_es.txt
    \\  axios cargar datos/senales_semana1.txt
    \\
    \\Actualizacion del conocimiento:
    \\  axios cargar datos/senales_semana2.txt
    \\
    \\Las reglas complementarias del espanol deben cargarse antes
    \\de traducir preguntas. Las actualizaciones no requieren recompilar.
    \\
    \\  Fechas UTC admitidas:
    \\    AAAA-MM-DD
    \\    AAAA-MM-DD HH:MM:SS
    \\    AAAA-MM-DD HH:MM:SS.mmm
    \\
;

const Destino = enum { ambas, kethari, ozh };
const Opciones = struct {
    traza: bool = false,
    arbol: bool = false,
    tokens: bool = false,
    destino: Destino = .ambas,
};

pub fn main() !u8 {
    const args = try std.process.argsAlloc(std.heap.page_allocator);
    defer std.process.argsFree(std.heap.page_allocator, args);
    var bd: []const u8 = "axios.db";
    var rest: u.List([]const u8) = .{};
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        if (u.eq(args[i], "--bd")) {
            if (i + 1 == args.len) return fallo("falta el archivo después de --bd");
            i += 1;
            bd = args[i];
        } else rest.add(args[i]);
    }
    const r = rest.slice();
    if (r.len > 0 and esAyuda(r[0])) {
        u.print("{s}", .{ayuda});
        return 0;
    }
    var db = try dbm.Db.open(bd);
    defer db.close();
    try db.inicializar();
    if (r.len == 0) {
        try consola(&db);
        return 0;
    }
    return ejecutar(&db, r, .{});
}

fn esAyuda(s: []const u8) bool {
    return u.eq(s, "ayuda") or u.eq(s, ":ayuda") or u.eq(s, "--ayuda") or u.eq(s, "--help") or u.eq(s, "-h");
}

fn fallo(motivo: []const u8) u8 {
    std.debug.print("{s}\n", .{motivo});
    return 1;
}

fn consola(db: *dbm.Db) !void {
    var opciones = Opciones{};
    var entrada = std.io.bufferedReader(std.io.getStdIn().reader());
    var buffer: [64 * 1024]u8 = undefined;
    u.print("Axios interactivo · ayuda para ver órdenes, salir para terminar.\n", .{});
    while (true) {
        defer u.reiniciarArena();
        u.print("axios> ", .{});
        const cruda = entrada.reader().readUntilDelimiterOrEof(&buffer, '\n') catch |err| switch (err) {
            error.StreamTooLong => {
                while (true) {
                    const byte = entrada.reader().readByte() catch |e| switch (e) {
                        error.EndOfStream => return,
                        else => return e,
                    };
                    if (byte == '\n') break;
                }
                _ = fallo("La línea supera 64 KiB");
                continue;
            },
            else => return err,
        } orelse break;
        const linea = u.trim(cruda);
        if (linea.len == 0) continue;
        if (u.eq(linea, "salir") or u.eq(linea, ":salir") or u.eq(linea, ":q") or u.eq(linea, "exit")) break;
        if (u.eq(linea, ":traza")) {
            opciones.traza = !opciones.traza;
            u.print("Traza: {s}\n", .{if (opciones.traza) "activada" else "desactivada"});
        } else if (u.eq(linea, ":arbol")) {
            opciones.arbol = !opciones.arbol;
            u.print("Árbol: {s}\n", .{if (opciones.arbol) "activado" else "desactivado"});
        } else if (u.eq(linea, ":tokens")) {
            opciones.tokens = !opciones.tokens;
            u.print("Tokens: {s}\n", .{if (opciones.tokens) "activados" else "desactivados"});
        } else {
            const argumentos = dividir(linea) orelse {
                _ = fallo("Hay una comilla sin cerrar");
                continue;
            };
            _ = try ejecutar(db, argumentos, opciones);
        }
    }
    u.print("\n", .{});
}

fn dividir(linea: []const u8) ?[]const []const u8 {
    var partes: u.List([]const u8) = .{};
    var i: usize = 0;
    while (i < linea.len) {
        if (std.ascii.isWhitespace(linea[i])) {
            i += 1;
            continue;
        }
        const comilla = linea[i] == '"' or linea[i] == '\'';
        const inicio = i;
        i += 1;
        if (comilla) {
            const fin = std.mem.indexOfScalarPos(u8, linea, i, linea[inicio]) orelse return null;
            if (fin + 1 < linea.len and !std.ascii.isWhitespace(linea[fin + 1])) return null;
            partes.add(linea[i..fin]);
            i = fin + 1;
        } else {
            while (i < linea.len and !std.ascii.isWhitespace(linea[i])) : (i += 1) {}
            partes.add(linea[inicio..i]);
        }
    }
    return partes.slice();
}

/// Valida fechas UTC en los formatos:
/// AAAA-MM-DD
/// AAAA-MM-DD HH:MM:SS
/// AAAA-MM-DD HH:MM:SS.mmm
pub fn fechaValida(fecha: []const u8) bool {
    if (fecha.len != 10 and
        fecha.len != 19 and
        fecha.len != 23)
    {
        return false;
    }

    // Validar separadores y caracteres numericos.
    for (fecha, 0..) |c, i| {
        switch (i) {
            4, 7 => {
                if (c != '-') return false;
            },
            10 => {
                if (c != ' ') return false;
            },
            13, 16 => {
                if (c != ':') return false;
            },
            19 => {
                if (c != '.') return false;
            },
            else => {
                if (!std.ascii.isDigit(c))
                    return false;
            },
        }
    }

    const anio = std.fmt.parseInt(
        u32,
        fecha[0..4],
        10,
    ) catch return false;

    const mes = std.fmt.parseInt(
        u32,
        fecha[5..7],
        10,
    ) catch return false;

    const dia = std.fmt.parseInt(
        u32,
        fecha[8..10],
        10,
    ) catch return false;

    if (anio == 0 or mes == 0 or mes > 12)
        return false;

    // Calendario gregoriano.
    const bisiesto =
        anio % 400 == 0 or
        (anio % 4 == 0 and anio % 100 != 0);

    const dias_mes: u32 = switch (mes) {
        1, 3, 5, 7, 8, 10, 12 => 31,
        4, 6, 9, 11 => 30,
        2 => if (bisiesto) 29 else 28,
        else => return false,
    };

    if (dia == 0 or dia > dias_mes)
        return false;

    if (fecha.len >= 19) {
        const hora = std.fmt.parseInt(
            u32,
            fecha[11..13],
            10,
        ) catch return false;

        const minuto = std.fmt.parseInt(
            u32,
            fecha[14..16],
            10,
        ) catch return false;

        const segundo = std.fmt.parseInt(
            u32,
            fecha[17..19],
            10,
        ) catch return false;

        if (hora > 23 or
            minuto > 59 or
            segundo > 59)
        {
            return false;
        }
    }

    return true;
}

/// Limite superior del periodo consultado.
pub fn fechaHasta(
    fecha: []const u8,
) ?[]const u8 {
    if (!fechaValida(fecha))
        return null;

    return switch (fecha.len) {
        10 => u.fmt(
            "{s} 23:59:59.999",
            .{fecha},
        ),
        19 => u.fmt(
            "{s}.999",
            .{fecha},
        ),
        23 => fecha,
        else => null,
    };
}

/// Limite inferior del periodo consultado.
pub fn fechaDesde(
    fecha: []const u8,
) ?[]const u8 {
    if (!fechaValida(fecha))
        return null;

    return switch (fecha.len) {
        10 => u.fmt(
            "{s} 00:00:00",
            .{fecha},
        ),
        19, 23 => fecha,
        else => null,
    };
}

fn ejecutar(db: *dbm.Db, r: []const []const u8, defaults: Opciones) !u8 {
    if (r.len == 0) return 0;
    const cmd = r[0];
    if (esAyuda(cmd)) {
        u.print("{s}", .{ayuda});
    } else if (u.eq(cmd, "cargar")) {
        if (r.len < 2) return fallo("uso: cargar <archivo>");
        if (!try cmdCargar(db, try std.mem.join(u.alloc(), " ", r[1..]))) return 1;
    } else if (u.eq(cmd, "revisiones")) {
        if (r.len != 1) {
            return fallo("uso: revisiones");
        }

        try cmdRevisiones(db);
    } else if (u.eq(cmd, "recuperar")) {
        if (r.len != 1) {
            return fallo("uso: recuperar");
        }

        const recuperadas = db.recuperarProcesamientos() catch |causa| {
            return fallo(
                u.fmt(
                    "No se pudo completar la recuperacion: {s}",
                    .{@errorName(causa)},
                ),
            );
        };

        u.print(
            "Preguntas recuperadas: {d}\n",
            .{recuperadas},
        );

        if (recuperadas == 0) {
            u.print(
                "No existen procesamientos pendientes.\n",
                .{},
            );
        } else {
            u.print(
                "Las preguntas recuperadas quedaron " ++
                    "en estado error, sin transmision autorizada.\n",
                .{},
            );
        }
    } else if (u.eq(cmd, "historial")) {
        const desde = if (r.len == 1)
            ""
        else if (r.len == 3 and
            u.eq(r[1], "desde"))
            r[2]
        else if (r.len == 2 and
            !u.eq(r[1], "desde"))
            r[1]
        else
            return fallo(
                "uso: historial [desde <fecha>]",
            );

        if (r.len == 1) {
            try cmdHistorial(db, "");
        } else {
            const limite = fechaDesde(desde) orelse return fallo(
                "fecha invalida: use AAAA-MM-DD " ++
                    "o AAAA-MM-DD HH:MM:SS[.mmm] UTC",
            );

            try cmdHistorial(db, limite);
        }
    } else if (u.eq(cmd, "palabra") or
        u.eq(cmd, "evidencias"))
    {
        if (r.len < 2) {
            return fallo(
                "uso: palabra|evidencias <termino> " ++
                    "[en <fecha> | revision <id>]",
            );
        }

        // Detectar modificadores sin argumento.
        if (r.len >= 3 and
            (u.eq(r[r.len - 1], "revision") or
                u.eq(r[r.len - 1], "en")))
        {
            return fallo(
                "falta el identificador de revision " ++
                    "o la fecha de consulta",
            );
        }

        var fecha: []const u8 = "";
        var fin: usize = r.len;
        var revision: ?i64 = null;

        if (r.len >= 4 and
            u.eq(r[r.len - 2], "revision"))
        {
            const valor = r[r.len - 1];

            if (valor.len == 0) {
                return fallo(
                    "identificador de revision invalido",
                );
            }

            for (valor) |c| {
                if (!std.ascii.isDigit(c)) {
                    return fallo(
                        "identificador de revision invalido",
                    );
                }
            }

            const id = std.fmt.parseInt(
                i64,
                valor,
                10,
            ) catch {
                return fallo(
                    "identificador de revision invalido",
                );
            };

            if (id <= 0) {
                return fallo(
                    "la revision debe ser un entero positivo",
                );
            }

            revision = id;
            fin = r.len - 2;
        } else if (r.len >= 4 and
            u.eq(r[r.len - 2], "en"))
        {
            fecha = fechaHasta(r[r.len - 1]) orelse return fallo(
                "fecha invalida: use AAAA-MM-DD " ++
                    "o AAAA-MM-DD HH:MM:SS[.mmm] UTC",
            );

            fin = r.len - 2;
        }

        const termino = u.trim(
            try std.mem.join(
                u.alloc(),
                " ",
                r[1..fin],
            ),
        );

        if (termino.len == 0) {
            return fallo(
                "falta el termino que se desea consultar",
            );
        }

        const solo_evidencias = u.eq(cmd, "evidencias");

        if (revision) |id| {
            if (!try db.existeRevision(id)) {
                u.print(
                    "La revision #{d} no existe.\n",
                    .{id},
                );

                return 1;
            }

            if (!solo_evidencias) {
                if (!try cmdPalabraRevision(
                    db,
                    termino,
                    id,
                )) {
                    return 1;
                }
            }

            try cmdEvidencias(
                db,
                termino,
                id,
                !solo_evidencias,
            );
        } else if (fecha.len > 0) {
            const id = (try revisionHastaFecha(
                db,
                fecha,
            )) orelse {
                u.print(
                    "No existen revisiones verificables " ++
                        "hasta {s} UTC.\n",
                    .{fecha},
                );

                return 0;
            };

            if (!solo_evidencias) {
                if (!try cmdPalabraRevision(
                    db,
                    termino,
                    id,
                )) {
                    return 1;
                }
            }

            try cmdEvidencias(
                db,
                termino,
                id,
                !solo_evidencias,
            );
        } else {
            if (!solo_evidencias) {
                try cmdPalabra(
                    db,
                    termino,
                    "",
                );
            }

            try cmdEvidencias(
                db,
                termino,
                null,
                false,
            );
        }
    } else if (u.eq(cmd, "leer")) {
        if (r.len < 3) {
            return fallo(
                "uso: leer <kethari|ozh> <texto>",
            );
        }

        const s = try traductor.iniciar(db);

        const v = valid.retrotraducir(
            s.cx,
            r[1],
            try std.mem.join(
                u.alloc(),
                " ",
                r[2..],
            ),
        );

        if (v.ok) {
            u.print(
                "se lee: {s}{s}\n",
                .{
                    v.glosa,
                    if (v.ambigua)
                        "   [estructura ambigua]"
                    else
                        "",
                },
            );
        } else {
            u.print(
                "no es válida: {s}\n",
                .{v.motivo},
            );
        }
    } else {
        var opciones = defaults;
        var partes: u.List([]const u8) = .{};
        var i: usize = if (u.eq(cmd, "traducir")) 1 else 0;
        while (i < r.len) : (i += 1) {
            const arg = r[i];
            if (u.eq(arg, "--traza") or u.eq(arg, "-t")) {
                opciones.traza = true;
            } else if (u.eq(arg, "--arbol") or u.eq(arg, "-a")) {
                opciones.arbol = true;
            } else if (u.eq(arg, "--tokens")) {
                opciones.tokens = true;
            } else if (u.eq(arg, "--destino") or u.eq(arg, "-d")) {
                if (i + 1 == r.len) return fallo("falta el destino: kethari u ozh");
                i += 1;
                opciones.destino = std.meta.stringToEnum(Destino, r[i]) orelse return fallo("destino inválido");
            } else if (std.mem.startsWith(u8, arg, "--")) {
                return fallo(u.fmt("opción desconocida: {s}", .{arg}));
            } else if (!u.eq(arg, "traducir") or partes.slice().len > 0) {
                partes.add(arg);
            }
        }
        const frase = u.trim(try std.mem.join(u.alloc(), " ", partes.slice()));
        if (frase.len == 0) return fallo("falta la pregunta a traducir");
        var s = try traductor.iniciar(db);

        const res = try traductor.traducir(
            &s,
            frase,
            opciones.traza,
        );

        mostrar(res, opciones);

        if (u.eq(res.estado, "error")) {
            return 1;
        }
    }
    return 0;
}

fn mostrar(res: traductor.Resultado, opciones: Opciones) void {
    u.print("\nPregunta #{d}: {s}\n", .{ res.id, res.estado });
    if (u.eq(res.estado, "error")) {
        if (res.revision) |revision| {
            u.print(
                "  Revision del conocimiento: #{d}\n",
                .{revision},
            );
        } else {
            u.print(
                "  Revision del conocimiento: no disponible\n",
                .{},
            );
        }

        u.print(
            "  ERROR DE PROCESAMIENTO: {s}\n",
            .{res.motivo},
        );

        u.print(
            "  Estado de transmision: no autorizada\n",
            .{},
        );

        return;
    }
    if (res.revision) |revision| {
        u.print(
            "  Revision del conocimiento: #{d}\n",
            .{revision},
        );
    } else {
        u.print(
            "  Revision del conocimiento: no disponible\n",
            .{},
        );
    }
    if (res.corregido.len > 0) u.print("  Español normalizado: {s}\n", .{res.corregido});
    if (opciones.tokens and res.tokens.len > 0) {
        u.print("  Tokens léxicos (posición en bytes desde cero):\n", .{});
        for (res.tokens) |token| u.print("    {s} @{d}: {s}\n", .{ @tagName(token.clase), token.orig, token.lexema });
    }
    if (opciones.arbol and res.arbol.len > 0) u.print("  Árbol: {s}\n", .{res.arbol});
    if (res.kethari.texto.len == 0 and res.ozh.texto.len == 0 and res.arbol.len == 0) {
        u.print("  SIN TRADUCCIÓN (retenida). Motivo: {s}\n", .{res.motivo});
        return;
    }
    if (u.eq(res.estado, "parcial")) u.print("  Solo diagnóstico. Se requieren ambas lenguas validadas para transmitir.\n", .{});
    const salidas = [_]struct { []const u8, traductor.Salida }{ .{ "Kethari", res.kethari }, .{ "Ozh", res.ozh } };
    for (salidas) |p| {
        if (opciones.destino != .ambas and !std.ascii.eqlIgnoreCase(@tagName(opciones.destino), p[0])) continue;
        if (p[1].valida) {
            u.print("  {s}: {s}\n", .{ p[0], p[1].texto });
        } else u.print("  {s}: (no se transmite) {s}\n", .{ p[0], p[1].detalle });
    }
    for (res.avisos) |a| u.print("  aviso: {s}\n", .{a});
    if (!u.eq(res.estado, "traducida")) u.print("  Explicación: {s}\n", .{res.motivo});
}

fn cmdCargar(db: *dbm.Db, ruta: []const u8) !bool {
    const st = carga.cargarArchivo(db, ruta) catch |e| {
        u.print("no se pudo cargar '{s}': {s}\n", .{ ruta, @errorName(e) });
        return false;
    };
    if (st.errores > 0) {
        u.print("Carga revertida: {d} errores en {s}\n", .{ st.errores, ruta });
        return false;
    }
    u.print("Cargado {s}: {d} nuevas, {d} corregidas (versión anterior conservada), {d} sin cambios, {d} señales nuevas, {d} errores\n", .{ ruta, st.nuevas, st.corregidas, st.iguales, st.senales, st.errores });
    if (st.revision) |revision| {
        u.print(
            "Revision registrada: #{d}\n",
            .{revision},
        );
    } else {
        u.print(
            "Sin nueva revision: no hubo cambios.\n",
            .{},
        );
    }
    if (st.senales == 0) return true;
    // verificación: ¿el sistema sabe leer las señales recién llegadas?
    const s = try traductor.iniciar(db);
    var q = try db.prep("SELECT dia,voz,transcripcion FROM senales WHERE origen=? ORDER BY id");
    try q.bind(.{ruta});
    while (try q.step()) {
        const voz = q.txt(1);
        const lengua: []const u8 = if (std.ascii.eqlIgnoreCase(voz, "kethari")) "kethari" else if (std.ascii.eqlIgnoreCase(voz, "ozh")) "ozh" else "";
        if (lengua.len == 0) {
            u.print("  día {d} {s}: (sin transcripción legible)\n", .{ q.int(0), voz });
            continue;
        }
        const v = valid.retrotraducir(s.cx, lengua, q.txt(2));
        if (v.ok) u.print("  día {d} {s}: se lee «{s}»\n", .{ q.int(0), voz, v.glosa }) else u.print("  día {d} {s}: NO se pudo leer «{s}»: {s}\n", .{ q.int(0), voz, q.txt(2), v.motivo });
    }
    q.done();
    return true;
}

fn cmdRevisiones(db: *dbm.Db) !void {
    var q = try db.prep(
        "SELECT r.id,r.fecha,r.origen,r.tipo," ++
            "EXISTS(SELECT 1 FROM instantaneas i " ++
            "WHERE i.revision_id=r.id) " ++
            "FROM revisiones r ORDER BY r.id",
    );
    defer q.done();

    var cantidad: usize = 0;

    while (try q.step()) {
        cantidad += 1;

        u.print(
            "Revision #{d} [{s} UTC]\n",
            .{ q.int(0), q.txt(1) },
        );

        u.print(
            "  Tipo: {s}\n",
            .{q.txt(3)},
        );

        u.print(
            "  Origen: {s}\n",
            .{q.txt(2)},
        );

        u.print(
            "  Instantanea: {s}\n",
            .{
                if (q.int(4) == 1)
                    "disponible"
                else
                    "no disponible",
            },
        );
    }

    if (cantidad == 0) {
        u.print(
            "(sin revisiones registradas)\n",
            .{},
        );
    }
}

/// Describe la vigencia de una referencia respecto
/// a la revision utilizada por la pregunta.
fn vigenciaHistorica(
    revision: ?i64,
    desde: ?i64,
    hasta: ?i64,
) []const u8 {
    const r = revision orelse
        return "vigencia no verificable";

    const inicio = desde orelse
        return "vigencia no verificable";

    if (r < inicio) {
        return "fuera de la revision";
    }

    if (hasta) |fin| {
        if (r >= fin) {
            return "fuera de la revision";
        }
    }

    return "vigente en la revision";
}

/// Recupera las versiones lexicas exactas registradas
/// durante una fase del procesamiento.
fn mostrarLexicoHistorico(
    db: *dbm.Db,
    titulo: []const u8,
    referencias: []const u8,
    revision: ?i64,
) !void {
    u.print(
        "       {s}:\n",
        .{titulo},
    );

    if (referencias.len == 0) {
        u.print(
            "         (sin referencias registradas)\n",
            .{},
        );

        return;
    }

    var partes = std.mem.splitScalar(
        u8,
        referencias,
        ',',
    );

    while (partes.next()) |parte| {
        const limpia = std.mem.trim(
            u8,
            parte,
            " \t\r\n",
        );

        const id = std.fmt.parseInt(
            i64,
            limpia,
            10,
        ) catch {
            u.print(
                "         Referencia invalida: {s}\n",
                .{limpia},
            );

            continue;
        };

        var q = try db.prep(
            "SELECT clase,es,sentido,kethari,ozh," ++
                "revision_desde,revision_hasta " ++
                "FROM lexico WHERE id=?",
        );

        defer q.done();

        try q.bind(.{id});

        if (!try q.step()) {
            u.print(
                "         #{d}: referencia no disponible\n",
                .{id},
            );

            continue;
        }

        const desde: ?i64 =
            if (q.isNull(5)) null else q.int(5);

        const hasta: ?i64 =
            if (q.isNull(6)) null else q.int(6);

        u.print(
            "         #{d} [{s}] espanol: {s}",
            .{
                id,
                q.txt(0),
                q.txt(1),
            },
        );

        if (q.txt(2).len > 0) {
            u.print(
                " ({s})",
                .{q.txt(2)},
            );
        }

        u.print(
            " | kethari: {s} | ozh: {s}\n",
            .{
                if (q.txt(3).len > 0)
                    q.txt(3)
                else
                    "(sin equivalente)",

                if (q.txt(4).len > 0)
                    q.txt(4)
                else
                    "(sin equivalente)",
            },
        );

        u.print(
            "           {s}\n",
            .{
                vigenciaHistorica(
                    revision,
                    desde,
                    hasta,
                ),
            },
        );
    }
}

/// Recupera los valores historicos de las reglas
/// consultadas durante el procesamiento.
fn mostrarReglasHistoricas(
    db: *dbm.Db,
    titulo: []const u8,
    referencias: []const u8,
    revision: ?i64,
) !void {
    u.print(
        "       {s}:\n",
        .{titulo},
    );

    if (referencias.len == 0) {
        u.print(
            "         (sin referencias registradas)\n",
            .{},
        );

        return;
    }

    var partes = std.mem.splitScalar(
        u8,
        referencias,
        ',',
    );

    while (partes.next()) |parte| {
        const limpia = std.mem.trim(
            u8,
            parte,
            " \t\r\n",
        );

        const id = std.fmt.parseInt(
            i64,
            limpia,
            10,
        ) catch {
            u.print(
                "         Referencia invalida: {s}\n",
                .{limpia},
            );

            continue;
        };

        var q = try db.prep(
            "SELECT lengua,clave,valor," ++
                "revision_desde,revision_hasta " ++
                "FROM reglas WHERE id=?",
        );

        defer q.done();

        try q.bind(.{id});

        if (!try q.step()) {
            u.print(
                "         #{d}: referencia no disponible\n",
                .{id},
            );

            continue;
        }

        const desde: ?i64 =
            if (q.isNull(3)) null else q.int(3);

        const hasta: ?i64 =
            if (q.isNull(4)) null else q.int(4);

        u.print(
            "         #{d} {s}.{s} = {s}\n",
            .{
                id,
                q.txt(0),
                q.txt(1),
                q.txt(2),
            },
        );

        u.print(
            "           {s}\n",
            .{
                vigenciaHistorica(
                    revision,
                    desde,
                    hasta,
                ),
            },
        );
    }
}

fn cmdHistorial(
    db: *dbm.Db,
    desde: []const u8,
) !void {
    var q = try db.prep(
        "SELECT id,fecha,original,corregido," ++
            "estado,motivo,revision_id " ++
            "FROM preguntas WHERE fecha >= ? " ++
            "ORDER BY id",
    );

    defer q.done();

    try q.bind(.{
        if (desde.len == 0)
            "0000"
        else
            desde,
    });

    var cantidad: usize = 0;

    while (try q.step()) {
        cantidad += 1;

        const id = q.int(0);

        const revision: ?i64 =
            if (q.isNull(6))
                null
            else
                q.int(6);

        u.print(
            "\n========================================\n",
            .{},
        );

        u.print(
            "#{d} [{s} UTC] {s}\n",
            .{
                id,
                q.txt(1),
                q.txt(4),
            },
        );

        u.print(
            "  Pregunta original: {s}\n",
            .{q.txt(2)},
        );

        if (q.txt(3).len > 0) {
            u.print(
                "  Espanol procesado: {s}\n",
                .{q.txt(3)},
            );
        }

        if (revision) |r| {
            u.print(
                "  Revision utilizada: #{d}\n",
                .{r},
            );
        } else {
            u.print(
                "  Revision: no registrada\n",
                .{},
            );
        }

        // Correcciones ortograficas registradas.
        {
            var c = try db.prep(
                "SELECT original,corregida,distancia " ++
                    "FROM correcciones " ++
                    "WHERE pregunta_id=? ORDER BY id",
            );

            defer c.done();

            try c.bind(.{id});

            while (try c.step()) {
                u.print(
                    "  Correccion: {s} -> {s} (d={d})\n",
                    .{
                        c.txt(0),
                        c.txt(1),
                        c.int(2),
                    },
                );
            }
        }

        // Traducciones y trazabilidad por lengua.
        {
            var t = try db.prep(
                "SELECT lengua,texto,valida,detalle," ++
                    "lexico_ids,reglas_ids," ++
                    "lexico_generacion_ids," ++
                    "reglas_generacion_ids," ++
                    "lexico_validacion_ids," ++
                    "reglas_validacion_ids," ++
                    "validacion_ejecutada," ++
                    "trazabilidad_version " ++
                    "FROM traducciones " ++
                    "WHERE pregunta_id=? ORDER BY id",
            );

            defer t.done();

            try t.bind(.{id});

            var salidas: usize = 0;

            while (try t.step()) {
                salidas += 1;

                u.print(
                    "\n  Lengua: {s}\n",
                    .{t.txt(0)},
                );

                u.print(
                    "     Traduccion: {s}\n",
                    .{
                        if (t.txt(1).len > 0)
                            t.txt(1)
                        else
                            "(sin traduccion generada)",
                    },
                );

                u.print(
                    "     Resultado: {s}\n",
                    .{
                        if (t.int(2) == 1)
                            "validada"
                        else
                            "no validada",
                    },
                );

                if (t.txt(3).len > 0) {
                    u.print(
                        "     Detalle: {s}\n",
                        .{t.txt(3)},
                    );
                }

                if (t.int(11) == 1) {
                    u.print(
                        "     Trazabilidad: detallada por fase\n",
                        .{},
                    );

                    const validacion =
                        if (t.isNull(10))
                            "desconocida"
                        else if (t.int(10) == 1)
                            "ejecutada"
                        else
                            "no ejecutada";

                    u.print(
                        "     Validacion: {s}\n",
                        .{validacion},
                    );

                    u.print(
                        "     GENERACION\n",
                        .{},
                    );

                    try mostrarLexicoHistorico(
                        db,
                        "Lexico consultado",
                        t.txt(6),
                        revision,
                    );

                    try mostrarReglasHistoricas(
                        db,
                        "Reglas consultadas",
                        t.txt(7),
                        revision,
                    );

                    u.print(
                        "     VALIDACION\n",
                        .{},
                    );

                    if (!t.isNull(10) and
                        t.int(10) == 0)
                    {
                        u.print(
                            "       No se ejecuto el validador.\n",
                            .{},
                        );
                    } else {
                        try mostrarLexicoHistorico(
                            db,
                            "Lexico consultado",
                            t.txt(8),
                            revision,
                        );

                        try mostrarReglasHistoricas(
                            db,
                            "Reglas consultadas",
                            t.txt(9),
                            revision,
                        );
                    }

                    u.print(
                        "     Lexico consolidado (ids): {s}\n",
                        .{t.txt(4)},
                    );

                    u.print(
                        "     Reglas consolidadas (ids): {s}\n",
                        .{t.txt(5)},
                    );
                } else {
                    u.print(
                        "     Trazabilidad: registro anterior\n",
                        .{},
                    );

                    u.print(
                        "     Sin separacion historica verificable por fase.\n",
                        .{},
                    );

                    try mostrarLexicoHistorico(
                        db,
                        "Referencias lexicas almacenadas",
                        t.txt(4),
                        revision,
                    );

                    try mostrarReglasHistoricas(
                        db,
                        "Referencias gramaticales almacenadas",
                        t.txt(5),
                        revision,
                    );
                }
            }

            if (salidas == 0) {
                u.print(
                    "  Sin traducciones registradas.\n",
                    .{},
                );
            }
        }

        if (q.txt(5).len > 0) {
            u.print(
                "\n  Motivo: {s}\n",
                .{q.txt(5)},
            );
        }

        if (try db.transmisionAutorizada(id)) {
            u.print(
                "  Estado de transmision: autorizada por el sistema\n",
                .{},
            );
        } else {
            u.print(
                "  Estado de transmision: no autorizada\n",
                .{},
            );

            if (u.eq(q.txt(4), "traducida")) {
                u.print(
                    "  Advertencia: registro historico inconsistente. " ++
                        "No contiene ambas traducciones completas " ++
                        "y aprobadas.\n",
                    .{},
                );
            }
        }
    }

    if (cantidad == 0) {
        u.print(
            "(sin preguntas registradas)\n",
            .{},
        );
    } else {
        u.print(
            "\nTotal de preguntas: {d}\n",
            .{cantidad},
        );
    }
}

fn cmdPalabraRevision(
    db: *dbm.Db,
    termino: []const u8,
    revision: i64,
) !bool {
    if (!try db.existeRevision(revision)) {
        u.print(
            "La revision #{d} no existe.\n",
            .{revision},
        );

        return false;
    }

    const es = norm.plano(termino);

    var q = try db.prep(
        "SELECT id,clase,es,sentido,kethari,ozh," ++
            "revision_desde,revision_hasta " ++
            "FROM lexico " ++
            "WHERE (es=? OR kethari=? OR ozh=?) " ++
            "AND revision_desde<=? " ++
            "AND (revision_hasta IS NULL " ++
            "OR revision_hasta>?) " ++
            "ORDER BY es,sentido,id",
    );
    defer q.done();

    try q.bind(.{
        es,
        termino,
        termino,
        revision,
        revision,
    });

    u.print(
        "Significado de '{s}' en la revision #{d}:\n",
        .{ termino, revision },
    );

    var cantidad: usize = 0;

    while (try q.step()) {
        cantidad += 1;

        u.print(
            "  Entrada #{d}: {s} ({s})\n",
            .{ q.int(0), q.txt(2), q.txt(1) },
        );

        if (q.txt(3).len > 0) {
            u.print(
                "    Sentido: {s}\n",
                .{q.txt(3)},
            );
        }

        u.print(
            "    Kethari: {s}\n",
            .{
                if (q.txt(4).len == 0)
                    "(sin equivalente conocido)"
                else
                    q.txt(4),
            },
        );

        u.print(
            "    Ozh: {s}\n",
            .{
                if (q.txt(5).len == 0)
                    "(sin equivalente conocido)"
                else
                    q.txt(5),
            },
        );

        u.print(
            "    Desde revision #{d}\n",
            .{q.int(6)},
        );

        u.print(
            "    Version vigente en la revision consultada #{d}\n",
            .{revision},
        );
    }

    if (cantidad == 0) {
        u.print(
            "  Sin entradas lexicas conocidas " ++
                "en esta revision.\n",
            .{},
        );
    }

    return true;
}

fn cmdPalabra(
    db: *dbm.Db,
    termino: []const u8,
    fecha: []const u8,
) !void {
    const es = norm.plano(termino);
    const f = fecha;
    var q = try db.prep(
        \\SELECT clase,es,sentido,kethari,ozh,desde,hasta FROM lexico
        \\WHERE (es=? OR kethari=? OR ozh=?) AND (?='' OR (desde<=? AND (hasta IS NULL OR hasta>?)))
        \\ORDER BY es,sentido,desde
    );
    try q.bind(.{ es, termino, termino, f, f, f });
    var n: u32 = 0;
    if (f.len > 0) u.print("Significado de '{s}' en {s}:\n", .{ termino, fecha });
    while (try q.step()) {
        n += 1;
        const h = if (q.isNull(6)) "vigente" else u.fmt("hasta {s}", .{q.txt(6)});
        u.print("  [{s}] español: {s}{s}  kethari: {s}  ozh: {s}   (desde {s}, {s})\n", .{
            q.txt(0), q.txt(1), if (q.txt(2).len > 0) u.fmt(" ({s})", .{q.txt(2)}) else "", q.txt(3), q.txt(4), q.txt(5), h,
        });
    }
    q.done();
    if (n == 0) u.print("  el sistema no tiene registrada la palabra '{s}'\n", .{termino});
}

/// Muestra las correcciones registradas sin depender
/// de la existencia de versiones lexicas intermedias.
fn mostrarCorreccionesLexicas(
    db: *dbm.Db,
    termino: []const u8,
    revision: ?i64,
) !void {
    var q = try db.prep(
        \\SELECT c.lengua,
        \\       c.palabra,
        \\       c.anterior,
        \\       c.nuevo,
        \\       c.revision_id,
        \\       c.origen,
        \\       c.linea,
        \\       r.fecha
        \\FROM correcciones_lexicas c
        \\JOIN revisiones r ON r.id=c.revision_id
        \\WHERE (
        \\    c.palabra=?1
        \\    OR c.anterior=?2
        \\    OR c.nuevo=?2
        \\)
        \\AND (?3 IS NULL OR c.revision_id<=?3)
        \\ORDER BY c.revision_id,c.linea,c.rowid
    );

    defer q.done();

    try q.bind(.{
        termino,
        norm.plano(termino),
        revision,
    });

    var cantidad: usize = 0;

    while (try q.step()) {
        if (cantidad == 0) {
            u.print(
                "\nCorrecciones lexicas registradas:\n",
                .{},
            );
        }

        cantidad += 1;

        u.print(
            "\n  Correccion {d}\n" ++
                "    Lengua: {s}\n" ++
                "    Palabra: {s}\n" ++
                "    Significado anterior: {s}\n" ++
                "    Significado nuevo: {s}\n" ++
                "    Revision: #{d}\n" ++
                "    Fecha UTC: {s}\n",
            .{
                cantidad,
                q.txt(0),
                q.txt(1),
                q.txt(2),
                q.txt(3),
                q.int(4),
                q.txt(7),
            },
        );

        u.print(
            "    Origen: {s}\n",
            .{
                if (q.txt(5).len > 0)
                    q.txt(5)
                else
                    "(no disponible)",
            },
        );

        if (!q.isNull(6)) {
            u.print(
                "    Linea de origen: {d}\n",
                .{q.int(6)},
            );
        } else {
            u.print(
                "    Linea de origen: no verificable\n",
                .{},
            );
        }
    }

    if (cantidad > 0) {
        u.print(
            "\nTotal de correcciones: {d}\n",
            .{cantidad},
        );
    }
}

/// Consulta la procedencia de las entradas lexicas.
///
/// Solo muestra evidencias vinculadas mediante
/// identificadores de entradas del lexico.
fn cmdEvidencias(
    db: *dbm.Db,
    termino: []const u8,
    revision: ?i64,
    solo_vigentes: bool,
) !void {
    const es = norm.plano(termino);

    var q = try db.prep(
        \\SELECT e.id,
        \\       e.lexico_id,
        \\       e.lengua,
        \\       e.tipo,
        \\       e.certeza,
        \\       e.palabra,
        \\       e.significado,
        \\       e.revision_id,
        \\       e.origen,
        \\       e.linea,
        \\       e.detalle,
        \\       s.id,
        \\       s.dia,
        \\       s.transcripcion,
        \\       s.salida,
        \\       r.fecha,
        \\       l.revision_desde,
        \\       l.revision_hasta,
        \\       l.sentido,
        \\       l.hasta
        \\FROM evidencias_lexicas e
        \\JOIN lexico l ON l.id=e.lexico_id
        \\LEFT JOIN senales s ON s.id=e.senal_id
        \\LEFT JOIN revisiones r ON r.id=e.revision_id
        \\WHERE (l.es=?1 OR l.kethari=?2 OR l.ozh=?2)
        \\AND (?3 IS NULL OR e.revision_id<=?3)
        \\AND (
        \\    ?4=0
        \\    OR (
        \\        ?3 IS NULL
        \\        AND l.hasta IS NULL
        \\    )
        \\    OR (
        \\        ?3 IS NOT NULL
        \\        AND l.revision_desde<=?3
        \\        AND (
        \\            l.revision_hasta IS NULL
        \\            OR l.revision_hasta>?3
        \\        )
        \\    )
        \\)
        \\ORDER BY e.revision_id,e.lexico_id,e.id
    );

    defer q.done();

    try q.bind(.{
        es,
        termino,
        revision,
        @as(i64, if (solo_vigentes) 1 else 0),
    });

    u.print(
        "\nEvidencias lexicas de '{s}':\n",
        .{termino},
    );

    if (revision) |id| {
        u.print(
            "  Limite de conocimiento: revision #{d}\n",
            .{id},
        );
    } else {
        u.print(
            "  Consulta sin limite de revision.\n",
            .{},
        );
    }

    var cantidad: usize = 0;

    while (try q.step()) {
        cantidad += 1;

        u.print(
            "\n  Evidencia #{d} - Entrada lexica #{d}\n",
            .{ q.int(0), q.int(1) },
        );

        u.print(
            "    Lengua: {s}\n" ++
                "    Tipo: {s}\n" ++
                "    Certeza: {s}\n" ++
                "    Palabra: {s}\n" ++
                "    Significado: {s}\n",
            .{
                q.txt(2),
                q.txt(3),
                q.txt(4),
                q.txt(5),
                q.txt(6),
            },
        );

        if (q.txt(18).len > 0) {
            u.print(
                "    Sentido: {s}\n",
                .{q.txt(18)},
            );
        }

        if (q.isNull(7)) {
            u.print(
                "    Revision de evidencia: no verificable\n",
                .{},
            );
        } else {
            u.print(
                "    Revision de evidencia: #{d}\n",
                .{q.int(7)},
            );

            u.print(
                "    Fecha UTC: {s}\n",
                .{q.txt(15)},
            );
        }

        if (q.isNull(16)) {
            u.print(
                "    Inicio de vigencia: no verificable\n",
                .{},
            );
        } else {
            u.print(
                "    Inicio de vigencia: revision #{d}\n",
                .{q.int(16)},
            );
        }

        if (revision) |limite| {
            if (!q.isNull(17) and
                q.int(17) <= limite)
            {
                u.print(
                    "    Fin de vigencia: revision #{d}\n",
                    .{q.int(17)},
                );
            } else if (!q.isNull(16)) {
                u.print(
                    "    Vigente en la revision consultada\n",
                    .{},
                );
            }
        } else if (!q.isNull(17)) {
            u.print(
                "    Fin de vigencia: revision #{d}\n",
                .{q.int(17)},
            );
        } else if (q.isNull(19)) {
            u.print(
                "    Estado: vigente actualmente\n",
                .{},
            );
        } else {
            u.print(
                "    Estado: historico\n",
                .{},
            );
        }

        u.print(
            "    Origen: {s}\n",
            .{
                if (q.txt(8).len > 0)
                    q.txt(8)
                else
                    "(no disponible)",
            },
        );

        if (!q.isNull(9)) {
            u.print(
                "    Linea de origen: {d}\n",
                .{q.int(9)},
            );
        }

        if (q.txt(10).len > 0) {
            u.print(
                "    Detalle: {s}\n",
                .{q.txt(10)},
            );
        }

        if (!q.isNull(11)) {
            u.print(
                "    Senal #{d}, dia {d}\n",
                .{ q.int(11), q.int(12) },
            );

            u.print(
                "    Transcripcion: {s}\n",
                .{q.txt(13)},
            );

            u.print(
                "    Interpretacion registrada: {s}\n",
                .{q.txt(14)},
            );
        }
    }

    if (cantidad == 0) {
        u.print(
            "  Sin evidencias lexicas registradas " ++
                "para esta consulta.\n",
            .{},
        );
    }

    u.print(
        "\nTotal de evidencias: {d}\n",
        .{cantidad},
    );
    try mostrarCorreccionesLexicas(
        db,
        termino,
        revision,
    );
}

/// Recupera la ultima revision disponible
/// hasta el limite temporal solicitado.
fn revisionHastaFecha(
    db: *dbm.Db,
    fecha: []const u8,
) !?i64 {
    var q = try db.prep(
        "SELECT id FROM revisiones " ++
            "WHERE fecha<=? " ++
            "ORDER BY fecha DESC,id DESC LIMIT 1",
    );

    defer q.done();

    try q.bind(.{fecha});

    if (try q.step()) {
        return q.int(0);
    }

    return null;
}
