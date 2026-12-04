# Registro de desarrollo

**Proyecto:** Expediente Axios — Zig
- **Responsable:** Sergio Alexander Castro López.

## AXF-01 — Verificación de línea base y entorno

**Commit de referencia:** `ee3495d`.

### Cambios realizados

- Configuración del entorno de desarrollo con Zig 0.14.1.
- Actualización de `.gitignore` para excluir archivos temporales de IntelliJ IDEA y SQLite.
- Verificación de la compilación y funcionamiento de la implementación existente en Windows.

### Resultados

| Verificación | Resultado |
|---|---|
| Compilación | Exitosa |
| Pruebas automáticas | 12/12 aprobadas |
| Pares de prueba | 52/52 sin fallos |
| Carga del manual | 291 registros nuevos |
| Señales de la primera semana | 15 incorporadas |
| Señales de la segunda semana | 6 incorporadas |
| Correcciones del conocimiento | 1 aplicada |
| Recarga de señales | Sin duplicados reportados |
| Traducciones manuales | 4 completas, 1 parcial y 1 retenida |
| Lectura de señales de la segunda semana | 6 interpretadas |
| Integridad de SQLite | PRAGMA integrity_check: ok |
| Señales almacenadas | 21 |
| Preguntas almacenadas | 6 |

Se verificó la actualización del significado de `teka` de tierra a territorio reclamado, conservando su versión histórica y el significado de `mak` en Ozh.

### Hallazgos

- El registro temporal utiliza una resolución de segundos.
- El historial no muestra las reglas gramaticales utilizadas.
- Algunas interpretaciones Kethari presentan ambigüedad estructural.

Durante esta actividad no se modificó la implementación funcional original.

## AXF-02 — Externalización de reglas gramaticales y validadores

- **Responsable:** Sergio Alexander Castro López.

### Cambios realizados

- Validación de plantillas gramaticales y posiciones nominales desde el contexto.
- Eliminación de valores predeterminados en la configuración del orden y las posiciones nominales del generador.
- Implementación del reconocimiento recursivo de plantillas en el validador independiente.
- Reconstrucción de sujetos, objetos e interrogativos mediante casillas gramaticales.
- Conservación de las convenciones existentes de desambiguación.
- Incorporación de seis pruebas automáticas de configuración y actualización gramatical.
- Actualización de la memoria técnica y la bitácora de decisiones.

### Archivos de implementación

| Archivo | Modificación |
|---|---|
| `src/ctx.zig` | Consulta y validación de plantillas y posiciones. |
| `src/gen.zig` | Generación mediante configuración externa validada. |
| `src/valid.zig` | Reconocimiento sintáctico dinámico y reconstrucción semántica. |
| `src/pruebas.zig` | Pruebas de configuración, actualización y regresión. |

### Resultados

| Verificación | Resultado |
|---|---|
| Compilación | Exitosa |
| Pruebas automáticas | 18/18 aprobadas |
| Pares de regresión | 52/52 sin fallos |
| Nuevas pruebas automáticas | 6 |
| Modificación del orden afirmativo | Verificada en ambas lenguas |
| Modificación del orden interrogativo | Verificada en ambas lenguas |
| Actualización mediante archivo externo | Verificada |
| Recarga de reglas | Sin duplicados |
| Regresión de señales oficiales | Sin fallos |

Las reglas gramaticales se pueden actualizar mediante archivos externos y aplicar desde SQLite sin recompilar. Las pruebas utilizaron configuraciones alternativas temporales; el manual oficial y los archivos de señales permanecieron sin modificaciones.

La implementación conserva la independencia entre el generador y el validador. Las categorías gramaticales soportadas continúan definidas por el analizador.

## AXF-03 — Validación de límites y conversiones numéricas

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Garantizar la generación, interpretación y validación segura de cantidades numéricas en español, Kethari y Ozh, respetando las bases y los límites establecidos en el conocimiento externo.

### Implementación

- Incorporación de consultas estrictas de reglas numéricas, sin valores predeterminados.
- Validación de bases, límites, dígitos y representaciones numéricas.
- Protección contra desbordamientos durante la interpretación de cantidades alienígenas.
- Protección aritmética durante la normalización de números escritos en español.
- Rechazo de cantidades no representables o superiores al límite vigente.
- Incorporación de pruebas exhaustivas y valores numéricos de referencia.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/ctx.zig` | Consulta estricta de bases y límites numéricos. |
| `src/numeros.zig` | Conversión numérica segura y validación de representaciones. |
| `src/norm.zig` | Control de desbordamientos en cantidades escritas en español. |
| `src/parser.zig` | Validación estricta de cantidades y límites externos. |
| `src/pruebas.zig` | Incorporación de seis pruebas automáticas. |
| `docs/MEMORIA.md` | Documentación técnica y resultados de pruebas. |
| `docs/BITACORA.md` | Registro de la decisión técnica D-24. |
| `docs/REGISTRO_DESARROLLO.md` | Registro de implementación y verificación. |

### Resultados

| Verificación | Resultado |
|---|---:|
| Compilación | 3/3 |
| Pruebas automáticas | 24/24 |
| Pares de regresión | 52/52 |
| Cantidades verificadas en Kethari | 10.000 |
| Cantidades verificadas en Ozh | 10.000 |
| Conversiones de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Fallos | 0 |
| Código de salida | 0 |

### Consideraciones

El manual oficial permanece sin modificaciones. Las pruebas de configuraciones alternativas se realizaron en contextos aislados.

Las reglas numéricas ya no utilizan valores predeterminados silenciosos. Se conserva temporalmente la función `reglaInt` debido a su utilización en el módulo de corrección ortográfica, cuya revisión corresponde a AXF-07.

El alcance de esta actividad comprende la seguridad aritmética y la validación numérica, sin ampliar la gramática de cantidades escritas en español.

## AXF-04. Versionamiento temporal del conocimiento

- **Responsable:** Sergio Alexander Castro López.

### Desarrollo realizado

- Incorporación de revisiones consecutivas del conocimiento lingüístico.
- Migración de bases de datos existentes.
- Versionamiento del léxico y las reglas gramaticales mediante intervalos de vigencia.
- Conservación de instantáneas de números, palabras funcionales, morfología y pluralización.
- Reconstrucción de contextos lingüísticos históricos.
- Asociación de preguntas con la revisión utilizada durante su procesamiento.
- Consolidación de modificaciones realizadas dentro de una misma revisión.
- Registro de correcciones semánticas y control de recargas de conocimiento histórico.
- Consultas por identificador de revisión y fecha UTC.
- Validación de fechas, argumentos e intervalos temporales.
- Ampliación de las pruebas automatizadas y ejecución de una auditoría integral de SQLite.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/esquema.sql` | Estructuras de persistencia y versionamiento. |
| `src/db.zig` | Revisiones, migraciones e instantáneas. |
| `src/carga.zig` | Carga transaccional y conservación de versiones. |
| `src/ctx.zig` | Reconstrucción de contextos históricos. |
| `src/traductor.zig` | Asociación de preguntas con revisiones. |
| `src/main.zig` | Consultas históricas y validación de fechas. |
| `src/pruebas.zig` | Pruebas automatizadas de versionamiento. |
| `docs/MEMORIA.md` | Documentación técnica y resultados. |
| `docs/BITACORA.md` | Registro de decisiones de diseño. |
| `docs/REGISTRO_DESARROLLO.md` | Registro de implementación y verificación. |

### Resultados

- 27 pruebas automatizadas adicionales respecto a AXF-03.
- 51/51 pruebas automatizadas aprobadas.
- 52/52 pares lingüísticos sin fallos.
- 20.000 conversiones numéricas de ida y vuelta sin fallos.
- 30/30 verificaciones de auditoría aprobadas.
- Tres revisiones y tres instantáneas históricas.
- 21 señales incorporadas sin duplicación.
- Seis preguntas asociadas a sus revisiones: cuatro traducidas, una parcial y una retenida.
- Conservación del significado anterior de `teka` y registro de su corrección oficial.
- Recarga de los tres archivos oficiales sin generar revisiones adicionales.

### Commit

`feat(AXF-04): implementar versionamiento temporal del conocimiento`

## AXF-05 — Mejorar trazabilidad e historial de traducciones

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Garantizar la identificación y conservación de las referencias lingüísticas consultadas durante cada traducción, diferenciando las lenguas y las fases de procesamiento, y permitiendo recuperar el conocimiento histórico correspondiente.

### Desarrollo realizado

- Implementación del registro léxico independiente para Kethari y Ozh.
- Registro de las reglas gramaticales efectivamente consultadas.
- Separación de referencias de generación y validación.
- Registro de consultas léxicas realizadas por el validador.
- Consolidación de referencias sin duplicados.
- Persistencia de referencias y resultados por lengua y fase.
- Identificación de validaciones ejecutadas y no ejecutadas.
- Migración compatible con los registros anteriores.
- Ampliación del historial para consultar referencias, valores históricos y detalles de procesamiento.
- Incorporación de doce pruebas automatizadas de trazabilidad.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/ctx.zig` | Registro independiente de consultas léxicas y gramaticales. |
| `src/traductor.zig` | Separación de referencias por lengua y fase, consolidación y persistencia. |
| `src/valid.zig` | Registro de las referencias léxicas consultadas durante la validación. |
| `src/esquema.sql` | Campos de trazabilidad detallada en las traducciones. |
| `src/db.zig` | Migración de registros existentes. |
| `src/main.zig` | Ampliación de las consultas del historial. |
| `src/pruebas.zig` | Doce pruebas automatizadas de trazabilidad. |
| `docs/MEMORIA.md` | Documentación técnica, modelo de datos y resultados de pruebas. |
| `docs/BITACORA.md` | Registro de la decisión D-26 y ajuste del índice de D-25. |
| `docs/REGISTRO_DESARROLLO.md` | Registro consolidado de implementación y verificación. |

### Resultados

| Verificación | Resultado |
|---|---|
| Compilación | 3/3 |
| Nuevas pruebas automatizadas | 12/12 |
| Pruebas automatizadas acumuladas | 63/63 |
| Pares lingüísticos | 52/52 |
| Conversiones numéricas de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Persistencia de referencias por fase | Verificada |
| Independencia entre lenguas | Verificada |
| Conservación de referencias históricas | Verificada |
| Migración de registros anteriores | Verificada |
| Integridad de SQLite | Verificada |
| Fallos | 0 |
| Código de salida | 0 |

### Consideraciones

El registro distingue las referencias consultadas durante la generación y la validación. Las traducciones parciales conservan el motivo del fallo sin registrar validaciones inexistentes.

Los registros anteriores mantienen sus referencias originales y no reciben información histórica que no pueda verificarse.

El manual y los archivos oficiales de señales permanecen sin modificaciones.

### Commit

`feat(AXF-05): mejorar trazabilidad e historial de traducciones`

## AXF-06 — Incorporar trazabilidad de evidencias léxicas

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Identificar y conservar la procedencia de las equivalencias lingüísticas, relacionando las versiones del léxico con el manual, las señales y las correcciones, y diferenciando los grados de certeza del conocimiento incorporado.

### Desarrollo realizado

- Incorporación de una estructura persistente de evidencias léxicas.
- Registro de procedencia documental de las equivalencias del manual.
- Asociación de señales con revisiones del conocimiento.
- Extracción de referencias léxicas mediante el análisis lingüístico de señales.
- Clasificación de evidencias confirmadas, ambiguas y no verificadas.
- Diferenciación entre ambigüedad léxica y sintáctica.
- Registro de evidencias de corrección y conservación de equivalencias de la lengua no afectada.
- Conservación del orden y procedencia de correcciones consecutivas.
- Implementación de consultas de evidencias por término, revisión y fecha.
- Integración de evidencias en las consultas de significados.
- Migración idempotente de registros anteriores.
- Incorporación de once pruebas automatizadas y auditorías de integridad.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/carga.zig` | Registro de evidencias, asociación de señales, correcciones y control de duplicados. |
| `src/ctx.zig` | Recuperación del contexto lingüístico durante cargas transaccionales. |
| `src/db.zig` | Migración y recuperación de evidencias de registros anteriores. |
| `src/esquema.sql` | Estructuras, relaciones y restricciones de persistencia. |
| `src/main.zig` | Consultas de evidencias y presentación histórica del conocimiento. |
| `src/pruebas.zig` | Once pruebas automatizadas de procedencia, correcciones y migración. |
| `src/valid.zig` | Identificación de referencias léxicas y ambigüedades durante el análisis de señales. |
| `docs/MEMORIA.md` | Documentación técnica, modelo de datos y resultados. |
| `docs/BITACORA.md` | Registro de la decisión D-27. |
| `docs/REGISTRO_DESARROLLO.md` | Registro consolidado de implementación y verificación. |
| `README.md` | Documentación de consultas de evidencias y estado de pruebas. |

### Resultados

| Verificación | Resultado |
|---|---|
| Compilación | 3/3 |
| Nuevas pruebas automatizadas | 11/11 |
| Pruebas automatizadas acumuladas | 74/74 |
| Pares lingüísticos | 52/52 |
| Conversiones numéricas de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Señales oficiales almacenadas | 21 |
| Señales interpretables con asociaciones léxicas | 20/20 |
| Evidencias del manual | 88 |
| Evidencias de señales | 74 |
| Evidencias de corrección | 1 |
| Evidencias de herencia | 1 |
| Total de evidencias de fuentes oficiales | 164 |
| Auditoría de correcciones consecutivas | 14/14 |
| Auditoría de migración | 28/28 |
| Evidencias recuperadas mediante migración | 90/90 |
| Tablas originales conservadas durante la migración | 17/17 |
| Integridad referencial | Verificada |
| Recarga sin duplicados | Verificada |
| Conservación de la base original mediante SHA-256 | Verificada |
| Fallos | 0 |
| Código de salida | 0 |

### Consideraciones

Las evidencias derivadas del análisis de señales no se consideran confirmaciones independientes de sus significados.

Las señales desconocidas se conservan sin atribuirles equivalencias inexistentes. Las correcciones mantienen la independencia entre Kethari y Ozh y permiten consultar las evidencias históricas.

La migración conserva los registros anteriores sin atribuirles procedencia histórica desconocida.

Las pruebas con datos sintéticos se realizaron en bases aisladas. El manual y los archivos oficiales de señales permanecen sin modificaciones.

### Commit

`feat(AXF-06): incorporar trazabilidad de evidencias lexicas`

## AXF-07 — Ampliar pruebas de normalización, lexer y corrector

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Verificar y fortalecer las primeras fases del procesamiento lingüístico del español, garantizando la correcta normalización, clasificación léxica, corrección ortográfica y conservación de los metadatos originales durante la traducción.

### Desarrollo realizado

- Revisión independiente del normalizador, analizador léxico y corrector ortográfico.
- Corrección del tratamiento de secuencias UTF-8 inválidas.
- Reconocimiento de cantidades escritas en letras junto a signos de interrogación.
- Verificación de posiciones originales y atributos de los tokens.
- Validación de las transiciones del autómata léxico.
- Verificación del algoritmo de distancia de Levenshtein.
- Eliminación de los valores predeterminados del corrector.
- Validación estricta de los umbrales almacenados en el conocimiento externo.
- Incorporación de diagnósticos para palabras desconocidas, empates y configuraciones inválidas.
- Protección de palabras válidas y expresiones compuestas reconocidas.
- Restricción de sustituciones automáticas por expresiones de varias palabras.
- Conservación de posiciones originales, mayúsculas y tildes durante las correcciones.
- Integración del resultado corregido con el analizador léxico y las fases posteriores.
- Procesamiento de cantidades reconocidas después de la corrección.
- Verificación de modificaciones de configuración mediante archivos externos.
- Aislamiento de contextos de prueba para evitar modificaciones compartidas de configuración.
- Incorporación de 29 pruebas automatizadas.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/norm.zig` | Tratamiento de UTF-8, reconocimiento de cantidades y procesamiento de representaciones con metadatos. |
| `src/corrector.zig` | Configuración externa estricta, diagnósticos, restricciones de sustitución y conservación de metadatos. |
| `src/ctx.zig` | Eliminación de la consulta numérica con valores predeterminados utilizada por el corrector. |
| `src/traductor.zig` | Integración de la representación corregida con las fases posteriores del procesamiento. |
| `src/pruebas.zig` | Incorporación de 29 pruebas automatizadas y aislamiento de configuraciones de prueba. |
| `README.md` | Actualización de componentes y resultados acumulados. |
| `docs/MEMORIA.md` | Documentación técnica de las primeras fases y resultados de verificación. |
| `docs/BITACORA.md` | Registro de la decisión D-28. |
| `docs/REGISTRO_DESARROLLO.md` | Registro consolidado de implementación y verificación. |

### Resultados

| Verificación | Resultado |
|---|---|
| Compilación | 3/3 |
| Nuevas pruebas de normalización | 6/6 |
| Nuevas pruebas del analizador léxico | 6/6 |
| Nuevas pruebas del corrector y configuración | 8/8 |
| Nuevas pruebas de metadatos y restricciones | 5/5 |
| Nuevas pruebas de integración | 4/4 |
| Nuevas pruebas automatizadas totales | 29/29 |
| Pruebas automatizadas acumuladas | 103/103 |
| Pares lingüísticos | 52/52 |
| Conversiones numéricas de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Configuración externa del corrector | Verificada |
| Conservación de metadatos originales | Verificada |
| Independencia de configuraciones de prueba | Verificada |
| Fallos | 0 |
| Código de salida | 0 |

### Consideraciones

La corrección automática requiere una configuración externa válida y un candidato óptimo único dentro del umbral permitido. Las palabras reconocidas y las expresiones compuestas válidas se conservan.

Los metadatos asociados al texto original permanecen disponibles durante el procesamiento posterior a la corrección ortográfica.

Las modificaciones temporales de configuración se realizaron en contextos de prueba independientes. El manual oficial permaneció sin modificaciones.

El analizador léxico existente fue verificado mediante pruebas independientes, sin requerir modificaciones en su implementación.

### Commit

`test(AXF-07): ampliar pruebas de normalizacion lexer y corrector`

## AXF-08 — Verificar morfología, parser y representación intermedia

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Verificar y fortalecer el análisis morfológico y sintáctico del español, garantizando la correcta interpretación de las características verbales, la concordancia gramatical y la conservación de los atributos semánticos en la representación intermedia.

### Desarrollo realizado

- Revisión del reconocimiento de formas verbales regulares e irregulares.
- Validación de las características morfológicas recuperadas del conocimiento externo.
- Verificación de tiempos, personas y números gramaticales.
- Fortalecimiento de la prioridad de formas irregulares.
- Verificación de la coherencia entre las interpretaciones morfológicas y el vocabulario del corrector.
- Revisión del analizador sintáctico descendente recursivo.
- Fortalecimiento de la concordancia entre sujeto y verbo.
- Restauración del estado durante el retroceso sintáctico.
- Verificación de construcciones interrogativas, negativas y temporales.
- Verificación de sujetos, objetos, posesivos y cantidades.
- Revisión de los atributos de la representación intermedia.
- Incorporación del determinante negativo en la representación textual de los sintagmas nominales.
- Verificación de diagnósticos y rechazo de interpretaciones incompatibles.
- Incorporación de 31 pruebas automatizadas.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/morfo.zig` | Validación de características morfológicas y tratamiento de formas regulares e irregulares. |
| `src/parser.zig` | Concordancia gramatical, restauración del estado sintáctico y diagnósticos. |
| `src/ir.zig` | Visualización de determinantes negativos en la representación textual. |
| `src/pruebas.zig` | Incorporación de 31 pruebas automatizadas de morfología, sintaxis, representación intermedia y coherencia del vocabulario. |
| `README.md` | Actualización de componentes y resultados acumulados. |
| `docs/MEMORIA.md` | Documentación técnica de las fases morfológica y sintáctica, representación intermedia y resultados de verificación. |
| `docs/BITACORA.md` | Registro de la decisión D-29. |
| `docs/REGISTRO_DESARROLLO.md` | Registro consolidado de implementación y verificación. |

### Resultados

| Verificación | Resultado |
|---|---|
| Compilación | 3/3 |
| Nuevas pruebas morfológicas | 9/9 |
| Nuevas pruebas sintácticas | 10/10 |
| Nuevas pruebas de representación intermedia | 11/11 |
| Prueba de coherencia del vocabulario | 1/1 |
| Nuevas pruebas automatizadas totales | 31/31 |
| Pruebas automatizadas acumuladas | 134/134 |
| Pares lingüísticos | 52/52 |
| Conversiones numéricas de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Concordancia gramatical | Verificada |
| Retroceso sintáctico | Verificado |
| Conservación de atributos semánticos | Verificada |
| Coherencia morfológica del vocabulario | Verificada |
| Fallos | 0 |
| Código de salida | 0 |

### Consideraciones

Las reglas morfológicas continúan recuperándose desde el conocimiento lingüístico externo. No se incorporaron tablas de conjugaciones directamente en el código fuente.

Las pruebas verificaron las estructuras gramaticales soportadas por el sistema, sin pretender cubrir la totalidad de la gramática del español.

La representación intermedia conserva su independencia respecto a Kethari y Ozh.

El manual y los archivos oficiales de señales permanecieron sin modificaciones. Los resultados de regresión lingüística y numérica se conservaron satisfactoriamente.

### Commit

`test(AXF-08): verificar morfologia parser y representacion intermedia`

## AXF-09 — Controlar errores y estados de procesamiento

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Garantizar la consistencia del procesamiento de preguntas ante fallos técnicos, conservar la información original y evitar la autorización de transmisiones incompletas.

### Desarrollo realizado

- Implementación del procesamiento transaccional de preguntas.
- Incorporación del estado `error` para distinguir fallos técnicos de errores lingüísticos.
- Reversión de traducciones y correcciones incompletas ante fallos de persistencia.
- Verificación de la cantidad de registros afectados por las operaciones de escritura.
- Implementación del comando `recuperar` para procesamientos interrumpidos.
- Conservación de la pregunta original, fecha y revisión del conocimiento.
- Verificación de consistencia de las traducciones históricas antes de informar su autorización.
- Incorporación de 20 pruebas automatizadas específicas.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/db.zig` | Control transaccional, recuperación y verificaciones de consistencia. |
| `src/traductor.zig` | Procesamiento atómico, control de errores y persistencia de resultados. |
| `src/main.zig` | Comando de recuperación, diagnóstico y autorización histórica. |
| `src/pruebas.zig` | Pruebas de fallos técnicos, recuperación y consistencia. |
| `README.md` | Instrucciones de recuperación y estados de procesamiento. |
| `docs/MEMORIA.md` | Documentación técnica del procesamiento transaccional. |
| `docs/BITACORA.md` | Decisión D-30. |
| `docs/REGISTRO_DESARROLLO.md` | Registro de la actividad. |

### Resultados

| Verificación | Resultado |
|---|---|
| Compilación | 3/3 pasos exitosos |
| Pruebas específicas AXF-09 | 20/20 |
| Pruebas automatizadas acumuladas | 154/154 |
| Pares lingüísticos | 52/52 |
| Conversiones numéricas | 20.000 sin fallos |
| Valores numéricos de referencia | 13/13 |
| Auditoría integral | 44/44 comprobaciones aprobadas |
| Comprobaciones de auditoría fallidas | 0 |
| Violaciones de claves foráneas | 0 |
| Procesamientos pendientes después de la recuperación | 0 |
| Código de salida de auditoría | 0 |
| Modificaciones al conocimiento oficial | Ninguna |

### Consideraciones

La recuperación debe realizarse sin otras instancias del traductor procesando preguntas. Los resultados incompletos se eliminan únicamente de los registros pendientes, conservando la información original y los registros previamente finalizados.

La autorización de transmisión corresponde a una decisión lógica del sistema y no implica el envío físico de mensajes.

### Commit

`fix(AXF-09): controlar errores y estados de procesamiento`

## AXF-10 — Ampliar pruebas de regresión lingüística

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Verificar la estabilidad del procesamiento lingüístico después de las
modificaciones realizadas en el sistema, garantizando la conservación
de los resultados esperados de los pares originales, la interpretación
de las señales oficiales y la correcta aplicación del conocimiento
lingüístico externo.

### Desarrollo realizado

- Ejecución de pruebas de regresión sobre los 52 pares originales.
- Verificación de la autorización de traducciones completas.
- Verificación del rechazo de entradas lingüísticamente incompatibles.
- Revisión de ambigüedades ortográficas y sintácticas.
- Corrección de la interpretación de pronombres, artículos y posesivos.
- Verificación de artículos indefinidos y cantidades explícitas.
- Verificación de construcciones copulativas con sujeto explícito.
- Comprobación de la conservación de atributos semánticos durante
  el procesamiento.
- Verificación de la configuración externa del sentido inclusivo
  y exclusivo del pronombre nosotros.
- Comprobación de la conservación de traducciones históricas después
  de modificar el conocimiento lingüístico.
- Regresión integral de las señales oficiales de las semanas 1 y 2.
- Verificación de la conservación de la señal desconocida sin
  atribuirle equivalencias léxicas inexistentes.
- Incorporación de dieciocho pruebas automatizadas.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/parser.zig` | Corrección de ambigüedades ortográficas y sintácticas durante el reconocimiento de estructuras gramaticales. |
| `src/pruebas.zig` | Incorporación de dieciocho pruebas automatizadas de regresión lingüística. |
| `README.md` | Actualización del comportamiento sintáctico y resultados acumulados. |
| `docs/MEMORIA.md` | Documentación técnica y resultados de regresión. |
| `docs/BITACORA.md` | Registro de la decisión D-31. |
| `docs/REGISTRO_DESARROLLO.md` | Registro consolidado de implementación y verificación. |

### Resultados

| Verificación | Resultado |
|---|---|
| Compilación | 3/3 |
| Nuevas pruebas automatizadas | 18/18 |
| Pruebas automatizadas acumuladas | 172/172 |
| Pares lingüísticos originales | 52/52 |
| Pares traducidos y autorizados | 45 |
| Pares retenidos correctamente | 7 |
| Conversiones numéricas de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Señales oficiales almacenadas | 21 |
| Señales Kethari interpretables | 10 |
| Señales Ozh interpretables | 10 |
| Señales desconocidas sin transcripción | 1 |
| Configuración externa de sentidos léxicos | Verificada |
| Conservación de traducciones históricas | Verificada |
| Fallos de pruebas | 0 |
| Código de salida | 0 |

### Consideraciones

La regresión lingüística conserva los resultados esperados de los
pares originales. Las preguntas retenidas corresponden a casos de
rechazo previsto y no representan fallos de ejecución.

Las modificaciones de configuración realizadas durante las pruebas
utilizaron bases de datos aisladas y archivos temporales.

El manual, las señales oficiales y los pares originales permanecieron
sin modificaciones.

Las interpretaciones de las señales se mantienen sujetas a las
convenciones lingüísticas y grados de certeza documentados.

### Commit

`test(AXF-10): ampliar pruebas de regresion linguistica`

## AXF-11 — Actualización de la gramática y documentación técnica

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Actualizar la documentación técnica del proyecto para mantener su correspondencia con la implementación del procesamiento lingüístico, la generación, la validación, el versionamiento del conocimiento y la persistencia de información.

### Desarrollo realizado

- Actualización de la gramática BNF del español.
- Sincronización de la gramática documentada con el comentario de `src/parser.zig`.
- Actualización del autómata léxico del español.
- Actualización del autómata léxico de las lenguas alienígenas.
- Documentación de las fases del procesamiento lingüístico.
- Actualización de la representación intermedia.
- Documentación de la generación mediante plantillas externas y la validación independiente.
- Consolidación de la representación y validación numérica.
- Actualización del versionamiento temporal, la trazabilidad y las evidencias léxicas.
- Documentación del procesamiento transaccional y la recuperación de errores.
- Documentación de las convenciones, hipótesis y ambigüedades lingüísticas.
- Actualización del modelo de datos SQLite y del diagrama entidad-relación.
- Consolidación del análisis de errores y las limitaciones del sistema.
- Actualización de la declaración de uso de inteligencia artificial.
- Consolidación de los resultados de las pruebas automatizadas y las auditorías de persistencia.
- Incorporación de la decisión D-32 en la bitácora.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `src/parser.zig` | Actualización del comentario correspondiente a la gramática BNF, sin modificar el comportamiento del analizador sintáctico. |
| `docs/MEMORIA.md` | Actualización de la documentación técnica, diagramas, modelo de datos, limitaciones y resultados de verificación. |
| `docs/BITACORA.md` | Incorporación de la decisión D-32. |
| `docs/REGISTRO_DESARROLLO.md` | Registro consolidado de la actividad AXF-11. |

### Resultados

| Verificación | Resultado |
|---|---|
| Gramática BNF | Actualizada |
| Autómata léxico del español | Actualizado |
| Autómata léxico alienígena | Actualizado |
| Fases del procesamiento lingüístico | Documentadas |
| Generación y validación independiente | Documentadas |
| Tablas SQLite | 18 |
| Entidades del diagrama | 18 |
| Diferencias entre tablas y entidades | 0 |
| Figuras de la memoria técnica | 8 |
| Pruebas automatizadas documentadas | 172/172 |
| Pares lingüísticos originales | 52/52 |
| Conversiones numéricas de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Señales oficiales | 21 |
| Señales interpretables | 20 |
| Señales desconocidas sin transcripción | 1 |
| Decisión técnica incorporada | D-32 |

### Consideraciones

La actividad se concentra en la actualización documental y no modifica el comportamiento funcional del traductor.

La gramática documentada describe las estructuras reconocidas por la implementación y sus restricciones semánticas.

Las convenciones evidenciales de Ozh, las ambigüedades lingüísticas y las limitaciones del conocimiento se documentan sin atribuir significados que no estén respaldados por la información disponible.

Los resultados de las auditorías anteriores se conservan diferenciados de las pruebas automatizadas de Zig.

El manual, los archivos oficiales de señales, el corpus original de regresión y el esquema SQLite permanecieron sin modificaciones.

### Commit

`docs(AXF-11): actualizar gramatica y bitacora de decisiones`

## AXF-12 — Consolidación de requisitos y entrega final

- **Responsable:** Sergio Alexander Castro López.

### Objetivo

Completar los requisitos pendientes relacionados con el análisis morfológico y la configuración externa del español, consolidar las pruebas de verificación y actualizar la documentación técnica para la entrega final del proyecto.

### Desarrollo realizado

- Revisión final de los requisitos funcionales y técnicos.
- Incorporación de un atributo independiente para la raíz léxica verbal.
- Ampliación de la representación intermedia con los atributos de persona, número verbal y futuro perifrástico.
- Externalización de las reglas de concordancia del español.
- Externalización de la configuración del futuro perifrástico.
- Incorporación de quince reglas complementarias mediante un archivo externo.
- Validación de la configuración durante la carga del conocimiento.
- Integración de las reglas complementarias con el versionamiento temporal existente.
- Actualización de las vistas de diagnóstico morfológico.
- Actualización de los procedimientos de inicialización de las pruebas.
- Incorporación de dieciséis pruebas automatizadas.
- Ejecución de la regresión lingüística y numérica.
- Actualización de la gramática BNF y la representación intermedia documentada.
- Consolidación del README, la memoria técnica y la bitácora de decisiones.

### Archivos modificados

| Archivo | Modificación |
|---|---|
| `datos/reglas_es.txt` | Configuración externa de concordancia y futuro perifrástico. |
| `src/carga.zig` | Validación y carga de reglas complementarias. |
| `src/morfo.zig` | Obtención de la raíz léxica verbal. |
| `src/parser.zig` | Reconocimiento de concordancia y construcciones perifrásticas mediante reglas externas. |
| `src/ir.zig` | Conservación y visualización de atributos morfológicos. |
| `src/traductor.zig` | Ampliación de las trazas del procesamiento morfológico. |
| `src/main.zig` | Actualización de las instrucciones de inicialización. |
| `src/pruebas.zig` | Incorporación de dieciséis pruebas automatizadas y actualización de los contextos de prueba. |
| `README.md` | Instrucciones de instalación, carga del conocimiento y resultados finales. |
| `docs/MEMORIA.md` | Actualización de la gramática, morfología, sintaxis, representación intermedia y resultados. |
| `docs/BITACORA.md` | Incorporación de la decisión D-33. |
| `docs/REGISTRO_DESARROLLO.md` | Consolidación de la última actividad del desarrollo. |

### Resultados

| Verificación | Resultado |
|---|---|
| Versión de Zig | 0.14.1 |
| Compilación | 3/3 |
| Nuevas pruebas automatizadas | 16/16 |
| Pruebas automatizadas acumuladas | 188/188 |
| Pruebas adicionales respecto a la versión inicial | 176 |
| Pares lingüísticos originales | 52/52 |
| Pares traducidos y autorizados | 45 |
| Pares retenidos correctamente | 7 |
| Conversiones numéricas de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Señales oficiales almacenadas | 21 |
| Señales interpretables | 20 |
| Señales desconocidas sin transcripción | 1 |
| Reglas complementarias del español | 15 |
| Fallos de pruebas | 0 |
| Código de salida de compilación | 0 |
| Código de salida de pruebas | 0 |

### Consideraciones

La configuración complementaria se incorpora mediante los mecanismos existentes de carga y versionamiento, sin modificar el esquema de persistencia.

El manual original, las señales oficiales y el corpus de regresión permanecieron sin modificaciones durante la actividad.

La raíz verbal representa la raíz léxica del infinitivo. La gramática conserva las restricciones correspondientes al subconjunto lingüístico implementado.

Las pruebas automatizadas verifican los casos definidos y no constituyen una medición de cobertura total del código fuente.

### Commit

`feat(AXF-12): completar requisitos y consolidar entrega final`

## Integración final del proyecto

Las actividades AXF-01 a AXF-12 documentadas anteriormente corresponden al desarrollo realizado en el repositorio original:

https://github.com/Juan2005855/Juan

La versión funcional consolidada corresponde al commit `64354bb6d2b82f812ea2f8d0b2460d923c625b59`.

El repositorio de integración y entrega es:

https://github.com/sergioalexandercastro/Axios

La integración se organiza mediante las ramas `feature/motor-linguistico` y `feature/persistencia-cli`, con revisión mediante pull requests hacia `develop` y posterior preparación de la versión de entrega.

Durante la integración de persistencia e interfaz se verificaron los 31 archivos del proyecto, la compilación con Zig 0.14.1 y la ejecución satisfactoria de las 188 pruebas automatizadas.

El historial original conserva la autoría, las fechas y las modificaciones de las actividades de desarrollo.

## DOC-01 — Arquitectura y justificación

- Fecha de preparación documental: 2026-12-04.
- Responsable de integración: Sergio Castro.
- Base: implementación existente, iniciada por Juan Pablo y fortalecida mediante AXF-01 a AXF-12.
- Cambio: ampliación de la sección 1 de la memoria técnica e incorporación del diagrama SVG de arquitectura, elaborado con asistencia de ChatGPT a partir del código fuente.
- Motivo: atender la solicitud docente de incluir diagrama, explicación y justificación arquitectónica.
- Verificación de preparación: contraste estático con los módulos Zig y conservación de las secciones posteriores de la memoria. La comparación local del código funcional devolvió 0 y `git diff --cached --check` no reportó errores; commit `87f6692` realizado por Sergio Castro.
- Alcance: exclusivamente documental; no se modifican código, datos ni pruebas.

## DOC-02 — Diagrama de clases y relaciones

- Fecha de preparación documental: 2026-12-04.
- Responsable de integración: Sergio Castro.
- Cambio: incorporación de la sección 1.7 y del diagrama SVG de estructuras, elaborado con asistencia de ChatGPT a partir de las declaraciones reales de Zig.
- Motivo: atender el requisito docente de diagrama de clases y explicar las relaciones sin introducir clases inexistentes.
- Verificación de preparación: contraste de campos, tipos, operaciones y dependencias con el código fuente; comparación local del código funcional con resultado 0, comprobación de espacios sin errores y commit `28320fc` realizado por Sergio Castro.
- Alcance: exclusivamente documental.

## DOC-03 — Diagramas técnicos

- Fecha de preparación: 2026-12-04.
- Responsable de integración: Sergio Castro.
- Cambio: ocho gráficos SVG en sustitución de los bloques Mermaid de la memoria, con asistencia de ChatGPT.
- Motivo: facilitar la lectura directa de los diagramas y completar la evolución de pruebas hasta AXF-12.
- Verificación: generación de SVG y contraste con los diagramas existentes; modelo relacional obtenido del esquema SQL. Comparación local del código funcional con resultado 0; diez SVG incorporados en el commit `6955a88`. La comprobación de espacios detectó finales de línea en el gráfico de pruebas, corregidos en DOC-04.
- Alcance: exclusivamente documental.


## DOC-04 — Consolidación de pruebas y decisiones

- Fecha de preparación: 2026-12-04.
- Responsable de integración: Sergio Castro.
- Cambio: matriz de 33 decisiones, registro de verificaciones por actividad, unificación de pies de figura y limpieza de espacios finales del gráfico de pruebas.
- Motivo: facilitar la trazabilidad exigida por el docente sin atribuir ejecuciones iniciales no identificadas.
- Verificación: contraste documental con la bitácora y el registro histórico; comparación con origin/develop y comprobación de espacios con código 0, diez figuras numeradas correctamente y commit `dec9311`. No se ejecutaron nuevas pruebas funcionales durante esta actividad.
- Alcance: exclusivamente documental.

## DOC-05 — Declaración de IA y revisión documental final

- Fecha de preparación: 2026-12-04.
- Responsable de integración: Sergio Castro.
- Cambio: declaración ampliada de Claude, ChatGPT y Codex, índice de documentación y revisión de entregables en README.
- Motivo: declarar el alcance real de la asistencia y facilitar la revisión docente.
- Verificación de preparación: revisión de documentos y referencias a los diez diagramas. El 2026-12-04 Sergio Castro verificó los diez SVG y sus referencias, la ausencia de cambios funcionales respecto de origin/develop y la compilación con Zig 0.14.1 (3/3 pasos exitosos). Se ejecutaron 188/188 pruebas satisfactorias, 52 pares sin fallos, 45 traducciones autorizadas, 7 retenidas correctamente y 20000 conversiones numéricas sin fallos. Los códigos de compilación, pruebas y comprobación documental fueron 0. El commit y los pull requests quedan pendientes.
- Alcance: exclusivamente documental.
