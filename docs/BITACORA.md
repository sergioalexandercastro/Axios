# Bitácora de decisiones — Proyecto Axios

Cada entrada: **problema**, **opciones**, **decisión**, **prueba**. Las fechas son las del trabajo del equipo

Las pruebas se refieren a `pruebas/pares.txt` (P#n = línea n de pares, sin contar comentarios) o a `src/pruebas.zig`.

| # | Fecha | Tema |
|---|---|---|
| D-01 | 2026-11-11 | Lenguaje y motor de BD |
| D-02 | 2026-11-11 | Todo el conocimiento en la BD; formato de archivos |
| D-03 | 2026-11-11 | Kethari cuenta en base 6 |
| D-04 | 2026-11-11 | La palabra «seis» y la inconsistencia de `sab` |
| D-05 | 2026-11-12 | `anul` / `anir` |
| D-06 | 2026-11-12 | Ambigüedad estructural pronombre + sustantivo |
| D-07 | 2026-11-12 | Qué partícula usar en Ozh |
| D-08 | 2026-11-12 | Papeles del interrogativo en Ozh y en Kethari |
| D-09 | 2026-11-12 | `teka` vs `vael` (tierra / planeta) |
| D-10 | 2026-11-12 | Sujeto omitido |
| D-11 | 2026-11-12 | «su» |
| D-12 | 2026-11-12 | Preguntas sin signos |
| D-13 | 2026-11-12 | Ambigüedad de formas verbales sin tilde |
| D-14 | 2026-11-13 | Posición de número y poseedor |
| D-15 | 2026-11-13 | Plural en Ozh |
| D-16 | 2026-11-13 | Palabras desconocidas: se retienen |
| D-17 | 2026-11-13 | Una lengua válida y la otra no |
| D-18 | 2026-11-13 | «un/una»: artículo o número |
| D-19 | 2026-11-13 | «cuántos» en Ozh |
| D-20 | 2026-11-13 | Corrector: umbrales y empates |
| D-21 | 2026-11-17 | Texto después del signo de pregunta |
| D-22 | 2026-11-18 | Directiva CORRECCION de la semana 2 |
| D-23 | 2026-11-30 | Reconocimiento sintáctico mediante plantillas externas |
| D-24 | 2026-11-30 | Validación estricta y segura de cantidades numéricas |
| D-25 | 2026-12-01 | Versionamiento temporal del conocimiento lingüístico |
| D-26 | 2026-12-01 | Trazabilidad de traducciones por lengua y fase |
| D-27 | 2026-12-01 | Procedencia y evidencias del conocimiento léxico |
| D-28 | 2026-12-01 | Configuración del corrector y conservación de metadatos lingüísticos |
| D-29 | 2026-12-01 | Concordancia morfosintáctica y coherencia de la representación intermedia |
| D-30 | 2026-12-01 | Procesamiento transaccional, recuperación y autorización histórica |
| D-31 | 2026-12-01 | Desambiguación ortográfica y regresión lingüística integral |
| D-32 | 2026-12-01 | Actualización de la gramática, autómatas y documentación técnica |
| D-33 | 2026-12-01 | Externalización de reglas del español y ampliación morfológica |

## Matriz consolidada de decisiones y pruebas

La fecha corresponde a la decisión registrada originalmente, no necesariamente al día de ejecución de cada prueba. Juan Pablo realizó la implementación inicial y parte de las primeras pruebas, según la información aportada por el equipo; no se dispone de identificación individual de esas ejecuciones ni de una cantidad exacta confirmada. Las verificaciones posteriores se atribuyen a Sergio Castro según el registro de desarrollo. Las referencias P# conservan la numeración original. La columna motivo resume la justificación explícita o, cuando no existe, el problema documentado. Las entradas históricas se conservan debajo de la matriz; las decisiones posteriores pueden actualizar las anteriores.

| ID | Fecha de decisión | Responsable de etapa | Decisión | Motivo | Responsable de prueba | Prueba o evidencia registrada |
|---|---|---|---|---|---|---|
| D-01 | 2026-11-11 | Juan Pablo (etapa inicial) | (a). El enunciado permite SQLite; `build.zig` enlaza `libsqlite3` o compila `vendor/sqlite3.c`. | el lenguaje asignado es Zig; no existe almacenamiento propio como DETS/Mnesia. | No individualizado | `zig build test` abre una BD `:memory:` y ejecuta todo el camino. |
| D-02 | 2026-11-11 | Juan Pablo (etapa inicial) | (c). Incluso las plantillas de orden de las oraciones (`orden.afirmativa = S O V`, `T N V P S O`), los afijos, las partículas, las terminaciones verbales del español y los números están en tablas. Axios no definió el formato del archivo de señales: se aceptan `SENAL\|día\|voz\|transcripción\|salida` y la forma corta `día\|voz\|transcripción\|salida`. | el léxico y las reglas no pueden estar en el código (§5.2) y deben poder corregirse sin recompilar (§2, rúbrica 15 y 17). | No individualizado | carga y actualización de conocimiento mediante archivos externos, conservación de versiones anteriores y modificación de plantillas gramaticales sin recompilar (D-23). |
| D-03 | 2026-11-11 | Juan Pablo (etapa inicial) | (c). Regla `kethari.numero.base = 6` en la BD; el generador convierte y el validador lee con la misma base. 9999 = `ti-ti-mok-ti-mok-sel`. Si una lengua no tiene un dígito necesario, el generador falla (no inventa). | el manual solo da los dígitos 0–5 de Kethari y dice que no hay palabra para 6–9, pero la señal del día 3 dice `ra-sel kumesh` = «quince naves». | No individualizado | P#11 (15), P#14 (6), P#15 (2015), P#16 (9999); test «Levenshtein, números y normalizador». |
| D-04 | 2026-11-11 | Juan Pablo (etapa inicial) | no se interpreta nada fuera del manual: ambas son cifras del sistema numérico de cada lengua. Se deja constancia para Axios: el decodificador está traduciendo cantidades, no una palabra «seis». Si Axios corrige la tabla, `cargar` lo incorpora. | el expediente dice que ninguna voz ha dicho «seis», pero el registro tiene `ti-vo` (Kethari, 1·6+0) y `sab` (Ozh, dígito 6 del manual). La «salida del decodificador» escribió «seis». | No individualizado | Sin prueba individual consignada. |
| D-05 | 2026-11-12 | Juan Pablo (etapa inicial) | dos sentidos en el léxico (`excl`/`incl`) y una regla `es.sentido.nosotros = excl`, **modificable con `cargar`** sin recompilar. Cada uso emite un aviso. No se afirma que la hipótesis sea cierta. | dos palabras para «nosotros»; lingüística no se pone de acuerdo. | No individualizado | P#5, P#13, P#14 (excl); cambiar la regla a `incl` produce `anul`. |
| D-06 | 2026-11-12 | Juan Pablo (etapa inicial) | (c). La frase se aprueba y se marca «estructura ambigua» en el detalle; la ambigüedad es del manual, no del sistema. | en Kethari «`ul vael`» es «tu planeta» (poseedor delante) y «`an dahl thal`» es «yo agua querer» (sujeto + objeto): la misma estructura. | No individualizado | P#9 (`dor ulesh vael mi ka`), P#18. |
| D-07 | 2026-11-12 | Juan Pablo (etapa inicial) | (c), como reglas `particula.pasado/presente/futuro`. El validador acepta cualquiera de las tres (la regla del manual) pero el generador usa la de la tabla. Es una hipótesis estadística con 7 observaciones; **se anota como riesgo** para la sustentación. | el manual solo dice que va una de `zi` / `mar` / `tho`; las señales no explican cuál. | No individualizado | P#2 (futuro/tho), P#3 (pasado/zi), P#1 (presente/mar). |
| D-08 | 2026-11-12 | Juan Pablo (etapa inicial) | (b), la misma convención en generador-lector (validador). Si la pregunta real no encaja (ej. «¿A quién ve la nave?»), la relectura no coincide, el validador **no la aprueba** y se explica. | en Ozh el interrogativo va al final y el sujeto es la primera casilla después de la partícula: «`ʔadra mar vesh wis`» no dice si `wis` es sujeto u objeto. En Kethari «`kel ul thal ka`» tampoco. | No individualizado | P#3, P#4, P#19, P#20, P#21; test «el validador rechaza frases inválidas». |
| D-09 | 2026-11-12 | Juan Pablo (etapa inicial) | el analizador léxico conserva la mayúscula. «Tierra» (no inicial) → planeta; «tierra» en un texto que sí usa mayúsculas → suelo; texto sin ninguna mayúscula → **ambigua: se retiene** y se pide escribirla con mayúscula (una palabra equivocada puede sonar a amenaza). | «tierra» es suelo/lugar (`teka`) o el planeta (`vael`); el normalizador borra la mayúscula que distingue «Tierra». | No individualizado | P#24, P#25, P#26. |
| D-10 | 2026-11-12 | Juan Pablo (etapa inicial) | se deduce de la persona del verbo con reglas en la BD: 1.ª sing. → yo; 2.ª → tú; 3.ª sing. → usted; 1.ª pl. → nosotros; 3.ª pl. → **ustedes** (las preguntas van dirigidas a ellos). Cada uso genera un aviso. | Recuperar el sujeto implícito mediante la persona y el número verbal cuando no existe un pronombre explícito. | No individualizado | P#1, P#7, P#22, P#35, P#45. |
| D-11 | 2026-11-12 | Juan Pablo (etapa inicial) | `su(s)` → *ustedes* (regla en `es_funcional`), con aviso de que es ambiguo (él/ella/ellos/ustedes). | Establecer una interpretación contextual del posesivo ambiguo e informar al usuario sobre las interpretaciones alternativas. | No individualizado | P#9, P#40. |
| D-12 | 2026-11-12 | Juan Pablo (etapa inicial) | si hay interrogativo (qué, cuándo…) o signo, es pregunta; sin ninguno se trata como afirmación y se avisa. (Una pregunta de sí/no sin signos es indistinguible de una afirmación: se anota como limitación.) | Distinguir preguntas y afirmaciones mediante evidencia interrogativa explícita y advertir cuando no sea posible diferenciarlas. | No individualizado | P#5 vs P#6, P#29. |
| D-13 | 2026-11-12 | Juan Pablo (etapa inicial) | se conservan todas las lecturas ordenadas por la presencia de tilde y se elige la que concuerda con el sujeto; sin información, presente. Se avisa. | `envio` = envío (presente) o envió (pasado); `-amos`/`-imos` presente o pretérito. | No individualizado | P#3 (concuerda con «quién»), P#43 (con tilde: pasado). |
| D-14 | 2026-11-13 | Juan Pablo (etapa inicial) | Kethari `poseedor número sustantivo`; Ozh `número sustantivo poseedor` (cada regla por separado en la BD). Sin evidencia en las señales: riesgo anotado. | el manual da número antes del sustantivo y poseedor antes (Kethari) / después (Ozh), pero no el orden entre los dos. | No individualizado | Sin prueba individual consignada. |
| D-15 | 2026-11-13 | Juan Pablo (etapa inicial) | se usa el sustantivo singular (como en la señal del día 1). Limitación aceptada y documentada. | Ozh no tiene plural; «naves» sin número pierde la cantidad. | No individualizado | P#10, P#27. |
| D-16 | 2026-11-13 | Juan Pablo (etapa inicial) | toda palabra sin entrada (léxico, función, morfología o número) detiene la traducción; la pregunta se **registra como retenida** con la lista de palabras y sus posiciones. Nunca se aproxima con un sinónimo. | «No traduzcan nada que no entiendan». | No individualizado | P#12, P#34, P#36, P#42. |
| D-17 | 2026-11-13 | Juan Pablo (etapa inicial) | estado `parcial`: solo se muestra la lengua aprobada y se explica la otra. Condición 1 se cumple (respuesta + explicación). | Conservar la traducción válida y explicar el fallo de la otra lengua sin autorizar una transmisión incompleta. | No individualizado | Sin prueba individual consignada. |
| D-18 | 2026-11-13 | Juan Pablo (etapa inicial) | `un/una` solo cuentan como número cuando forman parte de una cantidad más larga («veintiún», «mil un»); sueltos son artículos (en Kethari y Ozh no hay artículos). | Evitar que los artículos indefinidos se interpreten como cantidades numéricas y alteren el significado original. | No individualizado | Sin prueba individual consignada. |
| D-19 | 2026-11-13 | Juan Pablo (etapa inicial) | el sustantivo queda en su casilla y `wak` va al final (se cumple la regla literal). En Kethari, `kai` ocupa el lugar del número y encabeza la frase. | la regla dice «el interrogativo va al final»; ¿`wak` va pegado al sustantivo? | No individualizado | P#8, P#19. |
| D-20 | 2026-11-13 | Juan Pablo (etapa inicial) | distancia 1 para palabras de hasta 5 letras, 2 para las más largas, mínimo 3 letras; nunca se toca una palabra válida; **un empate entre candidatos no se corrige** (se deja la palabra y se retiene). `navez` empata entre `nave` y `naves` → no se corrige, `nabes` sí. | Corregir errores ortográficos de forma conservadora, preservando palabras válidas y evitando correcciones ambiguas. | No individualizado | P#27, P#28. |
| D-21 | 2026-11-17 | Juan Pablo (etapa inicial) | (c). Es la más segura: no se transmite una pregunta incompleta y se pide enviar una sola pregunta por mensaje (BNF: `<oracion> <PREGUNTA>* FIN`). | el parser se detenía en el `?` y descartaba en silencio lo que venía después («¿Cuántas naves llegaron? mil doscientas» se traducía sin «mil doscientas»), contra la condición 1 y la regla de no perder información. | No individualizado | par «¿Cuántas naves llegaron? mil doscientas» → retenida. |
| D-22 | 2026-11-18 | Juan Pablo (etapa inicial) | (c), en `carga.zig`; el generador no emite una palabra vacía: esa lengua queda «no se transmite» y la pregunta pasa a `parcial` (condición 3). `palabra teka` y `historial` conservan la versión anterior con su fecha de cierre; cargar el mismo archivo dos veces no duplica nada. | `senales_semana2.txt` trae `CORRECCION\|kethari\|teka\|tierra\|territorio reclamado`, formato que el cargador no conocía (la ignoraba). La corrección dice que `teka` ya no significa «tierra» en Kethari, pero no dice nada de Ozh ni da una palabra Ozh para «territorio reclamado». | No individualizado | `src/pruebas.zig` «semana 2…»: 6 señales nuevas, 1 corrección, «¿Dónde está la tierra?» → parcial (Ozh `mak`). |
| D-23 | 2026-11-30 | Sergio Castro | (c). Se implementó el reconocimiento recursivo de casillas, la validación individual de sintagmas y la reconstrucción de papeles gramaticales. Las posiciones nominales se consultan en la configuración externa y se rechazan las plantillas inválidas. Se mantienen las convenciones de desambiguación de D-06 y D-08. | el generador consultaba las plantillas almacenadas en SQLite, pero el validador mantenía restricciones de orden escritas directamente en el código. Una modificación del conocimiento podía producir traducciones incompatibles con el analizador. | Sergio Castro (verificación de actividad) | actualización de plantillas afirmativas e interrogativas en ambas lenguas, carga de reglas mediante un archivo externo, conservación del significado, rechazo del orden anterior y recarga sin duplicados. Resultado: 18 pruebas automáticas aprobadas y 52 pares de regresión sin fallos. |
| D-24 | 2026-11-30 | Sergio Castro | Se adoptó la tercera alternativa. Las bases numéricas y el límite permitido se consultan desde el conocimiento vigente. Las conversiones rechazan configuraciones inválidas, cantidades fuera de rango, dígitos desconocidos y representaciones malformadas. | Esta solución conserva las interfaces existentes, evita resultados numéricos incorrectos y permite actualizar la configuración sin recompilar el sistema. | Sergio Castro (verificación de actividad) | 24 pruebas automáticas aprobadas, 52 pares de regresión sin fallos, 20.000 conversiones exhaustivas de ida y vuelta y 13 valores numéricos de referencia comprobados en ambas lenguas. |
| D-25 | 2026-12-01 | Sergio Castro | Incorporar revisiones consecutivas, intervalos de vigencia para el léxico y las reglas, instantáneas del conocimiento auxiliar y una referencia a la revisión utilizada por cada pregunta. | Garantizar la evolución del conocimiento sin recompilación, conservar los significados históricos y proporcionar una referencia verificable al contexto utilizado durante cada traducción. | Sergio Castro (verificación de actividad) | 51 pruebas automatizadas aprobadas, 52 pares lingüísticos sin fallos y 30 verificaciones satisfactorias de auditoría. Se comprobó la corrección oficial de `teka`, la conservación de las versiones anteriores y la recarga de los archivos oficiales sin nuevas revisiones. |
| D-26 | 2026-12-01 | Sergio Castro | Se adoptó la tercera alternativa. Se implementó el registro independiente de consultas léxicas y gramaticales durante la generación y validación de Kethari y Ozh. | La solución permite identificar el conocimiento consultado durante cada traducción, conservar su contexto histórico y mantener la independencia de los generadores y validadores sin modificar las reglas lingüísticas del manual. | Sergio Castro (verificación de actividad) | Doce pruebas adicionales de trazabilidad aprobadas, 63 pruebas automatizadas satisfactorias, 52 pares lingüísticos sin fallos y 20.000 conversiones numéricas de ida y vuelta verificadas. |
| D-27 | 2026-12-01 | Sergio Castro | Se adoptó la tercera alternativa. Se incorporó una estructura de evidencias léxicas que relaciona las equivalencias con su origen documental, señal, revisión y grado de certeza. | La solución permite consultar el respaldo documental del conocimiento, distinguir las declaraciones explícitas de las asociaciones interpretativas y conservar la procedencia histórica sin inventar información. | Sergio Castro (verificación de actividad) | Once pruebas automatizadas adicionales, 74 pruebas acumuladas aprobadas, 52 pares lingüísticos sin fallos, 14 verificaciones satisfactorias de correcciones consecutivas y 28 verificaciones satisfactorias de migración. |
| D-28 | 2026-12-01 | Sergio Castro | (c). Se eliminaron los valores predeterminados del corrector y se incorporó una representación corregida que conserva la procedencia de los tokens. Se mantienen las palabras válidas, se rechazan las sustituciones ambiguas y se impide reemplazar un token individual por una expresión compuesta. Las cantidades reconocidas después de una corrección se procesan conservando sus referencias originales. | la corrección ortográfica no debe eliminar información relevante para el análisis lingüístico ni introducir palabras mediante decisiones ambiguas. La configuración externa permite ajustar los umbrales sin recompilar el sistema. | Sergio Castro (verificación de actividad) | 29 nuevas pruebas automatizadas de normalización, reconocimiento léxico, corrección ortográfica e integración. La ejecución acumulada obtuvo 103/103 pruebas aprobadas, 52/52 pares lingüísticos y 20.000 conversiones numéricas de ida y vuelta sin fallos. |
| D-29 | 2026-12-01 | Sergio Castro | (c). Se fortaleció el reconocimiento morfológico mediante la validación de sus características y el tratamiento de formas irregulares. El parser comprueba la concordancia entre sujeto y verbo y restaura el estado de las alternativas descartadas. La representación textual incorpora los determinantes negativos reconocidos durante el análisis. | las interpretaciones morfológicas inválidas, las discordancias gramaticales y los efectos de alternativas sintácticas descartadas pueden producir interpretaciones incompatibles con el significado de la oración. Además, la representación textual del árbol debe conservar los atributos semánticos reconocidos. | Sergio Castro (verificación de actividad) | 31 pruebas automatizadas de AXF-08, incluyendo la verificación de coherencia entre las formas conjugadas del vocabulario y las interpretaciones morfológicas. La ejecución acumulada obtuvo 134/134 pruebas aprobadas y 52/52 pares lingüísticos sin fallos. |
| D-30 | 2026-12-01 | Sergio Castro | conservar inicialmente la pregunta original y ejecutar el procesamiento posterior dentro de una transacción SQLite. Incorporar el estado `error`, verificar las operaciones de escritura y establecer el estado final después de almacenar los resultados. | evitar la autorización de transmisiones incompletas, conservar el historial y permitir la recuperación del sistema después de fallos técnicos. | Sergio Castro (verificación de actividad) | 20 pruebas automatizadas específicas de AXF-09. La ejecución acumulada obtuvo 154/154 pruebas aprobadas, 52/52 pares lingüísticos sin fallos y 44/44 comprobaciones aprobadas en la auditoría integral de procesamiento, recuperación y autorización histórica. |
| D-31 | 2026-12-01 | Sergio Castro | utilizar la información de acentuación y el contexto sintáctico para distinguir las interpretaciones pronominales, los artículos y los posesivos. Conservar la distinción entre artículos indefinidos y cantidades explícitas y verificar las construcciones copulativas con sujeto explícito. | la normalización debe facilitar el reconocimiento léxico sin eliminar la información necesaria para recuperar el significado de la oración. La interpretación sintáctica debe conservar los atributos semánticos requeridos por los generadores. | Sergio Castro (verificación de actividad) | incorporación de dieciocho pruebas automatizadas de regresión, incluyendo la configuración externa del sentido inclusivo y exclusivo de nosotros y la interpretación de las veinte señales oficiales con transcripción. |
| D-32 | 2026-12-01 | Sergio Castro | actualizar la memoria técnica y el comentario de la gramática BNF de `src/parser.zig`, conservando la documentación y las decisiones anteriores que continúan siendo válidas. | mantener la correspondencia entre el código fuente, la gramática documentada, los autómatas, el modelo de datos y los resultados de verificación, evitando documentos redundantes. | Sergio Castro (verificación de actividad) | comparación de las entidades documentadas con las tablas de `src/esquema.sql`, revisión de la estructura Markdown y comprobación de la suite automatizada mediante Zig 0.14.1. |
| D-33 | 2026-12-01 | Sergio Castro | incorporar las reglas complementarias del español mediante un archivo externo y ampliar los atributos morfológicos de la representación intermedia. | separar la configuración lingüística de los procedimientos de reconocimiento permite actualizar las reglas soportadas sin recompilar el ejecutable. La ampliación de los atributos morfológicos permite representar explícitamente las características verbales requeridas por el proyecto. | Sergio Castro (verificación de actividad) | dieciséis pruebas automatizadas adicionales, 188 pruebas acumuladas aprobadas, 52 pares lingüísticos sin fallos, 20.000 conversiones numéricas satisfactorias y conservación de las 21 señales oficiales. |

---
### D-01 Lenguaje y motor de BD
- **Problema:** el lenguaje asignado es Zig; no existe almacenamiento propio como DETS/Mnesia.
- **Opciones:** (a) SQLite por la ABI de C (`@cImport`); (b) formato de archivo propio; (c) JSON.
- **Decisión:** (a). El enunciado permite SQLite; `build.zig` enlaza `libsqlite3` o compila `vendor/sqlite3.c`.
- **Prueba:** `zig build test` abre una BD `:memory:` y ejecuta todo el camino.

### D-02 Todo el conocimiento en la BD; formato de archivos
- **Problema:** el léxico y las reglas no pueden estar en el código (§5.2) y deben poder corregirse sin recompilar (§2, rúbrica 15 y 17).
- **Opciones:** (a) código con tablas `const`; (b) un archivo por tipo de dato; (c) un único formato de directivas `LEX|…`, `REGLA|…`, `SENAL|…`.
- **Decisión:** (c). Incluso las plantillas de orden de las oraciones (`orden.afirmativa = S O V`, `T N V P S O`), los afijos, las partículas, las terminaciones verbales del español y los números están en tablas. Axios no definió el formato del archivo de señales: se aceptan `SENAL|día|voz|transcripción|salida` y la forma corta `día|voz|transcripción|salida`.
- **Prueba:** carga y actualización de conocimiento mediante archivos externos, conservación de versiones anteriores y modificación de plantillas gramaticales sin recompilar (D-23).

### D-03 Kethari cuenta en base 6
- **Problema:** el manual solo da los dígitos 0–5 de Kethari y dice que no hay palabra para 6–9, pero la señal del día 3 dice `ra-sel kumesh` = «quince naves».
- **Opciones:** (a) Kethari no puede expresar ≥ 6 → rechazar; (b) cadena de cifras decimales; (c) base 6: `ra-sel` = 2·6+3 = 15 ✓ y `ti-vo` = 1·6+0 = 6 ✓ (día 7, «seis ciclos»).
- **Decisión:** (c). Regla `kethari.numero.base = 6` en la BD; el generador convierte y el validador lee con la misma base. 9999 = `ti-ti-mok-ti-mok-sel`. Si una lengua no tiene un dígito necesario, el generador falla (no inventa).
- **Prueba:** P#11 (15), P#14 (6), P#15 (2015), P#16 (9999); test «Levenshtein, números y normalizador».

### D-04 La palabra «seis» y la inconsistencia de `sab`
- **Problema:** el expediente dice que ninguna voz ha dicho «seis», pero el registro tiene `ti-vo` (Kethari, 1·6+0) y `sab` (Ozh, dígito 6 del manual). La «salida del decodificador» escribió «seis».
- **Decisión:** no se interpreta nada fuera del manual: ambas son cifras del sistema numérico de cada lengua. Se deja constancia para Axios: el decodificador está traduciendo cantidades, no una palabra «seis». Si Axios corrige la tabla, `cargar` lo incorpora.

### D-05 `anul` / `anir`
- **Problema:** dos palabras para «nosotros»; lingüística no se pone de acuerdo.
- **Opciones:** (a) elegir una fija en el código; (b) emitir siempre las dos; (c) hipótesis por las señales: `anir` (= an+ir, «nosotros sin ustedes») aparece donde hay oposición a «ustedes» (días 1 y 4); `anul` (= an+ul, «nosotros contigo») en estados compartidos (días 2 y 7).
- **Decisión:** dos sentidos en el léxico (`excl`/`incl`) y una regla `es.sentido.nosotros = excl`, **modificable con `cargar`** sin recompilar. Cada uso emite un aviso. No se afirma que la hipótesis sea cierta.
- **Prueba:** P#5, P#13, P#14 (excl); cambiar la regla a `incl` produce `anul`.

### D-06 Ambigüedad estructural pronombre + sustantivo
- **Problema:** en Kethari «`ul vael`» es «tu planeta» (poseedor delante) y «`an dahl thal`» es «yo agua querer» (sujeto + objeto): la misma estructura.
- **Opciones:** (a) decidir por una heurística; (b) rechazar toda frase ambigua (casi todas); (c) el validador calcula **todas** las lecturas posibles y exige que la pretendida esté entre ellas.
- **Decisión:** (c). La frase se aprueba y se marca «estructura ambigua» en el detalle; la ambigüedad es del manual, no del sistema.
- **Prueba:** P#9 (`dor ulesh vael mi ka`), P#18.

### D-07 Qué partícula usar en Ozh
- **Problema:** el manual solo dice que va una de `zi` / `mar` / `tho`; las señales no explican cuál.
- **Opciones:** (a) siempre `mar` (la única atestiguada en preguntas); (b) elegir al azar; (c) mirar los datos: pasado → `zi` (2 de 2), presente → `mar` (3 de 4), futuro → `tho` (1 de 1).
- **Decisión:** (c), como reglas `particula.pasado/presente/futuro`. El validador acepta cualquiera de las tres (la regla del manual) pero el generador usa la de la tabla. Es una hipótesis estadística con 7 observaciones; **se anota como riesgo** para la sustentación.
- **Prueba:** P#2 (futuro/tho), P#3 (pasado/zi), P#1 (presente/mar).

### D-08 Papeles del interrogativo
- **Problema:** en Ozh el interrogativo va al final y el sujeto es la primera casilla después de la partícula: «`ʔadra mar vesh wis`» no dice si `wis` es sujeto u objeto. En Kethari «`kel ul thal ka`» tampoco.
- **Opciones:** (a) prohibir; (b) convención: `qué` = objeto; `quién`/`cuántos X` = sujeto salvo que el otro sintagma sea un pronombre (entonces el interrogativo es el objeto); (c) añadir marcas inventadas (prohibido).
- **Decisión:** (b), la misma convención en generador-lector (validador). Si la pregunta real no encaja (ej. «¿A quién ve la nave?»), la relectura no coincide, el validador **no la aprueba** y se explica.
- **Prueba:** P#3, P#4, P#19, P#20, P#21; test «el validador rechaza frases inválidas».

### D-09 `teka` vs `vael` para «tierra»
- **Problema:** «tierra» es suelo/lugar (`teka`) o el planeta (`vael`); el normalizador borra la mayúscula que distingue «Tierra».
- **Decisión:** el analizador léxico conserva la mayúscula. «Tierra» (no inicial) → planeta; «tierra» en un texto que sí usa mayúsculas → suelo; texto sin ninguna mayúscula → **ambigua: se retiene** y se pide escribirla con mayúscula (una palabra equivocada puede sonar a amenaza).
- **Prueba:** P#24, P#25, P#26.

### D-10 Sujeto omitido
- **Decisión:** se deduce de la persona del verbo con reglas en la BD: 1.ª sing. → yo; 2.ª → tú; 3.ª sing. → usted; 1.ª pl. → nosotros; 3.ª pl. → **ustedes** (las preguntas van dirigidas a ellos). Cada uso genera un aviso.
- **Prueba:** P#1, P#7, P#22, P#35, P#45.

### D-11 «su»
- **Decisión:** `su(s)` → *ustedes* (regla en `es_funcional`), con aviso de que es ambiguo (él/ella/ellos/ustedes). **Prueba:** P#9, P#40.

### D-12 Preguntas sin signos
- **Decisión:** si hay interrogativo (qué, cuándo…) o signo, es pregunta; sin ninguno se trata como afirmación y se avisa. (Una pregunta de sí/no sin signos es indistinguible de una afirmación: se anota como limitación.) **Prueba:** P#5 vs P#6, P#29.

### D-13 Formas verbales sin tilde
- **Problema:** `envio` = envío (presente) o envió (pasado); `-amos`/`-imos` presente o pretérito.
- **Decisión:** se conservan todas las lecturas ordenadas por la presencia de tilde y se elige la que concuerda con el sujeto; sin información, presente. Se avisa.
- **Prueba:** P#3 (concuerda con «quién»), P#43 (con tilde: pasado).

### D-14 Posición de número y poseedor
- **Problema:** el manual da número antes del sustantivo y poseedor antes (Kethari) / después (Ozh), pero no el orden entre los dos.
- **Decisión:** Kethari `poseedor número sustantivo`; Ozh `número sustantivo poseedor` (cada regla por separado en la BD). Sin evidencia en las señales: riesgo anotado.

### D-15 Plural en Ozh
- **Problema:** Ozh no tiene plural; «naves» sin número pierde la cantidad.
- **Decisión:** se usa el sustantivo singular (como en la señal del día 1). Limitación aceptada y documentada. **Prueba:** P#10, P#27.

### D-16 Palabras desconocidas
- **Problema:** «No traduzcan nada que no entiendan».
- **Decisión:** toda palabra sin entrada (léxico, función, morfología o número) detiene la traducción; la pregunta se **registra como retenida** con la lista de palabras y sus posiciones. Nunca se aproxima con un sinónimo. **Prueba:** P#12, P#34, P#36, P#42.

### D-17 Una lengua válida y la otra no
- **Decisión:** estado `parcial`: solo se muestra la lengua aprobada y se explica la otra. Condición 1 se cumple (respuesta + explicación).

### D-18 «un/una»
- **Decisión:** `un/una` solo cuentan como número cuando forman parte de una cantidad más larga («veintiún», «mil un»); sueltos son artículos (en Kethari y Ozh no hay artículos).

### D-19 «cuántos» en Ozh
- **Problema:** la regla dice «el interrogativo va al final»; ¿`wak` va pegado al sustantivo?
- **Decisión:** el sustantivo queda en su casilla y `wak` va al final (se cumple la regla literal). En Kethari, `kai` ocupa el lugar del número y encabeza la frase. **Prueba:** P#8, P#19.

### D-20 Corrector
- **Decisión:** distancia 1 para palabras de hasta 5 letras, 2 para las más largas, mínimo 3 letras; nunca se toca una palabra válida; **un empate entre candidatos no se corrige** (se deja la palabra y se retiene). `navez` empata entre `nave` y `naves` → no se corrige, `nabes` sí. **Prueba:** P#27, P#28.

**Actualización D-20 (2026-11-17):** al compilar se halló que el vocabulario del corrector incluía formas regulares inexistentes de verbos irregulares (`queren`), lo que creaba empates falsos. Ahora se omite la forma regular cuando el verbo tiene una forma irregular para la misma casilla (`morfo.formas`). Aun así «quiren» sigue siendo un empate real entre `quieren` y `quien` (ambas a distancia 1): **no se corrige y se retiene**, porque una palabra equivocada puede sonar a amenaza. Prueba: P «¿Qué quiren ustedes?» → retenida; «¿Qué quieeren ustedes?» → se corrige a `quieren`.

### D-21 Texto después del signo de pregunta
- **Problema:** el parser se detenía en el `?` y descartaba en silencio lo que venía después («¿Cuántas naves llegaron? mil doscientas» se traducía sin «mil doscientas»), contra la condición 1 y la regla de no perder información.
- **Opciones:** (a) ignorar lo que sigue; (b) traducir cada pregunta del mensaje por separado; (c) retener el mensaje y explicar desde dónde sobra texto.
- **Decisión:** (c). Es la más segura: no se transmite una pregunta incompleta y se pide enviar una sola pregunta por mensaje (BNF: `<oracion> <PREGUNTA>* FIN`).
- **Prueba:** par «¿Cuántas naves llegaron? mil doscientas» → retenida.

### D-22 Directiva CORRECCION (archivo de la semana 2, manual 0.8)
- **Problema:** `senales_semana2.txt` trae `CORRECCION|kethari|teka|tierra|territorio reclamado`, formato que el cargador no conocía (la ignoraba). La corrección dice que `teka` ya no significa «tierra» en Kethari, pero no dice nada de Ozh ni da una palabra Ozh para «territorio reclamado».
- **Opciones:** (a) sobrescribir la fila y perder lo anterior; (b) cambiar solo el significado y arrastrar la palabra Ozh `mak` al nuevo significado (inventaría un dato); (c) cerrar la fila vigente y abrir dos versiones: «tierra (suelo)» queda solo con Ozh `mak` y «territorio reclamado» con Kethari `teka` y Ozh vacío.
- **Decisión:** (c), en `carga.zig`; el generador no emite una palabra vacía: esa lengua queda «no se transmite» y la pregunta pasa a `parcial` (condición 3). `palabra teka` y `historial` conservan la versión anterior con su fecha de cierre; cargar el mismo archivo dos veces no duplica nada.
- **Prueba:** `src/pruebas.zig` «semana 2…»: 6 señales nuevas, 1 corrección, «¿Dónde está la tierra?» → parcial (Ozh `mak`).

### D-23 Reconocimiento sintáctico mediante plantillas externas

- **Responsable:** Sergio Alexander Castro López.
- **Problema:** el generador consultaba las plantillas almacenadas en SQLite, pero el validador mantenía restricciones de orden escritas directamente en el código. Una modificación del conocimiento podía producir traducciones incompatibles con el analizador.
- **Opciones:** (a) conservar las restricciones fijas; (b) utilizar el generador como mecanismo de validación; (c) implementar un reconocimiento sintáctico independiente basado en las plantillas vigentes.
- **Decisión:** (c). Se implementó el reconocimiento recursivo de casillas, la validación individual de sintagmas y la reconstrucción de papeles gramaticales. Las posiciones nominales se consultan en la configuración externa y se rechazan las plantillas inválidas. Se mantienen las convenciones de desambiguación de D-06 y D-08.
- **Prueba:** actualización de plantillas afirmativas e interrogativas en ambas lenguas, carga de reglas mediante un archivo externo, conservación del significado, rechazo del orden anterior y recarga sin duplicados. Resultado: 18 pruebas automáticas aprobadas y 52 pares de regresión sin fallos.

### D-24 — Validación estricta y segura de cantidades numéricas

- **Responsable:** Sergio Alexander Castro López.

**Problema:** La implementación numérica utilizaba valores predeterminados cuando las reglas externas estaban ausentes o eran inválidas. Además, determinadas operaciones aritméticas podían producir desbordamientos y el parser sustituía cantidades no representables por el máximo del tipo `u32`.

**Alternativas consideradas:**

- Mantener las conversiones existentes y comprobar únicamente el límite funcional.
- Ampliar la capacidad del tipo numérico.
- Consultar estrictamente la configuración externa y utilizar operaciones aritméticas comprobadas.

**Decisión:** Se adoptó la tercera alternativa. Las bases numéricas y el límite permitido se consultan desde el conocimiento vigente. Las conversiones rechazan configuraciones inválidas, cantidades fuera de rango, dígitos desconocidos y representaciones malformadas.

El normalizador utiliza aritmética comprobada y el parser rechaza explícitamente las cantidades no representables, sin sustituirlas por valores válidos.

Se estableció una representación canónica de las cantidades alienígenas que no admite ceros iniciales, excepto cuando la cantidad es cero.

**Justificación:** Esta solución conserva las interfaces existentes, evita resultados numéricos incorrectos y permite actualizar la configuración sin recompilar el sistema.

**Verificación:** 24 pruebas automáticas aprobadas, 52 pares de regresión sin fallos, 20.000 conversiones exhaustivas de ida y vuelta y 13 valores numéricos de referencia comprobados en ambas lenguas.

### D-25 — Versionamiento temporal del conocimiento lingüístico

- **Responsable:** Sergio Alexander Castro López.

**Problema:** El almacenamiento de fechas de vigencia no era suficiente para identificar inequívocamente las versiones del conocimiento, reconstruir contextos históricos completos y determinar qué revisión se utilizó durante una traducción.

**Decisión:** Incorporar revisiones consecutivas, intervalos de vigencia para el léxico y las reglas, instantáneas del conocimiento auxiliar y una referencia a la revisión utilizada por cada pregunta.

Las cargas efectivas se ejecutan mediante transacciones SQLite. Las versiones anteriores se conservan y las modificaciones intermedias de una misma revisión se consolidan para evitar intervalos vacíos.

Las fechas se almacenan en UTC con precisión de milisegundos. Los identificadores de revisión permiten distinguir cambios registrados incluso cuando coinciden temporalmente.

**Justificación:** Garantizar la evolución del conocimiento sin recompilación, conservar los significados históricos y proporcionar una referencia verificable al contexto utilizado durante cada traducción.

**Verificación:** 51 pruebas automatizadas aprobadas, 52 pares lingüísticos sin fallos y 30 verificaciones satisfactorias de auditoría. Se comprobó la corrección oficial de `teka`, la conservación de las versiones anteriores y la recarga de los archivos oficiales sin nuevas revisiones.

**Limitaciones:** La restauración deliberada de valores históricos requiere distinguirse de una recarga de información obsoleta. La asociación explícita de señales con versiones léxicas y el detalle de los recursos utilizados por cada lengua se desarrollan en actividades posteriores.

### D-26 — Trazabilidad de traducciones por lengua y fase

- **Responsable:** Sergio Alexander Castro López.

**Problema:** El registro original de traducciones compartía referencias léxicas entre las dos lenguas y almacenaba todas las reglas vigentes, independientemente de si habían sido consultadas. Tampoco diferenciaba los recursos utilizados durante la generación y la validación.

Esta situación dificultaba identificar el conocimiento consultado durante cada traducción y recuperar con precisión los significados históricos asociados al resultado.

**Alternativas consideradas:**

- Conservar el registro general de referencias y utilizar únicamente la revisión de la pregunta.
- Registrar todas las operaciones lingüísticas en un historial detallado de eventos.
- Registrar referencias independientes por lengua y fase, conservando su relación con las versiones históricas del conocimiento.

**Decisión:** Se adoptó la tercera alternativa. Se implementó el registro independiente de consultas léxicas y gramaticales durante la generación y validación de Kethari y Ozh.

Las referencias se consolidan sin duplicados y se almacenan junto con los resultados de cada lengua. Se incorporó un indicador que permite distinguir si el validador fue ejecutado y una versión del formato de trazabilidad.

El historial recupera los valores históricos mediante los identificadores almacenados, sin sustituirlos por los significados vigentes.

Se incorporó una migración idempotente que conserva las traducciones anteriores y distingue los registros que no disponen de información detallada por fases.

**Justificación:** La solución permite identificar el conocimiento consultado durante cada traducción, conservar su contexto histórico y mantener la independencia de los generadores y validadores sin modificar las reglas lingüísticas del manual.

**Verificación:** Doce pruebas adicionales de trazabilidad aprobadas, 63 pruebas automatizadas satisfactorias, 52 pares lingüísticos sin fallos y 20.000 conversiones numéricas de ida y vuelta verificadas.

Se comprobó la conservación histórica de `teka`, la conservación de reglas modificadas, la independencia entre traducciones consecutivas, la persistencia de referencias y el tratamiento de traducciones parciales y preguntas retenidas.

**Limitaciones:** Las referencias identifican recursos consultados, no necesariamente aquellos que determinaron exclusivamente el resultado. Los registros anteriores no permiten reconstruir una separación por fases que no fue almacenada. La asociación explícita entre señales y versiones léxicas se aborda en AXF-06.

### D-27 — Procedencia y evidencias del conocimiento léxico

- **Responsable:** Sergio Alexander Castro López.

**Problema:** El sistema almacenaba las señales y las versiones del conocimiento lingüístico, pero no disponía de relaciones explícitas que permitieran identificar qué señales o documentos respaldaban una equivalencia léxica determinada.

Tampoco diferenciaba las equivalencias declaradas explícitamente de las asociaciones obtenidas mediante el análisis lingüístico.

**Alternativas consideradas:**

- Conservar únicamente el archivo de origen de cada entrada léxica.
- Asociar las señales directamente con las palabras mediante coincidencias textuales.
- Registrar evidencias relacionadas con versiones léxicas concretas, diferenciando su procedencia y grado de certeza.

**Decisión:** Se adoptó la tercera alternativa. Se incorporó una estructura de evidencias léxicas que relaciona las equivalencias con su origen documental, señal, revisión y grado de certeza.

Las asociaciones obtenidas mediante el análisis de señales se clasifican como ambiguas o no verificadas, según los candidatos léxicos identificados. La ambigüedad sintáctica se registra de manera independiente.

Las correcciones explícitas conservan su procedencia y mantienen las equivalencias de la lengua no afectada. Los cambios consecutivos de una misma revisión se registran sin generar intervalos temporales inválidos.

Las bases de datos anteriores se migran conservando sus registros y clasificando las equivalencias recuperadas como evidencias de legado no verificadas.

**Justificación:** La solución permite consultar el respaldo documental del conocimiento, distinguir las declaraciones explícitas de las asociaciones interpretativas y conservar la procedencia histórica sin inventar información.

**Verificación:** Once pruebas automatizadas adicionales, 74 pruebas acumuladas aprobadas, 52 pares lingüísticos sin fallos, 14 verificaciones satisfactorias de correcciones consecutivas y 28 verificaciones satisfactorias de migración.

Se comprobó la recuperación de 90 evidencias de registros anteriores, la conservación de los datos originales, la ausencia de duplicados y la integridad referencial.

**Limitaciones:** Las asociaciones obtenidas mediante el análisis de señales no constituyen confirmaciones lingüísticas independientes. La procedencia histórica que no fue registrada originalmente no puede reconstruirse con certeza. Los significados intermedios de una carga atómica se conservan en el registro de correcciones y no como versiones léxicas vigentes independientes.

### D-28 Configuración del corrector y conservación de metadatos lingüísticos

- **Responsable:** Sergio Alexander Castro López.
- **Problema:** el corrector utilizaba valores predeterminados cuando las reglas externas estaban ausentes o eran inválidas. Además, la normalización posterior a una corrección podía perder las posiciones originales y los atributos de mayúsculas y acentuación necesarios para resolver ambigüedades lingüísticas.
- **Opciones:** (a) conservar los valores predeterminados y normalizar nuevamente el texto corregido; (b) rechazar todas las entradas cuando la configuración del corrector fuera inválida; (c) consultar estrictamente las reglas externas, desactivar las sustituciones automáticas cuando la configuración no fuera válida y conservar los metadatos originales durante la corrección.
- **Decisión:** (c). Se eliminaron los valores predeterminados del corrector y se incorporó una representación corregida que conserva la procedencia de los tokens. Se mantienen las palabras válidas, se rechazan las sustituciones ambiguas y se impide reemplazar un token individual por una expresión compuesta. Las cantidades reconocidas después de una corrección se procesan conservando sus referencias originales.
- **Justificación:** la corrección ortográfica no debe eliminar información relevante para el análisis lingüístico ni introducir palabras mediante decisiones ambiguas. La configuración externa permite ajustar los umbrales sin recompilar el sistema.
- **Prueba:** 29 nuevas pruebas automatizadas de normalización, reconocimiento léxico, corrección ortográfica e integración. La ejecución acumulada obtuvo 103/103 pruebas aprobadas, 52/52 pares lingüísticos y 20.000 conversiones numéricas de ida y vuelta sin fallos.

### D-29 Concordancia morfosintáctica y coherencia de la representación intermedia

- **Responsable:** Sergio Alexander Castro López.
- **Problema:** las interpretaciones morfológicas inválidas, las discordancias gramaticales y los efectos de alternativas sintácticas descartadas pueden producir interpretaciones incompatibles con el significado de la oración. Además, la representación textual del árbol debe conservar los atributos semánticos reconocidos.
- **Opciones:** (a) seleccionar la primera interpretación disponible; (b) admitir interpretaciones aproximadas aunque presenten discordancias; (c) validar las características morfológicas, comprobar la concordancia gramatical y restaurar el estado durante el retroceso sintáctico.
- **Decisión:** (c). Se fortaleció el reconocimiento morfológico mediante la validación de sus características y el tratamiento de formas irregulares. El parser comprueba la concordancia entre sujeto y verbo y restaura el estado de las alternativas descartadas. La representación textual incorpora los determinantes negativos reconocidos durante el análisis.
- **Prueba:** 31 pruebas automatizadas de AXF-08, incluyendo la verificación de coherencia entre las formas conjugadas del vocabulario y las interpretaciones morfológicas. La ejecución acumulada obtuvo 134/134 pruebas aprobadas y 52/52 pares lingüísticos sin fallos.

### D-30 Procesamiento transaccional, recuperación y autorización histórica

- **Responsable:** Sergio Alexander Castro López.
- **Problema:** un fallo durante el almacenamiento de los resultados podía dejar preguntas pendientes o registros de traducción incompletos. Además, el estado histórico traducida no era suficiente para garantizar la consistencia de ambas traducciones.
- **Decisión:** conservar inicialmente la pregunta original y ejecutar el procesamiento posterior dentro de una transacción SQLite. Incorporar el estado `error`, verificar las operaciones de escritura y establecer el estado final después de almacenar los resultados.
- **Recuperación:** incorporar el comando `recuperar` para finalizar como error los procesamientos interrumpidos y eliminar sus resultados incompletos, conservando la pregunta original, fecha y revisión.
- **Justificación:** evitar la autorización de transmisiones incompletas, conservar el historial y permitir la recuperación del sistema después de fallos técnicos.
- **Consecuencia:** los errores técnicos se distinguen de las retenciones lingüísticas y los registros históricos inconsistentes no reciben autorización de transmisión.
- **Consideración:** la recuperación requiere que no existan otras instancias procesando preguntas. Los fallos físicos que impidan escribir en la base de datos pueden requerir intervención posterior.
- **Prueba:** 20 pruebas automatizadas específicas de AXF-09. La ejecución acumulada obtuvo 154/154 pruebas aprobadas, 52/52 pares lingüísticos sin fallos y 44/44 comprobaciones aprobadas en la auditoría integral de procesamiento, recuperación y autorización histórica.

### D-31 Desambiguación ortográfica y regresión lingüística integral

- **Responsable:** Sergio Alexander Castro López.
- **Problema:** determinadas palabras del español comparten una misma
  representación después de la normalización, aunque desempeñan
  funciones gramaticales diferentes. Una interpretación incorrecta
  puede modificar el sujeto, los posesivos o los atributos nominales
  de la representación intermedia.
- **Decisión:** utilizar la información de acentuación y el contexto
  sintáctico para distinguir las interpretaciones pronominales,
  los artículos y los posesivos. Conservar la distinción entre
  artículos indefinidos y cantidades explícitas y verificar las
  construcciones copulativas con sujeto explícito.
- **Justificación:** la normalización debe facilitar el reconocimiento
  léxico sin eliminar la información necesaria para recuperar el
  significado de la oración. La interpretación sintáctica debe
  conservar los atributos semánticos requeridos por los generadores.
- **Verificación:** incorporación de dieciocho pruebas automatizadas
  de regresión, incluyendo la configuración externa del sentido
  inclusivo y exclusivo de nosotros y la interpretación de las
  veinte señales oficiales con transcripción.
- **Resultado:** 172/172 pruebas automatizadas aprobadas, 52/52 pares
  lingüísticos sin fallos, 45 preguntas traducidas y autorizadas,
  siete preguntas retenidas correctamente y 21 señales oficiales
  conservadas.
- **Consideraciones:** las pruebas verifican las estructuras
  gramaticales soportadas por el sistema. Las interpretaciones de
  las lenguas alienígenas continúan sujetas a las hipótesis y grados
  de certeza documentados en el proyecto.

### D-32 Actualización de la gramática, autómatas y documentación técnica

- **Responsable:** Sergio Alexander Castro López.
- **Problema:** la documentación técnica requería actualizarse para reflejar las modificaciones realizadas en los componentes lingüísticos, el versionamiento del conocimiento, la persistencia y las pruebas automatizadas.
- **Opciones:** conservar la documentación inicial y agregar anexos independientes, o actualizar la memoria técnica existente manteniendo una estructura consolidada.
- **Decisión:** actualizar la memoria técnica y el comentario de la gramática BNF de `src/parser.zig`, conservando la documentación y las decisiones anteriores que continúan siendo válidas.
- **Justificación:** mantener la correspondencia entre el código fuente, la gramática documentada, los autómatas, el modelo de datos y los resultados de verificación, evitando documentos redundantes.
- **Consecuencia:** la memoria técnica incorpora ocho figuras, documenta las 18 tablas del esquema SQLite y consolida los resultados de las 172 pruebas automatizadas.
- **Consideración:** las limitaciones lingüísticas, las convenciones evidenciales de Ozh y las restricciones de recuperación histórica se documentan explícitamente. La actualización documental no modifica las reglas oficiales ni amplía por sí misma las capacidades del traductor.
- **Prueba:** comparación de las entidades documentadas con las tablas de `src/esquema.sql`, revisión de la estructura Markdown y comprobación de la suite automatizada mediante Zig 0.14.1.

### D-33 Externalización de reglas del español y ampliación morfológica

- **Responsable:** Sergio Alexander Castro López.

**Problema:** la implementación anterior conservaba determinadas correspondencias de concordancia y componentes del futuro perifrástico directamente en el analizador sintáctico. Adicionalmente, la interpretación morfológica identificaba el infinitivo, pero no exponía un atributo independiente para la raíz léxica.

**Decisión:** incorporar las reglas complementarias del español mediante un archivo externo y ampliar los atributos morfológicos de la representación intermedia.

**Implementación:**

- Incorporación de `datos/reglas_es.txt` con doce reglas de concordancia y tres reglas de construcción perifrástica.
- Validación de las reglas durante la carga del conocimiento.
- Recuperación de la configuración gramatical desde SQLite.
- Obtención de la raíz léxica mediante el infinitivo correspondiente.
- Conservación de la raíz, persona, número verbal y futuro perifrástico en la representación intermedia.
- Incorporación de los atributos morfológicos en las vistas de diagnóstico.
- Versionamiento de las reglas complementarias mediante los mecanismos existentes.

**Justificación:** separar la configuración lingüística de los procedimientos de reconocimiento permite actualizar las reglas soportadas sin recompilar el ejecutable. La ampliación de los atributos morfológicos permite representar explícitamente las características verbales requeridas por el proyecto.

**Alcance:** las reglas complementarias corresponden a decisiones de implementación del español y no constituyen nuevas señales oficiales de Axios. La raíz representa la raíz léxica del infinitivo y no necesariamente la forma superficial de una conjugación irregular.

**Verificación:** dieciséis pruebas automatizadas adicionales, 188 pruebas acumuladas aprobadas, 52 pares lingüísticos sin fallos, 20.000 conversiones numéricas satisfactorias y conservación de las 21 señales oficiales.

**Consecuencias:** las bases de datos existentes deben incorporar el archivo complementario antes de utilizar el analizador actualizado. No se requieren modificaciones en el esquema SQLite ni en los archivos oficiales del conocimiento lingüístico.
