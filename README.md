# Proyecto Axios — Traductor español → Kethari / Ozh (Zig)

Traductor de preguntas de los gobiernos a las dos lenguas de la señal AX-7. Todo está escrito desde cero en **Zig**
(sin librerías de NLP ni generadores de analizadores). Base de datos local: **SQLite**.

## Requisitos

- Zig **0.14.1**, versión utilizada para la compilación y ejecución de las pruebas.
- Git, para obtener el repositorio y consultar el historial de desarrollo.
- SQLite 3.50.4, incluido mediante la amalgamación oficial en el directorio `vendor/`.

El archivo `build.zig` compila SQLite junto con el proyecto, por lo que no se requiere instalar un servidor de base de datos ni descargar dependencias adicionales de procesamiento del lenguaje natural.

El proyecto puede compilarse en Windows y en entornos compatibles con Zig 0.14. Las verificaciones finales se realizaron en Windows utilizando PowerShell.

## Compilar y ejecutar

### Windows (PowerShell)

```powershell
git clone https://github.com/sergioalexandercastro/Axios.git
cd Axios

zig version
zig build --summary all
zig build test --summary all

.\zig-out\bin\axios.exe cargar datos/manual_v0.7.txt
.\zig-out\bin\axios.exe cargar datos/reglas_es.txt
.\zig-out\bin\axios.exe cargar datos/senales_semana1.txt
.\zig-out\bin\axios.exe cargar datos/senales_semana2.txt

.\zig-out\bin\axios.exe traducir "¿Cuándo vendrán ustedes?"
.\zig-out\bin\axios.exe --traza --arbol traducir "Ellos van a llegar"
.\zig-out\bin\axios.exe historial
.\zig-out\bin\axios.exe revisiones
.\zig-out\bin\axios.exe palabra teka revision 1
.\zig-out\bin\axios.exe evidencias teka
.\zig-out\bin\axios.exe leer kethari "kom ulesh vinime ka"
```

### Linux y macOS

```bash
git clone https://github.com/sergioalexandercastro/Axios.git
cd Axios

zig version
zig build --summary all
zig build test --summary all

./zig-out/bin/axios cargar datos/manual_v0.7.txt
./zig-out/bin/axios cargar datos/reglas_es.txt
./zig-out/bin/axios cargar datos/senales_semana1.txt
./zig-out/bin/axios cargar datos/senales_semana2.txt

./zig-out/bin/axios traducir "¿Cuándo vendrán ustedes?"
./zig-out/bin/axios --traza --arbol traducir "Ellos van a llegar"
./zig-out/bin/axios historial
./zig-out/bin/axios revisiones
./zig-out/bin/axios palabra teka revision 1
./zig-out/bin/axios evidencias teka
./zig-out/bin/axios leer kethari "kom ulesh vinime ka"
```

El archivo `datos/reglas_es.txt` contiene quince reglas complementarias
definidas durante el desarrollo para la concordancia gramatical y el
futuro perifrástico del español.

Estas reglas se almacenan y versionan en SQLite. No corresponden a
nuevas señales oficiales de Axios.

Las bases de datos creadas con versiones anteriores deben incorporar
este archivo antes de utilizar el analizador sintáctico actualizado.
La carga conserva el historial existente y no requiere recompilar.

`--bd otra.db` usa otra base de datos (por defecto `axios.db` en el directorio actual).

## Compatibilidad con Axios en Dart

La referencia de esta adaptación es [la rama develop](https://github.com/JuanDiego2345/Axios/tree/d6c4ec8de70bb223bd0ecf63358a4b77aa5a1df4).
Axios en Zig usa su propio esquema SQLite y su propia tubería de traducción y validación. Para usar los datos
del repositorio Dart, importa sus fuentes CSV con `cargar` después de cargar el manual Zig. Ese manual aporta
la morfología y las reglas de generación. Los CSV deben tener la cabecera original y un registro por línea.

```bash
./zig-out/bin/axios cargar /ruta/Axios/cli/datos/lexico_inicial.csv
./zig-out/bin/axios cargar /ruta/Axios/cli/datos/senales_inicial.csv
./zig-out/bin/axios cargar /ruta/Axios/cli/datos/senales_semana2.txt
./zig-out/bin/axios traducir "Antes enviamos un mensaje" --arbol --tokens --destino ozh
./zig-out/bin/axios
```

Sin argumentos se abre la consola. Escribe una frase directamente, o usa `cargar`,
`revisiones`, `historial`, `palabra`, `evidencias` y `leer`. `:traza`, `:arbol` y `:tokens` alternan las vistas de diagnóstico. `salir` cierra la sesión.
`--destino` filtra las traducciones impresas en el resumen. La validación y el historial guardan ambas
lenguas. Las columnas de tokens se expresan en bytes desde cero.

El corrector ortográfico utiliza los umbrales definidos en el manual externo.
Las palabras reconocidas se conservan y las correcciones automáticas requieren
un candidato único dentro de la distancia permitida. Los empates y las palabras
sin candidatos se informan como diagnósticos.

Las correcciones conservan la información de posición original, mayúsculas,
tildes y signos de interrogación utilizada durante el análisis lingüístico.

El análisis morfológico utiliza las terminaciones y formas irregulares almacenadas en el conocimiento lingüístico para obtener el lema, la raíz léxica, la persona, el número y el tiempo verbal.

El analizador sintáctico comprueba la concordancia entre sujeto y verbo mediante reglas externas y reconoce construcciones de futuro perifrástico utilizando la configuración del auxiliar, la preposición y el tiempo requerido del auxiliar.

La representación intermedia conserva los atributos morfológicos del verbo principal, incluyendo la identificación del futuro perifrástico. Las entradas incompatibles con las estructuras admitidas permanecen retenidas con su diagnóstico correspondiente.

El analizador sintáctico utiliza la información de acentuación y el
contexto gramatical para distinguir palabras que comparten una misma
representación normalizada, como los pronombres y los artículos.

Las construcciones nominales conservan la distinción entre artículos,
posesivos y cantidades explícitas, evitando interpretaciones incompatibles
con la estructura de la oración.

Los marcadores temporales «antes», «después» y «ya», y los determinantes «ningún», «ninguno» y
«ninguna» se cargan desde el manual incluido. Si usabas una BD creada con una versión anterior de Zig, recarga
el manual incluido para incorporar esas entradas y conservar el historial y las correcciones.

## Estados de procesamiento y recuperación

Cada pregunta conserva su texto original, fecha de recepción y revisión del conocimiento utilizada.

| Estado | Significado |
|---|---|
| `procesando` | Pregunta registrada cuyo procesamiento todavía no ha finalizado. |
| `traducida` | Ambas lenguas fueron generadas y aprobadas por sus validadores. |
| `parcial` | Solo una lengua fue aprobada. No se autoriza la transmisión. |
| `retenida` | La entrada no pudo interpretarse o validarse correctamente. |
| `error` | El procesamiento sufrió un fallo técnico o una interrupción. |

El procesamiento utiliza transacciones SQLite para evitar que un fallo técnico deje traducciones o correcciones parcialmente almacenadas.

El comando `axios recuperar` identifica preguntas cuyo procesamiento quedó interrumpido, elimina sus resultados incompletos y las registra con estado `error`, conservando el texto original, la fecha y la revisión utilizada.

La recuperación debe ejecutarse sin otras instancias del traductor procesando preguntas. Ejecutarla nuevamente cuando no existen registros pendientes no modifica el historial.

La consulta del historial verifica que los registros traducidos contengan ambas traducciones completas y aprobadas antes de informar que su transmisión está autorizada.

## Corregir el manual o recibir señales nuevas (sin recompilar)
`axios cargar <archivo>` acepta líneas `LEX|…`, `REGLA|…`, `SENAL|…` y `CORRECCION|lengua|palabra|anterior|nuevo` (formato en `datos/manual_v0.7.txt`).
Cambiar una fila cierra la versión anterior (`hasta`) y abre una nueva (`desde`); las traducciones guardan los ids
de léxico y reglas que usaron, así se responde *qué se envió, cuándo y qué se creía entonces*.
Ejemplo: `axios cargar datos/correccion_ejemplo.txt`.
Una fila léxica o regla idéntica a una versión histórica se omite al recargar. Una carga con errores se revierte por completo y termina con código de salida 1. Las preguntas hechas antes de cargar el manual quedan en el historial como retenidas.

## Consultar conocimiento y evidencias históricas

El sistema conserva las versiones del conocimiento lingüístico y las evidencias asociadas a cada equivalencia.

| Comando | Función |
|---|---|
| `axios revisiones` | Lista las revisiones del conocimiento. |
| `axios palabra teka` | Consulta los significados y evidencias de un término. |
| `axios palabra teka revision 1` | Consulta el significado vigente en la revisión indicada. |
| `axios palabra teka en 2026-12-01` | Consulta el conocimiento vigente en la fecha indicada. |
| `axios evidencias teka` | Consulta las evidencias actuales e históricas del término. |
| `axios evidencias teka revision 1` | Consulta las evidencias disponibles hasta la revisión indicada. |
| `axios evidencias teka en 2026-12-01` | Consulta las evidencias disponibles hasta la fecha indicada. |

Las fechas se interpretan en UTC. Se admiten fechas con formato `AAAA-MM-DD` y fechas con hora en formato `AAAA-MM-DD HH:MM:SS` o `AAAA-MM-DD HH:MM:SS.mmm`.

Los términos compuestos pueden escribirse entre comillas:

```bash
./zig-out/bin/axios evidencias "territorio reclamado"
```

Las evidencias identifican su procedencia, lengua, significado, grado de certeza y revisión cuando esta información se encuentra disponible.

Las asociaciones obtenidas mediante el análisis de señales pueden ser ambiguas o no verificadas. No representan confirmaciones lingüísticas independientes.

Las bases de datos anteriores se migran automáticamente, conservando los registros existentes y sin atribuirles información histórica desconocida.

## Estructura
| Ruta | Contenido |
|---|---|
| `src/norm.zig` | Fase 1: normalización, cantidades en letras y conservación de metadatos. |
| `src/lexer.zig` | Fase 2: autómata léxico y reconocimiento de tokens. |
| `src/corrector.zig` | Fase 3: corrección ortográfica mediante distancia de Levenshtein. |
| `src/morfo.zig` | Fase 4: reconocimiento del lema, raíz, persona, número y tiempo verbal. |
| `src/parser.zig` | Fase 5: análisis sintáctico descendente recursivo, concordancia externa y futuro perifrástico. |
| `src/ir.zig` | Fase 6: representación intermedia independiente de las lenguas de destino. |
| `src/gen.zig` | Fase 7: generación de traducciones mediante reglas externas. |
| `src/numeros.zig` | Conversión y validación de cantidades en los sistemas numéricos alienígenas. |
| `src/valid.zig` | Fase 8: reconocimiento léxico y sintáctico independiente de Kethari y Ozh. |
| `src/ctx.zig` | Contexto lingüístico vigente e histórico y registro de consultas. |
| `src/carga.zig` | Carga, validación y versionamiento del conocimiento externo. |
| `src/db.zig` | Persistencia SQLite, migraciones, transacciones y recuperación. |
| `src/esquema.sql` | Definición del modelo de datos. |
| `src/traductor.zig` | Coordinación de las fases, trazabilidad y procesamiento transaccional. |
| `src/main.zig` | Interfaz de línea de comandos y consultas históricas. |
| `src/util.zig` | Funciones auxiliares de la implementación. |
| `src/pruebas.zig` | Pruebas automatizadas lingüísticas, numéricas y de persistencia. |
| `datos/` | Manual, señales oficiales y reglas complementarias del español. |
| `pruebas/` | Corpus original de pares lingüísticos de regresión. |
| `docs/` | Memoria técnica, bitácora y registro de desarrollo. |
| `vendor/` | Amalgamación oficial de SQLite. |
| `build.zig` | Configuración de compilación y ejecución de pruebas. |

## Comprobación de la semana 2

Tras cargar la corrección, «Ellos no quieren territorios reclamados» conserva el plural y produce
`iresh tekaesh nuthal` en Kethari. El resultado es parcial porque falta un equivalente Ozh.
Las traducciones parciales se muestran como diagnóstico. Se requieren dos traducciones validadas
para marcar el resultado como traducido. Las discordancias explícitas de sujeto y verbo se retienen.

## Estado verificado

Compilado y probado con **Zig 0.14.1** y SQLite.

| Verificación | Resultado |
|---|---|
| Compilación | 3/3 pasos exitosos |
| Pruebas automatizadas | 188/188 aprobadas |
| Pruebas iniciales | 12 |
| Pruebas adicionales | 176 |
| Pares lingüísticos originales | 52/52 sin fallos |
| Pares traducidos y autorizados | 45 |
| Pares retenidos correctamente | 7 |
| Conversiones numéricas de ida y vuelta | 20.000 sin fallos |
| Valores numéricos de referencia | 13 |
| Señales oficiales almacenadas | 21 |
| Señales interpretables | 20 |
| Señales desconocidas sin transcripción | 1 |
| Reglas complementarias del español | 15 |
| Pruebas de AXF-12 | 16/16 |
| Auditoría de versionamiento temporal | 30/30 |
| Auditoría de trazabilidad persistente | 161/161 |
| Auditoría de consultas históricas | 24/24 |
| Auditoría de correcciones consecutivas | 14/14 |
| Auditoría de migración | 28/28 |
| Auditoría de procesamiento y recuperación | 44/44 |
| Fallos de pruebas automatizadas | 0 |
| Código de salida de compilación y pruebas | 0 |

Las auditorías corresponden a verificaciones realizadas durante las actividades de desarrollo y se presentan separadamente de las pruebas automatizadas acumuladas de Zig.

Las pruebas se ejecutan desde la raíz del repositorio:

```bash
zig build
zig build test --summary all
```

`build.zig` utiliza la API de Zig 0.14. Las versiones posteriores pueden requerir adaptaciones.

## Control de versiones

El repositorio de integración y entrega del proyecto es:

https://github.com/sergioalexandercastro/Axios

El flujo de integración utiliza las siguientes ramas:

- `feature/motor-linguistico`: incorporación del motor lingüístico, corpus y memoria técnica.
- `feature/persistencia-cli`: incorporación de la persistencia, carga del conocimiento, interfaz CLI, pruebas automatizadas y documentación complementaria.
- `feature/actualizacion-documentacion`: actualización de memoria, diagramas, decisiones y declaración de IA.
- `develop`: integración de los componentes mediante pull requests y revisión entre integrantes.
- `release/*`: preparación y validación de la versión de entrega.
- `main`: publicación de la versión final integrada.

El desarrollo original se conserva en:

https://github.com/Juan2005855/Juan

La implementación inicial corresponde al commit `ee3495d`. Las actividades de revisión, fortalecimiento funcional, pruebas y documentación se registraron mediante los commits AXF-01 a AXF-12, hasta el commit `64354bb`.

Estas actividades se desarrollaron originalmente sobre `main`. El nuevo repositorio organiza la integración del proyecto mediante ramas y pull requests, conservando el historial original como evidencia del trabajo realizado.

El detalle de las actividades se encuentra en `docs/REGISTRO_DESARROLLO.md`.

## Documentación

- [Memoria técnica](docs/MEMORIA.md): arquitectura, gramática BNF, autómatas, procesamiento lingüístico, generación, validación, modelo de datos y resultados.
- [Bitácora de decisiones](docs/BITACORA.md): decisiones técnicas, convenciones lingüísticas y tratamiento de ambigüedades.
- [Registro de desarrollo](docs/REGISTRO_DESARROLLO.md): actividades realizadas, modificaciones, responsables y verificaciones.

## Revisión de entregables

| Entregable | Ubicación |
|---|---|
| Código fuente y compilación | `src/`, `vendor/`, `build.zig` |
| Creación y carga de base de datos | `src/esquema.sql`, `src/carga.zig`, `datos/` y comandos de carga de este README |
| Memoria, arquitectura y justificación | [Memoria técnica](docs/MEMORIA.md), sección 1 |
| Diagrama de clases y diagramas técnicos | [Diagramas SVG](docs/diagramas/), figuras 1 a 10 de la memoria |
| Decisiones, motivos, fechas y pruebas | [Bitácora](docs/BITACORA.md) y sección 9 de la memoria |
| Pruebas automáticas y corpus | `src/pruebas.zig`, `pruebas/` |
| Declaración de IA | Sección 8 de la memoria |
| Historial y responsabilidades | [Registro de desarrollo](docs/REGISTRO_DESARROLLO.md) y repositorio original |

La versión inicial se integró mediante release 1.0.0. La actualización documental se propone para release 1.0.1, pendiente de integración y validación. El 2026-12-04 Sergio Castro ejecutó la regresión de la actualización documental: compilación 3/3, pruebas 188/188, 52 pares sin fallos y diez diagramas SVG con referencias válidas. La comparación funcional con origin/develop devolvió código 0. La cantidad individual de pruebas iniciales de Juan Pablo y sus fechas de ejecución no están confirmadas. El historial original debe conservarse para evaluar la distribución temporal del trabajo; la reorganización de ramas no demuestra por sí sola el requisito de tres semanas.
