//! Contexto: todo el conocimiento lingüístico vigente, leído de la base de datos.
//! Aquí no hay ni una palabra de Kethari, de Ozh ni una regla del manual escrita en el código.
const std = @import("std");
const u = @import("util.zig");
const dbm = @import("db.zig");

pub const Lex = struct {
    id: i64,
    clase: []const u8,
    es: []const u8,
    sentido: []const u8,
    keth: []const u8,
    ozh: []const u8,
};

pub const Morfo = struct {
    irregular: bool,
    forma: []const u8,
    lema: []const u8,
    tiempo: []const u8,
    persona: u8,
    plural: bool,
    acento: bool,
};

pub const Fun = struct { palabra: []const u8, cat: []const u8, valor: []const u8 };
pub const Plural = struct { fin: []const u8, quita: []const u8, anade: []const u8 };
pub const Num = struct { lengua: []const u8, valor: u32, palabra: []const u8 };

pub const Ctx = struct {
    /// Revisión del conocimiento utilizado por este contexto.
    revision: ?i64 = null,
    lex: []Lex,
    reglas: std.StringHashMap([]const u8),
    reglas_ids: []i64,

    /// Identificador historico asociado a cada clave.
    reglas_por_clave: std.StringHashMap(i64),
    morfo: []Morfo,
    fun: []Fun,
    plural: []Plural,
    nums: []Num,
    /// ids de léxico y de reglas realmente usados en la traducción en curso (para el historial)
    usados: u.List(i64) = .{},
    usadas_reglas: u.List(i64) = .{},
    /// Registro activo de referencias lexicas.
    registro_lexico: ?*u.List(i64) = null,

    /// Registro activo de consultas a reglas.
    /// Es null cuando no se esta registrando una traduccion.
    registro_reglas: ?*u.List(i64) = null,

    /// Carga el conocimiento vigente.
    pub fn cargar(db: *dbm.Db) !*Ctx {
        try db.exec("BEGIN");
        errdefer db.exec("ROLLBACK") catch {};

        const revision = try db.revisionActual();

        const cx = try cargarInterno(
            db,
            revision,
            false,
        );

        try db.exec("COMMIT");

        return cx;
    }

    /// Reconstruye el conocimiento de una revisión específica.
    pub fn cargarRevision(
        db: *dbm.Db,
        revision: i64,
    ) !*Ctx {
        try db.exec("BEGIN");
        errdefer db.exec("ROLLBACK") catch {};

        if (!try db.existeRevision(revision)) {
            return error.RevisionNoDisponible;
        }

        if (!try db.existeInstantanea(revision)) {
            return error.InstantaneaNoDisponible;
        }

        const cx = try cargarInterno(
            db,
            revision,
            true,
        );

        try db.exec("COMMIT");

        return cx;
    }

    /// Construye el contexto vigente dentro de una
    /// transaccion administrada por el llamador.
    ///
    /// No abre ni confirma una transaccion propia.
    pub fn cargarEnTransaccion(
        db: *dbm.Db,
    ) !*Ctx {
        const revision = try db.revisionActual();

        return cargarInterno(
            db,
            revision,
            false,
        );
    }

    /// Construye el contexto vigente o histórico.
    fn cargarInterno(
        db: *dbm.Db,
        revision: ?i64,
        historico: bool,
    ) !*Ctx {
        const a = u.alloc();

        const cx = try a.create(Ctx);

        cx.* = .{
            .revision = revision,
            .lex = &.{},
            .reglas = std.StringHashMap([]const u8).init(a),
            .reglas_ids = &.{},
            .reglas_por_clave = std.StringHashMap(i64).init(a),
            .morfo = &.{},
            .fun = &.{},
            .plural = &.{},
            .nums = &.{},
        };

        // ---------- Léxico ----------

        var l: u.List(Lex) = .{};

        {
            var st = try db.prep(
                if (historico)
                    "SELECT id,clase,es,sentido,kethari,ozh " ++
                        "FROM lexico WHERE revision_desde<=? " ++
                        "AND (revision_hasta IS NULL " ++
                        "OR revision_hasta>?) ORDER BY id"
                else
                    "SELECT id,clase,es,sentido,kethari,ozh " ++
                        "FROM lexico WHERE hasta IS NULL " ++
                        "ORDER BY id",
            );
            defer st.done();

            if (historico) {
                try st.bind(.{ revision.?, revision.? });
            }

            while (try st.step()) {
                l.add(.{
                    .id = st.int(0),
                    .clase = st.txt(1),
                    .es = st.txt(2),
                    .sentido = st.txt(3),
                    .keth = st.txt(4),
                    .ozh = st.txt(5),
                });
            }
        }

        cx.lex = l.slice();

        // ---------- Reglas ----------

        var ids: u.List(i64) = .{};

        {
            var st = try db.prep(
                if (historico)
                    "SELECT id,lengua,clave,valor FROM reglas " ++
                        "WHERE revision_desde<=? " ++
                        "AND (revision_hasta IS NULL " ++
                        "OR revision_hasta>?) ORDER BY id"
                else
                    "SELECT id,lengua,clave,valor FROM reglas " ++
                        "WHERE hasta IS NULL ORDER BY id",
            );
            defer st.done();

            if (historico) {
                try st.bind(.{ revision.?, revision.? });
            }

            while (try st.step()) {
                const id = st.int(0);

                const clave = u.fmt(
                    "{s}.{s}",
                    .{
                        st.txt(1),
                        st.txt(2),
                    },
                );

                const valor = st.txt(3);

                try cx.reglas.put(
                    clave,
                    valor,
                );

                try cx.reglas_por_clave.put(
                    clave,
                    id,
                );

                ids.add(id);
            }
        }

        cx.reglas_ids = ids.slice();

        // ---------- Morfología ----------

        var m: u.List(Morfo) = .{};

        {
            var st = try db.prep(
                if (historico)
                    "SELECT tipo,forma,lema,tiempo,persona," ++
                        "numero,acento FROM morfologia_revision " ++
                        "WHERE revision_id=? ORDER BY rowid"
                else
                    "SELECT tipo,forma,lema,tiempo,persona," ++
                        "numero,acento FROM morfologia " ++
                        "ORDER BY rowid",
            );
            defer st.done();

            if (historico) {
                try st.bind(.{revision.?});
            }

            while (try st.step()) {
                m.add(.{
                    .irregular = u.eq(st.txt(0), "irr"),
                    .forma = st.txt(1),
                    .lema = st.txt(2),
                    .tiempo = st.txt(3),
                    .persona = @intCast(st.int(4)),
                    .plural = u.eq(st.txt(5), "p"),
                    .acento = st.int(6) == 1,
                });
            }
        }

        cx.morfo = m.slice();

        // ---------- Palabras funcionales ----------

        var f: u.List(Fun) = .{};

        {
            var st = try db.prep(
                if (historico)
                    "SELECT palabra,categoria,valor " ++
                        "FROM funcional_revision " ++
                        "WHERE revision_id=? ORDER BY rowid"
                else
                    "SELECT palabra,categoria,valor " ++
                        "FROM es_funcional ORDER BY rowid",
            );
            defer st.done();

            if (historico) {
                try st.bind(.{revision.?});
            }

            while (try st.step()) {
                f.add(.{
                    .palabra = st.txt(0),
                    .cat = st.txt(1),
                    .valor = st.txt(2),
                });
            }
        }

        cx.fun = f.slice();

        // ---------- Reglas de plural ----------

        var p: u.List(Plural) = .{};

        {
            var st = try db.prep(
                if (historico)
                    "SELECT fin,quita,anade FROM plural_revision " ++
                        "WHERE revision_id=? ORDER BY orden"
                else
                    "SELECT fin,quita,anade FROM plural_es " ++
                        "ORDER BY orden",
            );
            defer st.done();

            if (historico) {
                try st.bind(.{revision.?});
            }

            while (try st.step()) {
                p.add(.{
                    .fin = st.txt(0),
                    .quita = st.txt(1),
                    .anade = st.txt(2),
                });
            }
        }

        cx.plural = p.slice();

        // ---------- Números ----------

        var n: u.List(Num) = .{};

        {
            var st = try db.prep(
                if (historico)
                    "SELECT lengua,valor,palabra " ++
                        "FROM numeros_revision " ++
                        "WHERE revision_id=? ORDER BY rowid"
                else
                    "SELECT lengua,valor,palabra " ++
                        "FROM numeros ORDER BY rowid",
            );
            defer st.done();

            if (historico) {
                try st.bind(.{revision.?});
            }

            while (try st.step()) {
                n.add(.{
                    .lengua = st.txt(0),
                    .valor = @intCast(st.int(1)),
                    .palabra = st.txt(2),
                });
            }
        }

        cx.nums = n.slice();

        return cx;
    }

    // ---------- reglas ----------
    /// Inicia un registro independiente de consultas.
    pub fn iniciarRegistroReglas(self: *Ctx) void {
        self.usadas_reglas = .{};
        self.registro_reglas = &self.usadas_reglas;
    }

    /// Desactiva el registro de consultas.
    pub fn finalizarRegistroReglas(self: *Ctx) void {
        self.registro_reglas = null;
    }

    /// Registra un identificador sin duplicarlo.
    fn registrarRegla(
        self: *const Ctx,
        id: i64,
    ) void {
        const registro = self.registro_reglas orelse return;

        for (registro.slice()) |existente| {
            if (existente == id) return;
        }

        registro.add(id);
    }
    pub fn regla(
        self: *const Ctx,
        lengua: []const u8,
        clave: []const u8,
    ) ?[]const u8 {
        const clave_completa = u.fmt(
            "{s}.{s}",
            .{
                lengua,
                clave,
            },
        );

        const valor = self.reglas.get(
            clave_completa,
        ) orelse return null;

        if (self.registro_reglas != null) {
            if (self.reglas_por_clave.get(
                clave_completa,
            )) |id| {
                self.registrarRegla(id);
            }
        }

        return valor;
    }

    pub fn reglaOr(self: *const Ctx, lengua: []const u8, clave: []const u8, def: []const u8) []const u8 {
        return self.regla(lengua, clave) orelse def;
    }

    /// Obtiene una regla numérica sin utilizar valores predeterminados.
    pub fn reglaIntEstricta(
        self: *const Ctx,
        lengua: []const u8,
        clave: []const u8,
    ) ?u32 {
        const valor = self.regla(lengua, clave) orelse return null;

        if (valor.len == 0) return null;

        for (valor) |c| {
            if (!std.ascii.isDigit(c)) return null;
        }

        return std.fmt.parseInt(u32, valor, 10) catch null;
    }

    /// Obtiene el límite numérico vigente del conocimiento externo.
    pub fn numeroMaximo(self: *const Ctx) ?u32 {
        return self.reglaIntEstricta("es", "numero.maximo");
    }

    /// Obtiene la base numérica vigente de una lengua alienígena.
    pub fn baseNumerica(
        self: *const Ctx,
        lengua: []const u8,
    ) ?u32 {
        const base = self.reglaIntEstricta(
            lengua,
            "numero.base",
        ) orelse return null;

        if (base < 2) return null;

        return base;
    }

    /// Obtiene una posición gramatical sin asumir valores predeterminados.
    pub fn posicion(
        self: *const Ctx,
        lengua: []const u8,
        clave: []const u8,
    ) ?bool {
        const valor = self.regla(lengua, clave) orelse return null;

        if (u.eq(valor, "antes")) return true;
        if (u.eq(valor, "despues")) return false;

        return null;
    }

    /// Comprueba que la plantilla contenga exactamente las
    /// casillas requeridas, sin duplicados ni símbolos desconocidos.
    pub fn plantillaOrden(
        self: *const Ctx,
        lengua: []const u8,
        pregunta: bool,
    ) ?[]const u8 {
        const clave = if (pregunta)
            "orden.pregunta"
        else
            "orden.afirmativa";

        const plantilla = self.regla(lengua, clave) orelse return null;

        const requeridas: []const u8 =
            if (u.eq(lengua, "kethari"))
                if (pregunta) "ISOVP" else "SOV"
            else if (u.eq(lengua, "ozh"))
                if (pregunta) "TNVPSOI" else "TNVPSO"
            else
                return null;

        var vistas: [256]bool = @splat(false);
        var cantidad: usize = 0;

        var it = std.mem.tokenizeScalar(u8, plantilla, ' ');

        while (it.next()) |casilla| {
            if (casilla.len != 1) return null;

            const c = casilla[0];

            if (std.mem.indexOfScalar(u8, requeridas, c) == null)
                return null;

            if (vistas[c]) return null;

            vistas[c] = true;
            cantidad += 1;
        }

        if (cantidad != requeridas.len) return null;

        return plantilla;
    }

    // ---------- léxico ----------
    /// Todas las entradas vigentes cuya forma española normalizada es `es`.
    pub fn buscar(self: *const Ctx, es: []const u8) []Lex {
        var r: u.List(Lex) = .{};
        for (self.lex) |e| if (u.eq(e.es, es)) r.add(e);
        return r.slice();
    }

    pub fn esClase(self: *const Ctx, es: []const u8, clase: []const u8) bool {
        for (self.lex) |e| if (u.eq(e.es, es) and u.eq(e.clase, clase)) return true;
        return false;
    }

    /// Elige la entrada de `es` con la clase y el sentido dados (sentido vacío = el único/primero).
    pub fn elegir(self: *Ctx, es: []const u8, sentido: ?[]const u8) ?Lex {
        const cands = self.buscar(es);
        if (cands.len == 0) return null;
        if (sentido) |s| for (cands) |e| if (u.eq(e.sentido, s)) return self.usar(e);
        return self.usar(cands[0]);
    }

    /// Inicia un registro lexico independiente.
    pub fn iniciarRegistroLexico(self: *Ctx) void {
        self.usados = .{};
        self.registro_lexico = &self.usados;
    }

    /// Desactiva el registro lexico.
    pub fn finalizarRegistroLexico(self: *Ctx) void {
        self.registro_lexico = null;
    }

    /// Registra una referencia lexica sin duplicarla.
    pub fn registrarLexico(
        self: *const Ctx,
        id: i64,
    ) void {
        const registro = self.registro_lexico orelse return;

        for (registro.slice()) |existente| {
            if (existente == id) return;
        }

        registro.add(id);
    }

    /// Conserva el comportamiento de seleccion del generador.
    fn usar(self: *Ctx, e: Lex) Lex {
        for (self.usados.slice()) |id| {
            if (id == e.id) return e;
        }

        self.usados.add(e.id);

        return e;
    }

    /// Forma española canónica: la primera entrada del léxico con las mismas palabras alienígenas.
    /// Así "tú/usted", "mundo/planeta" o "llegar/venir" se comparan como lo que son para Kethari y Ozh.
    /// Forma española canonica segun las equivalencias
    /// existentes en el lexico de la revision cargada.
    pub fn canon(
        self: *const Ctx,
        es: []const u8,
        sentido: ?[]const u8,
    ) []const u8 {
        var base: ?Lex = null;

        for (self.lex) |e| {
            if (!u.eq(e.es, es)) continue;

            if (sentido) |s| {
                if (!u.eq(e.sentido, s)) continue;
            }

            base = e;
            break;
        }

        const b = base orelse return es;

        self.registrarLexico(b.id);

        for (self.lex) |e| {
            if (u.eq(e.clase, b.clase) and
                u.eq(e.keth, b.keth) and
                u.eq(e.ozh, b.ozh))
            {
                self.registrarLexico(e.id);

                return e.es;
            }
        }

        return es;
    }

    pub fn funcional(self: *const Ctx, palabra: []const u8, cat: []const u8) ?Fun {
        for (self.fun) |f| if (u.eq(f.palabra, palabra) and u.eq(f.cat, cat)) return f;
        return null;
    }

    // ---------- números ----------
    pub const Compuesto = struct { lema: []const u8, plural: bool };

    pub fn compuesto(self: *const Ctx, primero: []const u8, segundo: []const u8) ?Compuesto {
        for (self.lex) |entrada| {
            if (!u.eq(entrada.clase, "noun")) continue;
            const espacio = std.mem.indexOfScalar(u8, entrada.es, ' ') orelse continue;
            const a = entrada.es[0..espacio];
            const b = entrada.es[espacio + 1 ..];
            if (u.eq(a, primero) and u.eq(b, segundo)) return .{ .lema = entrada.es, .plural = false };
            if (self.esPluralDe(primero, a) and self.esPluralDe(segundo, b))
                return .{ .lema = entrada.es, .plural = true };
        }
        return null;
    }

    fn esPluralDe(self: *const Ctx, plural: []const u8, singular: []const u8) bool {
        for (self.plural) |patron| {
            if (!std.mem.endsWith(u8, plural, patron.fin)) continue;
            const base = plural[0 .. plural.len - patron.fin.len];
            if (std.mem.startsWith(u8, singular, base) and u.eq(singular[base.len..], patron.anade)) return true;
        }
        return false;
    }

    pub fn numEs(self: *const Ctx, palabra: []const u8) ?u32 {
        for (self.nums) |n| if (u.eq(n.lengua, "es") and u.eq(n.palabra, palabra)) return n.valor;
        return null;
    }

    pub fn digito(self: *const Ctx, lengua: []const u8, valor: u32) ?[]const u8 {
        for (self.nums) |n| if (u.eq(n.lengua, lengua) and n.valor == valor) return n.palabra;
        return null;
    }

    pub fn valorDigito(self: *const Ctx, lengua: []const u8, palabra: []const u8) ?u32 {
        for (self.nums) |n| if (u.eq(n.lengua, lengua) and u.eq(n.palabra, palabra)) return n.valor;
        return null;
    }
};
