-- Esquema de la base de datos local (SQLite). Se crea automáticamente al abrir la BD.
-- Todo lo lingüístico (léxico, reglas, morfología, números) vive aquí, no en el código.
-- Revisiones ordenadas del conocimiento incorporado al sistema.
-- El identificador establece el orden de los cambios.
-- La fecha registra el momento de incorporación en UTC.
CREATE TABLE IF NOT EXISTS revisiones (
                                          id      INTEGER PRIMARY KEY AUTOINCREMENT,
                                          fecha   TEXT NOT NULL DEFAULT (
                                          strftime('%Y-%m-%d %H:%M:%f', 'now')
    ),
    origen  TEXT NOT NULL,
    tipo    TEXT NOT NULL CHECK (
                                    tipo IN ('carga', 'migracion')
    )
    );

CREATE INDEX IF NOT EXISTS ix_revisiones_fecha
    ON revisiones(fecha, id);

-- Léxico versionado: una fila por significado y por versión.
-- hasta IS NULL identifica una entrada vigente.
CREATE TABLE IF NOT EXISTS lexico (
                                      id              INTEGER PRIMARY KEY,
                                      clase           TEXT NOT NULL,
                                      es              TEXT NOT NULL,
                                      sentido         TEXT NOT NULL DEFAULT '',
                                      kethari         TEXT NOT NULL,
                                      ozh             TEXT NOT NULL,
                                      desde           TEXT NOT NULL,
                                      hasta           TEXT,
                                      origen          TEXT NOT NULL DEFAULT '',
                                      revision_desde  INTEGER REFERENCES revisiones(id),
    revision_hasta  INTEGER REFERENCES revisiones(id)
    );
CREATE INDEX IF NOT EXISTS ix_lexico_es ON lexico(es);

-- Reglas gramaticales versionadas.
CREATE TABLE IF NOT EXISTS reglas (
                                      id              INTEGER PRIMARY KEY,
                                      lengua          TEXT NOT NULL,
                                      clave           TEXT NOT NULL,
                                      valor           TEXT NOT NULL,
                                      desde           TEXT NOT NULL,
                                      hasta           TEXT,
                                      origen          TEXT NOT NULL DEFAULT '',
                                      revision_desde  INTEGER REFERENCES revisiones(id),
    revision_hasta  INTEGER REFERENCES revisiones(id)
    );

-- Palabras funcionales del español: art, prep, neg, conj, clit, poss.
CREATE TABLE IF NOT EXISTS es_funcional (
    palabra   TEXT NOT NULL,
    categoria TEXT NOT NULL,
    valor     TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (palabra, categoria)
);

-- Morfología verbal española: tipo 'fin' (terminación regular) o 'irr' (forma irregular).
CREATE TABLE IF NOT EXISTS morfologia (
    tipo    TEXT NOT NULL,
    forma   TEXT NOT NULL,
    lema    TEXT NOT NULL,              -- fin: sufijo que se añade a la raíz (ar/er/ir/''); irr: infinitivo
    tiempo  TEXT NOT NULL,              -- pres | pret | fut
    persona INTEGER NOT NULL,
    numero  TEXT NOT NULL,              -- s | p
    acento  INTEGER NOT NULL DEFAULT 0, -- 1 = la forma lleva tilde en la ortografía normal
    UNIQUE (tipo, forma, lema, tiempo, persona, numero)
);

CREATE TABLE IF NOT EXISTS plural_es (
    fin TEXT NOT NULL, quita TEXT NOT NULL, anade TEXT NOT NULL, orden INTEGER PRIMARY KEY AUTOINCREMENT
);

-- Cifras: palabras del español (valor) y dígitos de cada lengua alienígena.
CREATE TABLE IF NOT EXISTS numeros (
    lengua  TEXT NOT NULL,              -- es | kethari | ozh
    valor   INTEGER NOT NULL,
    palabra TEXT NOT NULL,
    PRIMARY KEY (lengua, palabra)
);

-- Señales decodificadas recibidas.
CREATE TABLE IF NOT EXISTS senales (
                                       id            INTEGER PRIMARY KEY,
                                       dia           INTEGER NOT NULL,
                                       voz           TEXT NOT NULL,
                                       transcripcion TEXT NOT NULL,
                                       salida        TEXT NOT NULL,
                                       origen        TEXT NOT NULL,
                                       cargada       TEXT NOT NULL,

                                       revision_id INTEGER
                                       REFERENCES revisiones(id),

    UNIQUE (dia, voz, transcripcion)
    );

-- Preguntas registradas junto con la revisión utilizada.
CREATE TABLE IF NOT EXISTS preguntas (
                                         id          INTEGER PRIMARY KEY,
                                         fecha       TEXT NOT NULL,
                                         original    TEXT NOT NULL,
                                         normalizado TEXT NOT NULL DEFAULT '',
                                         corregido   TEXT NOT NULL DEFAULT '',
                                         estado      TEXT NOT NULL,
                                         motivo      TEXT NOT NULL DEFAULT '',
                                         arbol       TEXT NOT NULL DEFAULT '',
                                         revision_id INTEGER REFERENCES revisiones(id)
    );

CREATE TABLE IF NOT EXISTS correcciones (
    id          INTEGER PRIMARY KEY,
    pregunta_id INTEGER NOT NULL REFERENCES preguntas(id),
    original    TEXT NOT NULL,
    corregida   TEXT NOT NULL,
    distancia   INTEGER NOT NULL
);

-- Una fila por lengua. lexico_ids / reglas_ids = versiones exactas usadas (qué se creía entonces).
-- Una fila por lengua, con referencias historicas
-- consolidadas y separadas por fase de procesamiento.
CREATE TABLE IF NOT EXISTS traducciones (
                                            id          INTEGER PRIMARY KEY,
                                            pregunta_id INTEGER NOT NULL REFERENCES preguntas(id),
    lengua      TEXT NOT NULL,
    texto       TEXT NOT NULL,
    valida      INTEGER NOT NULL,
    detalle     TEXT NOT NULL DEFAULT '',

    -- Referencias consolidadas.
    lexico_ids  TEXT NOT NULL DEFAULT '',
    reglas_ids  TEXT NOT NULL DEFAULT '',

    -- Referencias de generacion.
    lexico_generacion_ids TEXT NOT NULL DEFAULT '',
    reglas_generacion_ids TEXT NOT NULL DEFAULT '',

    -- Referencias de validacion.
    lexico_validacion_ids TEXT NOT NULL DEFAULT '',
    reglas_validacion_ids TEXT NOT NULL DEFAULT '',

    -- NULL indica que el dato historico es desconocido.
    validacion_ejecutada INTEGER
    CHECK (validacion_ejecutada IN (0, 1)),

    -- 0: registro anterior.
    -- 1: trazabilidad detallada por fase.
    trazabilidad_version INTEGER NOT NULL DEFAULT 0
    CHECK (trazabilidad_version IN (0, 1))
    );
-- Instantáneas del conocimiento auxiliar por revisión.

CREATE TABLE IF NOT EXISTS numeros_revision (
                                                revision_id INTEGER NOT NULL
                                                REFERENCES revisiones(id),
    lengua      TEXT NOT NULL,
    valor       INTEGER NOT NULL,
    palabra     TEXT NOT NULL,

    PRIMARY KEY (revision_id, lengua, palabra)
    );

CREATE TABLE IF NOT EXISTS funcional_revision (
                                                  revision_id INTEGER NOT NULL
                                                  REFERENCES revisiones(id),
    palabra     TEXT NOT NULL,
    categoria   TEXT NOT NULL,
    valor       TEXT NOT NULL,

    PRIMARY KEY (revision_id, palabra, categoria)
    );

CREATE TABLE IF NOT EXISTS morfologia_revision (
                                                   revision_id INTEGER NOT NULL
                                                   REFERENCES revisiones(id),
    tipo        TEXT NOT NULL,
    forma       TEXT NOT NULL,
    lema        TEXT NOT NULL,
    tiempo      TEXT NOT NULL,
    persona     INTEGER NOT NULL,
    numero      TEXT NOT NULL,
    acento      INTEGER NOT NULL,

    PRIMARY KEY (
                    revision_id,
                    tipo,
                    forma,
                    lema,
                    tiempo,
                    persona,
                    numero
                )
    );

CREATE TABLE IF NOT EXISTS plural_revision (
                                               revision_id INTEGER NOT NULL
                                               REFERENCES revisiones(id),
    fin         TEXT NOT NULL,
    quita       TEXT NOT NULL,
    anade       TEXT NOT NULL,
    orden       INTEGER NOT NULL,

    PRIMARY KEY (revision_id, orden)
    );
-- Identifica las revisiones con instantánea completa.
CREATE TABLE IF NOT EXISTS instantaneas (
                                            revision_id INTEGER PRIMARY KEY
                                            REFERENCES revisiones(id)
    );
-- Registro de correcciones semánticas aplicadas.
-- Evita repetir correcciones que ya forman parte del historial.
CREATE TABLE IF NOT EXISTS correcciones_lexicas (
                                                    lengua TEXT NOT NULL,
                                                    palabra TEXT NOT NULL,
                                                    anterior TEXT NOT NULL,
                                                    nuevo TEXT NOT NULL,
                                                    revision_id INTEGER NOT NULL
                                                    REFERENCES revisiones(id),

    origen TEXT NOT NULL DEFAULT '',

    linea INTEGER CHECK (
                            linea IS NULL OR linea > 0
                        ),

    PRIMARY KEY (
                    lengua,
                    palabra,
                    anterior,
                    nuevo
                )
    );
-- Evidencias asociadas a versiones concretas del lexico.
CREATE TABLE IF NOT EXISTS evidencias_lexicas (
                                                  id INTEGER PRIMARY KEY,

                                                  lexico_id INTEGER NOT NULL
                                                  REFERENCES lexico(id),

    senal_id INTEGER
    REFERENCES senales(id),

    revision_id INTEGER
    REFERENCES revisiones(id),

    lengua TEXT NOT NULL CHECK (
                                   lengua IN ('kethari', 'ozh')
    ),

    tipo TEXT NOT NULL CHECK (
                                 tipo IN (
                                 'manual',
                                 'senal',
                                 'correccion',
                                 'herencia',
                                 'legado'
                                         )
    ),

    certeza TEXT NOT NULL CHECK (
                                    certeza IN (
                                    'confirmada',
                                    'ambigua',
                                    'no_verificada'
                                               )
    ),

    palabra TEXT NOT NULL CHECK (
                                    length(palabra) > 0
    ),

    significado TEXT NOT NULL CHECK (
                                        length(significado) > 0
    ),

    origen TEXT NOT NULL DEFAULT '',

    linea INTEGER CHECK (
                            linea IS NULL OR linea > 0
                        ),

    detalle TEXT NOT NULL DEFAULT '',

    CHECK (
(tipo = 'senal' AND senal_id IS NOT NULL)
    OR
(tipo <> 'senal' AND senal_id IS NULL)
    )
    );

CREATE INDEX IF NOT EXISTS ix_evidencias_lexico
    ON evidencias_lexicas(lexico_id);

CREATE INDEX IF NOT EXISTS ix_evidencias_senal
    ON evidencias_lexicas(senal_id);

CREATE INDEX IF NOT EXISTS ix_evidencias_revision
    ON evidencias_lexicas(revision_id);

CREATE UNIQUE INDEX IF NOT EXISTS
    ux_evidencias_lexicas
    ON evidencias_lexicas (
    lexico_id,
    lengua,
    tipo,
    palabra,
    significado,
    origen,
    COALESCE(linea, 0),
    COALESCE(senal_id, 0)
    );