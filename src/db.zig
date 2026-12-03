//! Envoltorio mínimo de SQLite (motor local permitido por el enunciado, §5.1).
const std = @import("std");
const u = @import("util.zig");
const c = @cImport({
    @cInclude("sqlite3.h");
});

pub const Db = struct {
    h: *c.sqlite3,

    pub fn open(path: []const u8) !Db {
        const p = try u.alloc().dupeZ(u8, path);
        var h: ?*c.sqlite3 = null;
        if (c.sqlite3_open(p.ptr, &h) != c.SQLITE_OK) return error.NoSePudoAbrirBD;
        return .{ .h = h.? };
    }

    pub fn close(self: *Db) void {
        _ = c.sqlite3_close(self.h);
    }

    pub fn exec(self: *Db, sql: []const u8) !void {
        const z = try u.alloc().dupeZ(u8, sql);
        var err: [*c]u8 = null;
        if (c.sqlite3_exec(self.h, z.ptr, null, null, &err) != c.SQLITE_OK) {
            u.print("error SQL: {s}\n", .{std.mem.span(err)});
            return error.Sql;
        }
    }

    pub fn prep(self: *Db, sql: []const u8) !Stmt {
        const z = try u.alloc().dupeZ(u8, sql);
        var s: ?*c.sqlite3_stmt = null;
        if (c.sqlite3_prepare_v2(self.h, z.ptr, -1, &s, null) != c.SQLITE_OK) {
            u.print("error SQL: {s}\n", .{std.mem.span(c.sqlite3_errmsg(self.h))});
            return error.Sql;
        }
        return .{ .s = s.? };
    }

    /// Ejecuta una sentencia sin resultados con parámetros.
    pub fn run(self: *Db, sql: []const u8, args: anytype) !void {
        var st = try self.prep(sql);
        defer st.done();
        try st.bind(args);
        while (try st.step()) {}
    }

    pub fn changes(self: *Db) i64 {
        return c.sqlite3_changes(self.h);
    }

    pub fn lastId(self: *Db) i64 {
        return c.sqlite3_last_insert_rowid(self.h);
    }

    /// Indica si SQLite se encuentra fuera de una transaccion.
    pub fn enAutocommit(self: *Db) bool {
        return c.sqlite3_get_autocommit(self.h) != 0;
    }

    /// Revierte una transaccion activa.
    /// Si SQLite ya la revirtio, no realiza operaciones adicionales.
    pub fn revertirTransaccion(self: *Db) !void {
        if (self.enAutocommit()) {
            return;
        }

        try self.exec("ROLLBACK");

        if (!self.enAutocommit()) {
            return error.TransaccionActiva;
        }
    }

    /// Recupera preguntas cuyo procesamiento fue interrumpido.
    /// Debe ejecutarse sin otras instancias traduciendo
    /// sobre la misma base de datos.
    pub fn recuperarProcesamientos(self: *Db) !i64 {
        if (!self.enAutocommit()) {
            return error.TransaccionActiva;
        }

        try self.exec("BEGIN IMMEDIATE");

        errdefer {
            self.revertirTransaccion() catch |causa| {
                std.debug.print(
                    "No se pudo revertir la recuperacion: {s}\n",
                    .{@errorName(causa)},
                );
            };
        }

        // Eliminar traducciones incompletas asociadas
        // exclusivamente a preguntas pendientes.
        try self.exec(
            "DELETE FROM traducciones " ++
                "WHERE pregunta_id IN (" ++
                "SELECT id FROM preguntas " ++
                "WHERE estado='procesando')",
        );

        // Eliminar correcciones incompletas.
        try self.exec(
            "DELETE FROM correcciones " ++
                "WHERE pregunta_id IN (" ++
                "SELECT id FROM preguntas " ++
                "WHERE estado='procesando')",
        );

        // Conservar la pregunta original, fecha y revision.
        try self.run(
            "UPDATE preguntas SET " ++
                "estado='error', " ++
                "motivo=?, " ++
                "normalizado='', " ++
                "corregido='', " ++
                "arbol='' " ++
                "WHERE estado='procesando'",
            .{
                "Procesamiento interrumpido. " ++
                    "No se completo la traduccion ni se " ++
                    "autorizo su transmision.",
            },
        );

        const recuperadas = self.changes();

        try self.exec("COMMIT");

        return recuperadas;
    }

    /// Comprueba si una pregunta tiene ambas traducciones
    /// completas y aprobadas para autorizar su transmision.
    pub fn transmisionAutorizada(
        self: *Db,
        pregunta_id: i64,
    ) !bool {
        var q = try self.prep(
            "SELECT COUNT(*) FROM preguntas p " ++
                "WHERE p.id=? " ++
                "AND p.estado='traducida' " ++
                "AND (SELECT COUNT(*) FROM traducciones t " ++
                "WHERE t.pregunta_id=p.id)=2 " ++
                "AND (SELECT COUNT(*) FROM traducciones t " ++
                "WHERE t.pregunta_id=p.id " ++
                "AND t.lengua IN ('kethari','ozh') " ++
                "AND t.valida=1 " ++
                "AND length(trim(t.texto))>0 " ++
                "AND (t.trazabilidad_version=0 OR " ++
                "(t.trazabilidad_version=1 AND " ++
                "t.validacion_ejecutada=1)))=2 " ++
                "AND (SELECT COUNT(DISTINCT t.lengua) " ++
                "FROM traducciones t " ++
                "WHERE t.pregunta_id=p.id)=2",
        );

        defer q.done();

        try q.bind(.{pregunta_id});

        if (!try q.step()) {
            return false;
        }

        return q.int(0) == 1;
    }

    /// Obtiene el identificador de la última revisión registrada.
    /// Una base sin revisiones devuelve null.
    pub fn revisionActual(self: *Db) !?i64 {
        var st = try self.prep(
            "SELECT MAX(id) FROM revisiones",
        );
        defer st.done();

        if (!try st.step()) return null;
        if (st.isNull(0)) return null;

        return st.int(0);
    }

    /// Registra una revisión dentro de la transacción del llamador.
    pub fn crearRevision(
        self: *Db,
        origen: []const u8,
        tipo: []const u8,
    ) !i64 {
        try self.run(
            "INSERT INTO revisiones(origen,tipo) VALUES(?,?)",
            .{ origen, tipo },
        );

        return self.lastId();
    }

    /// Comprueba si existe una revisión determinada.
    pub fn existeRevision(
        self: *Db,
        revision: i64,
    ) !bool {
        var st = try self.prep(
            "SELECT 1 FROM revisiones WHERE id=?",
        );
        defer st.done();

        try st.bind(.{revision});

        return try st.step();
    }

    /// Recupera la fecha de registro de una revisión.
    pub fn fechaRevision(
        self: *Db,
        revision: i64,
    ) !?[]const u8 {
        var st = try self.prep(
            "SELECT fecha FROM revisiones WHERE id=?",
        );
        defer st.done();

        try st.bind(.{revision});

        if (!try st.step()) return null;

        return st.txt(0);
    }
    /// Comprueba si una tabla contiene una columna determinada.
    pub fn existeColumna(
        self: *Db,
        tabla: []const u8,
        columna: []const u8,
    ) !bool {
        var st = try self.prep(
            "SELECT 1 FROM pragma_table_info(?) WHERE name=?",
        );
        defer st.done();

        try st.bind(.{ tabla, columna });

        return try st.step();
    }
    /// Determina si existe conocimiento lingüístico almacenado.
    pub fn tieneConocimiento(self: *Db) !bool {
        var st = try self.prep(
            "SELECT " ++
                "EXISTS(SELECT 1 FROM lexico) OR " ++
                "EXISTS(SELECT 1 FROM reglas) OR " ++
                "EXISTS(SELECT 1 FROM es_funcional) OR " ++
                "EXISTS(SELECT 1 FROM morfologia) OR " ++
                "EXISTS(SELECT 1 FROM plural_es) OR " ++
                "EXISTS(SELECT 1 FROM numeros)",
        );
        defer st.done();

        if (!try st.step()) return false;

        return st.int(0) != 0;
    }
    /// Conserva el estado completo del conocimiento auxiliar.
    /// Debe ejecutarse dentro de la transacción del llamador.
    pub fn guardarInstantanea(
        self: *Db,
        revision: i64,
    ) !void {
        if (!try self.existeRevision(revision)) {
            return error.RevisionNoDisponible;
        }

        // Equivalencias numéricas.
        try self.run(
            "INSERT INTO numeros_revision(" ++
                "revision_id,lengua,valor,palabra) " ++
                "SELECT ?,lengua,valor,palabra " ++
                "FROM numeros",
            .{revision},
        );

        // Palabras funcionales.
        try self.run(
            "INSERT INTO funcional_revision(" ++
                "revision_id,palabra,categoria,valor) " ++
                "SELECT ?,palabra,categoria,valor " ++
                "FROM es_funcional",
            .{revision},
        );

        // Conocimiento morfológico.
        try self.run(
            "INSERT INTO morfologia_revision(" ++
                "revision_id,tipo,forma,lema,tiempo," ++
                "persona,numero,acento) " ++
                "SELECT ?,tipo,forma,lema,tiempo," ++
                "persona,numero,acento FROM morfologia",
            .{revision},
        );

        // Reglas de plural, conservando su orden.
        try self.run(
            "INSERT INTO plural_revision(" ++
                "revision_id,fin,quita,anade,orden) " ++
                "SELECT ?,fin,quita,anade,orden " ++
                "FROM plural_es",
            .{revision},
        );

        // Registrar que la instantánea está completa.
        try self.run(
            "INSERT INTO instantaneas(revision_id) VALUES(?)",
            .{revision},
        );
    }
    /// Comprueba si una revisión tiene instantánea completa.
    pub fn existeInstantanea(
        self: *Db,
        revision: i64,
    ) !bool {
        var st = try self.prep(
            "SELECT 1 FROM instantaneas " ++
                "WHERE revision_id=?",
        );
        defer st.done();

        try st.bind(.{revision});

        return try st.step();
    }
    /// Actualiza el esquema temporal conservando los datos existentes.
    /// Debe ejecutarse después de crear el esquema base.
    pub fn migrarVersionamiento(self: *Db) !void {
        try self.exec("BEGIN IMMEDIATE");
        errdefer self.exec("ROLLBACK") catch {};

        // Incorporar las columnas ausentes en bases anteriores.
        if (!try self.existeColumna(
            "lexico",
            "revision_desde",
        )) {
            try self.exec(
                "ALTER TABLE lexico " ++
                    "ADD COLUMN revision_desde " ++
                    "INTEGER REFERENCES revisiones(id)",
            );
        }

        if (!try self.existeColumna(
            "lexico",
            "revision_hasta",
        )) {
            try self.exec(
                "ALTER TABLE lexico " ++
                    "ADD COLUMN revision_hasta " ++
                    "INTEGER REFERENCES revisiones(id)",
            );
        }

        if (!try self.existeColumna(
            "reglas",
            "revision_desde",
        )) {
            try self.exec(
                "ALTER TABLE reglas " ++
                    "ADD COLUMN revision_desde " ++
                    "INTEGER REFERENCES revisiones(id)",
            );
        }

        if (!try self.existeColumna(
            "reglas",
            "revision_hasta",
        )) {
            try self.exec(
                "ALTER TABLE reglas " ++
                    "ADD COLUMN revision_hasta " ++
                    "INTEGER REFERENCES revisiones(id)",
            );
        }

        if (!try self.existeColumna(
            "preguntas",
            "revision_id",
        )) {
            try self.exec(
                "ALTER TABLE preguntas " ++
                    "ADD COLUMN revision_id " ++
                    "INTEGER REFERENCES revisiones(id)",
            );
        }

        // Crear índices después de garantizar las columnas.
        try self.exec(
            "CREATE INDEX IF NOT EXISTS ix_lexico_revision " ++
                "ON lexico(revision_desde, revision_hasta)",
        );

        try self.exec(
            "CREATE INDEX IF NOT EXISTS ix_reglas_revision " ++
                "ON reglas(revision_desde, revision_hasta)",
        );

        try self.exec(
            "CREATE INDEX IF NOT EXISTS ix_preguntas_revision " ++
                "ON preguntas(revision_id)",
        );

        // Establecer una línea base para conocimiento anterior.
        if ((try self.revisionActual()) == null) {
            if (try self.tieneConocimiento()) {
                const revision = try self.crearRevision(
                    "migracion del conocimiento existente",
                    "migracion",
                );

                try self.run(
                    "UPDATE lexico SET revision_desde=? " ++
                        "WHERE hasta IS NULL " ++
                        "AND revision_desde IS NULL",
                    .{revision},
                );

                try self.run(
                    "UPDATE reglas SET revision_desde=? " ++
                        "WHERE hasta IS NULL " ++
                        "AND revision_desde IS NULL",
                    .{revision},
                );

                // Conservar el conocimiento auxiliar existente
                // en la revisión inicial de migración.
                try self.guardarInstantanea(revision);
            }
        }

        try self.exec("COMMIT");
    }
    /// Incorpora la trazabilidad detallada sin alterar
    /// las referencias historicas existentes.
    pub fn migrarTrazabilidad(self: *Db) !void {
        try self.exec("BEGIN IMMEDIATE");

        errdefer self.exec("ROLLBACK") catch {};

        const Columna = struct {
            nombre: []const u8,
            definicion: []const u8,
        };

        const columnas = [_]Columna{
            .{
                .nombre = "lexico_generacion_ids",
                .definicion = "TEXT NOT NULL DEFAULT ''",
            },
            .{
                .nombre = "reglas_generacion_ids",
                .definicion = "TEXT NOT NULL DEFAULT ''",
            },
            .{
                .nombre = "lexico_validacion_ids",
                .definicion = "TEXT NOT NULL DEFAULT ''",
            },
            .{
                .nombre = "reglas_validacion_ids",
                .definicion = "TEXT NOT NULL DEFAULT ''",
            },
            .{
                .nombre = "validacion_ejecutada",
                .definicion = "INTEGER CHECK " ++
                    "(validacion_ejecutada IN (0, 1))",
            },
            .{
                .nombre = "trazabilidad_version",
                .definicion = "INTEGER NOT NULL DEFAULT 0 CHECK " ++
                    "(trazabilidad_version IN (0, 1))",
            },
        };

        for (columnas) |columna| {
            if (!try self.existeColumna(
                "traducciones",
                columna.nombre,
            )) {
                try self.exec(
                    u.fmt(
                        "ALTER TABLE traducciones " ++
                            "ADD COLUMN {s} {s}",
                        .{
                            columna.nombre,
                            columna.definicion,
                        },
                    ),
                );
            }
        }

        try self.exec("COMMIT");
    }
    /// Incorpora el almacenamiento de evidencias lexicas
    /// sin atribuir informacion historica desconocida.
    pub fn migrarEvidencias(self: *Db) !void {
        try self.exec("BEGIN IMMEDIATE");

        errdefer self.exec("ROLLBACK") catch {};

        // Incorporar la procedencia de las correcciones
        // sin modificar los registros historicos existentes.
        if (!try self.existeColumna(
            "correcciones_lexicas",
            "origen",
        )) {
            try self.exec(
                "ALTER TABLE correcciones_lexicas " ++
                    "ADD COLUMN origen TEXT NOT NULL DEFAULT ''",
            );
        }

        if (!try self.existeColumna(
            "correcciones_lexicas",
            "linea",
        )) {
            try self.exec(
                "ALTER TABLE correcciones_lexicas " ++
                    "ADD COLUMN linea INTEGER " ++
                    "CHECK(linea IS NULL OR linea > 0)",
            );
        }

        // Las bases anteriores no registraban la revision
        // de incorporacion de cada senal.
        if (!try self.existeColumna(
            "senales",
            "revision_id",
        )) {
            try self.exec(
                "ALTER TABLE senales " ++
                    "ADD COLUMN revision_id " ++
                    "INTEGER REFERENCES revisiones(id)",
            );
        }

        try self.exec(
            "CREATE INDEX IF NOT EXISTS " ++
                "ix_senales_revision " ++
                "ON senales(revision_id)",
        );

        // Recuperar la procedencia disponible de las
        // entradas Kethari anteriores a AXF-06.
        try self.exec(
            \\INSERT INTO evidencias_lexicas(
            \\    lexico_id,
            \\    senal_id,
            \\    revision_id,
            \\    lengua,
            \\    tipo,
            \\    certeza,
            \\    palabra,
            \\    significado,
            \\    origen,
            \\    linea,
            \\    detalle
            \\)
            \\SELECT
            \\    l.id,
            \\    NULL,
            \\    NULL,
            \\    'kethari',
            \\    'legado',
            \\    'no_verificada',
            \\    l.kethari,
            \\    l.es,
            \\    l.origen,
            \\    NULL,
            \\    'Procedencia recuperada de una entrada anterior. '
            \\    || 'No se conoce la evidencia linguistica original.'
            \\FROM lexico l
            \\WHERE length(l.kethari) > 0
            \\AND length(l.es) > 0
            \\AND NOT EXISTS (
            \\    SELECT 1
            \\    FROM evidencias_lexicas e
            \\    WHERE e.lexico_id = l.id
            \\    AND e.lengua = 'kethari'
            \\)
        );

        // Recuperar la procedencia disponible de las
        // entradas Ozh anteriores a AXF-06.
        try self.exec(
            \\INSERT INTO evidencias_lexicas(
            \\    lexico_id,
            \\    senal_id,
            \\    revision_id,
            \\    lengua,
            \\    tipo,
            \\    certeza,
            \\    palabra,
            \\    significado,
            \\    origen,
            \\    linea,
            \\    detalle
            \\)
            \\SELECT
            \\    l.id,
            \\    NULL,
            \\    NULL,
            \\    'ozh',
            \\    'legado',
            \\    'no_verificada',
            \\    l.ozh,
            \\    l.es,
            \\    l.origen,
            \\    NULL,
            \\    'Procedencia recuperada de una entrada anterior. '
            \\    || 'No se conoce la evidencia linguistica original.'
            \\FROM lexico l
            \\WHERE length(l.ozh) > 0
            \\AND length(l.es) > 0
            \\AND NOT EXISTS (
            \\    SELECT 1
            \\    FROM evidencias_lexicas e
            \\    WHERE e.lexico_id = l.id
            \\    AND e.lengua = 'ozh'
            \\)
        );

        try self.exec("COMMIT");
    }

    /// Inicializa el esquema y aplica las migraciones.
    pub fn inicializar(self: *Db) !void {
        try self.exec(@embedFile("esquema.sql"));

        try self.migrarVersionamiento();

        try self.migrarTrazabilidad();

        try self.migrarEvidencias();
    }
};

pub const Stmt = struct {
    s: *c.sqlite3_stmt,

    fn bindOne(self: *Stmt, idx: c_int, a: anytype) void {
        const T = @TypeOf(a);
        switch (@typeInfo(T)) {
            .int, .comptime_int => _ = c.sqlite3_bind_int64(self.s, idx, @as(i64, @intCast(a))),
            .null => _ = c.sqlite3_bind_null(self.s, idx),
            .optional => {
                if (a) |v| self.bindOne(idx, v) else _ = c.sqlite3_bind_null(self.s, idx);
            },
            else => {
                const sl: []const u8 = a;
                // SQLITE_STATIC (null): las cadenas viven en el arena hasta el fin del programa.
                _ = c.sqlite3_bind_text(self.s, idx, sl.ptr, @as(c_int, @intCast(sl.len)), null);
            },
        }
    }

    pub fn bind(self: *Stmt, args: anytype) !void {
        inline for (args, 0..) |a, i| self.bindOne(@as(c_int, @intCast(i + 1)), a);
    }

    pub fn step(self: *Stmt) !bool {
        const r = c.sqlite3_step(self.s);
        if (r == c.SQLITE_ROW) return true;
        if (r == c.SQLITE_DONE) return false;
        return error.Sql;
    }

    pub fn txt(self: *Stmt, i: c_int) []const u8 {
        const p = c.sqlite3_column_text(self.s, i);
        if (p == null) return "";
        const n: usize = @intCast(c.sqlite3_column_bytes(self.s, i));
        return u.dup(p[0..n]);
    }

    pub fn int(self: *Stmt, i: c_int) i64 {
        return c.sqlite3_column_int64(self.s, i);
    }

    pub fn isNull(self: *Stmt, i: c_int) bool {
        return c.sqlite3_column_type(self.s, i) == c.SQLITE_NULL;
    }

    pub fn done(self: *Stmt) void {
        _ = c.sqlite3_finalize(self.s);
    }
};
