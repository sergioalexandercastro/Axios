# Memoria técnica — Proyecto Axios (Zig)

## 1. Arquitectura

### 1.1. Estilo arquitectónico

Axios es una aplicación local de línea de comandos, organizada como un monolito modular con un procesamiento lingüístico secuencial por etapas. Los módulos se compilan en un único ejecutable Zig y utilizan SQLite como almacenamiento local. La separación es lógica, no implica servicios independientes, comunicación por red ni despliegues separados.

### 1.2. Diagrama de arquitectura

![Arquitectura lógica de Axios](diagramas/arquitectura.svg)

**Figura 1.** Arquitectura lógica elaborada a partir del código fuente del proyecto. Las flechas continuas representan el flujo principal o el acceso a persistencia; las discontinuas representan dependencias de conocimiento, realimentación o colaboración auxiliar. El diagrama sintetiza las responsabilidades y no pretende representar cada llamada de función.

### 1.3. Componentes y responsabilidades

| Componente | Archivo | Responsabilidad |
|---|---|---|
| Interfaz CLI | `main.zig` | Interpretar comandos, abrir la base de datos, invocar operaciones y presentar resultados. |
| Coordinación | `traductor.zig` | Inicializar `Sistema`, registrar la pregunta original, ejecutar las fases, persistir resultados y controlar transacciones. |
| Normalizador | `norm.zig` | Preparar el texto y reconocer cantidades en letras, conservando metadatos. |
| Analizador léxico | `lexer.zig` | Reconocer tokens mediante un AFD y conservar posiciones. |
| Corrector | `corrector.zig` | Construir vocabulario y proponer correcciones mediante Levenshtein. |
| Morfología | `morfo.zig` | Reconocer formas verbales, raíz, persona, número y tiempo. |
| Analizador sintáctico | `parser.zig` | Clasificar tokens con apoyo de la morfología y aplicar la gramática descendente recursiva. |
| Representación intermedia | `ir.zig` | Definir estructuras semánticas independientes de las lenguas de salida y representar el árbol. |
| Generación | `gen.zig` | Construir expresiones en Kethari y Ozh a partir de la IR y del conocimiento disponible. |
| Validación | `valid.zig` | Reanalizar las expresiones generadas y comprobar su correspondencia con la IR. |
| Conversión numérica | `numeros.zig` | Convertir cantidades hacia y desde las lenguas de salida. |
| Contexto | `ctx.zig` | Cargar conocimiento léxico y gramatical de una revisión, proporcionando consultas a las fases. |
| Carga | `carga.zig` | Incorporar archivos de conocimiento y gestionar sus actualizaciones. |
| Persistencia | `db.zig`, `esquema.sql` | Gestionar SQLite, consultas, transacciones, revisiones y registros históricos. |
| Soporte transversal | `util.zig` | Proporcionar utilidades de memoria, texto y entrada/salida. |
| Construcción y pruebas | `build.zig`, `pruebas.zig` | Configurar compilación, enlace de SQLite y ejecución de pruebas automatizadas. |

### 1.4. Flujo de ejecución

1. La CLI abre SQLite e inicializa el sistema de traducción. `Ctx.cargar` obtiene el conocimiento de la revisión vigente y se construye el vocabulario del corrector.
2. `traductor.traducir` registra la pregunta original y su revisión antes de procesarla, en modo autocommit. Así se conserva la entrada incluso si falla el procesamiento posterior.
3. El coordinador normaliza, tokeniza y corrige el texto. Si existen cambios, vuelve a procesar cantidades en letras y a tokenizar.
4. `parser.clasificar` utiliza el análisis morfológico; `parser.parsear` reconoce la estructura sintáctica y produce la IR. La IR conserva el significado sin depender del orden superficial de Kethari u Ozh.
5. Para cada lengua, `gen.generar` construye una expresión y, cuando la generación es satisfactoria, `valid.validar` la reanaliza de forma independiente y la contrasta con la IR. Ambos módulos utilizan las conversiones numéricas cuando corresponde.
6. Las correcciones, traducciones y estado final se confirman conjuntamente en una transacción. Ante un error se revierte el procesamiento y se intenta registrar el diagnóstico. Solo se autoriza una pregunta traducida cuando ambas lenguas cuentan con traducciones completas y aprobadas; una salida parcial no equivale a autorización de transmisión.
7. La CLI presenta el resultado y, según las opciones, la traza o el árbol. Las operaciones de carga y consulta siguen rutas distintas de la traducción.

### 1.5. Justificación de la arquitectura

| Decisión | Justificación | Consecuencia o límite |
|---|---|---|
| Monolito modular local | El alcance exige un procesador lingüístico autónomo y una CLI; un ejecutable evita infraestructura distribuida innecesaria. | Los módulos comparten proceso y memoria; no se escalan por separado. |
| Procesamiento por etapas | Las ocho fases exigidas tienen responsabilidades diferenciadas, facilitando diagnóstico y pruebas específicas. | Existe dependencia del resultado de las fases anteriores; una entrada inválida puede detener el flujo. |
| IR común | Separa el significado de las reglas de orden y expresión de cada lengua, evitando duplicar el análisis español. | La IR debe representar todas las construcciones admitidas. |
| Generación y validación separadas | Permite comprobar la salida con un analizador distinto del generador y contrastarla con la intención original. | La validación consume trabajo adicional y comparte el conocimiento disponible; no constituye una garantía lingüística fuera del corpus y reglas admitidos. |
| Conocimiento externo y versionado | Permite cargar nuevas señales y reglas sin recompilar el motor cuando el formato y las capacidades existentes son suficientes. | Una construcción fuera del alcance del motor puede requerir cambios de código. |
| SQLite local | Proporciona persistencia relacional y transacciones sin administrar un servidor externo. | La solución no está diseñada como servicio distribuido multiusuario. |
| Registro inicial separado y transacción posterior | Conserva la pregunta original ante fallos y evita confirmar resultados de procesamiento inconsistentes. | Puede quedar un registro en procesamiento ante una interrupción abrupta, sujeto a recuperación. |
| Zig y SQLite enlazado | Permite implementar directamente los analizadores y algoritmos, sin bibliotecas externas de NLP ni generadores de parsers. | Requiere gestionar explícitamente estructuras, memoria y errores. |

### 1.6. Relación con las condiciones de Axios

- **Condición 1:** la pregunta original se registra antes de iniciar el procesamiento lingüístico.
- **Condición 2:** la autorización exige que las dos traducciones sean completas y validadas mediante su reanálisis y comparación con la IR.
- **Condición 3:** la generación se apoya en el conocimiento léxico y gramatical disponible; cuando faltan equivalencias o reglas necesarias se informa el motivo, sin inventar palabras.

La arquitectura describe una autorización lógica de traducciones; no implementa un mecanismo físico de transmisión de señales. Las secciones posteriores detallan la gramática, los autómatas, el modelo de datos y las pruebas.

### 1.7. Diagrama de clases y estructuras

![Diagrama estructural de Axios](diagramas/clases.svg)

**Figura 2.** Diagrama UML adaptado a Zig. Representa las estructuras principales, sus campos seleccionados y operaciones relevantes. Zig no utiliza clases con herencia: los `struct` agrupan datos y pueden declarar funciones; otras operaciones pertenecen al módulo. `parser.Resultado` es una unión etiquetada, no una clase. En el diagrama, `texto` abrevia `[]const u8`, `?` indica un valor opcional y `[]` una colección. Las líneas continuas representan campos o referencias estructurales; las discontinuas representan dependencias de uso o transformación, no herencia ni propiedad de memoria. Las operaciones se muestran sin la firma completa para facilitar la lectura.

| Grupo | Estructuras y relaciones | Responsabilidad |
|---|---|---|
| Coordinación | `traductor.Sistema` referencia `Db` y `Ctx` y conserva `Vocab` (alias de `std.StringHashMap(void)`). | Mantener el contexto de ejecución y el vocabulario. `traductor.iniciar` y `traductor.traducir` son funciones del módulo. |
| Persistencia | `Db` encapsula el puntero SQLite y `prep` devuelve `Stmt`, que encapsula una sentencia preparada. | Consultar, registrar y gestionar transacciones y revisiones. |
| Conocimiento | `Ctx` contiene colecciones de `Lex`, `Morfo`, `Fun`, `Plural` y `Num`, además de reglas y registros de referencias. | Proporcionar conocimiento vigente o histórico a las fases. |
| Normalización y léxico | `Norm` conserva texto y metadatos; `lexer.analizar` recibe `Norm` y devuelve tokens `Token`. | Reconocer unidades léxicas sin perder posiciones originales. |
| Corrección | `corrector.Resultado` contiene `Norm` y una colección de `Cambio`. | Conservar el texto corregido y las modificaciones propuestas. |
| Morfología y sintaxis | `Tk` conserva posibles `morfo.Analisis`; `parser.P` referencia el contexto y la colección de tokens clasificados. | Aplicar la gramática y resolver las formas verbales. |
| Representación intermedia | `parser.Resultado` contiene alternativamente `IR` o un diagnóstico; `IR` contiene sujeto y objeto opcionales de tipo `NP` e interrogativo opcional `Interr`. | Representar el significado con independencia de las lenguas de destino. |
| Generación y validación | `gen.generar` recibe la IR y devuelve `Gen`; `valid.validar` recibe la IR y el texto generado y devuelve `Valid`. | Construir y verificar las expresiones mediante algoritmos separados. |
| Resultado final | `traductor.Resultado` contiene tokens y exactamente dos campos `Salida`, uno por lengua. Cada salida conserva texto, estado de validación y referencias léxicas y gramaticales. | Presentar y registrar resultados completos, parciales o retenidos, así como errores. |

El diagrama selecciona las estructuras centrales para evitar confundir el diseño con un inventario exhaustivo de tipos auxiliares. Las dependencias funcionales de carga, conversiones numéricas y utilidades se describen en la Figura 1. No se atribuyen métodos a estructuras que únicamente contienen datos. Las relaciones representan el diseño implementado y no una propuesta de refactorización.

## 2. Gramática del español (BNF) — `src/parser.zig`

El analizador sintáctico implementa un procedimiento descendente recursivo sobre los tokens clasificados por el analizador léxico y morfológico. La siguiente gramática describe las estructuras sintácticas reconocidas, complementadas por restricciones morfológicas y semánticas.

### 2.1. Producciones gramaticales

```bnf
<texto> ::= <oracion> <signos_pregunta> FIN

<signos_pregunta> ::= PREGUNTA <signos_pregunta>
                    | ε

<oracion> ::= <tiempo_opcional> <interrogacion_opcional>
              <clausula> <tiempo_opcional>

<tiempo_opcional> ::= ADV_TIEMPO
                    | ε

<interrogacion_opcional> ::= <interrogativo>
                           | PREP <interrogativo>
                           | ε

<interrogativo> ::= <int_adv>
                 | <int_nom>
                 | <sn_interrogativo>

<int_adv> ::= CUANDO
            | DONDE

<int_nom> ::= QUE
            | QUIEN

<sn_interrogativo> ::= <sn_nominal>

<clausula> ::= <sn> <gv> <objeto_opcional>
             | <gv> <post>

<post> ::= <objeto> <objeto_opcional>
         | ε

<objeto_opcional> ::= <objeto>
                    | ε

<objeto> ::= <prep_opcional> <sn>

<prep_opcional> ::= PREP
                  | ε

<gv> ::= <negacion_opcional> <cliticos> VERBO
       | <negacion_opcional> <cliticos>
         AUX_PERIFRASIS PREP_PERIFRASIS INFINITIVO

<negacion_opcional> ::= NEG
                      | ε

<cliticos> ::= CLITICO <cliticos>
             | ε

<sn> ::= PRONOMBRE
       | <sn_nominal>

<sn_nominal> ::= <determinante_opcional>
                 <modificadores> SUSTANTIVO

<determinante_opcional> ::= ART
                         | DET_NEG
                         | ε

<modificadores> ::= <modificador>
                    <modificador_opcional>
                  | ε

<modificador_opcional> ::= <modificador>
                         | ε

<modificador> ::= NUMERO
                | POSESIVO
                | CUANTOS
```

### 2.2. Definición de terminales

| Terminal | Descripción |
|---|---|
| `FIN` | Final de la secuencia de tokens. |
| `PREGUNTA` | Signo de interrogación de cierre. |
| `ADV_TIEMPO` | Marcador temporal reconocido mediante el conocimiento externo. |
| `PREP` | Preposición reconocida por la clasificación funcional. |
| `CUANDO`, `DONDE` | Interrogativos con función adverbial. |
| `QUE`, `QUIEN` | Interrogativos nominales. |
| `CUANTOS` | Interrogativo de cantidad y sus variantes reconocidas. |
| `VERBO` | Forma verbal conjugada reconocida por el analizador morfológico, distinta del auxiliar configurado para la construcción perifrástica. |
| `AUX_PERIFRASIS` | Forma conjugada del auxiliar definido mediante la regla externa `es.perifrasis.auxiliar`, compatible con el tiempo requerido. |
| `PREP_PERIFRASIS` | Preposición definida mediante la regla externa `es.perifrasis.preposicion`. |
| `INFINITIVO` | Infinitivo registrado en el léxico. |
| `NEG` | Elemento funcional de negación. |
| `CLITICO` | Pronombre átono reconocido por la clasificación funcional. |
| `PRONOMBRE` | Pronombre registrado en el léxico. |
| `ART` | Artículo reconocido por la clasificación funcional. |
| `DET_NEG` | Determinante negativo. |
| `NUMERO` | Cantidad numérica reconocida y representable. |
| `POSESIVO` | Elemento funcional que identifica un poseedor. |
| `SUSTANTIVO` | Sustantivo conocido, incluyendo plurales y expresiones compuestas reconocidas. |
| `ε` | Producción vacía. |

Los terminales representan categorías obtenidas mediante la clasificación léxica, las palabras funcionales y el análisis morfológico. La pertenencia de un token a una categoría puede depender de su contexto y de la información ortográfica conservada.

### 2.3. Restricciones de reconocimiento

La gramática describe las estructuras sintácticas generales. El analizador aplica adicionalmente las siguientes restricciones:

- La entrada debe contener únicamente palabras reconocidas después de la normalización y corrección ortográfica.
- El sintagma interrogativo de cantidad debe comenzar con una forma reconocida de cuantos y contener un sustantivo.
- Cada sintagma nominal admite como máximo dos modificadores.
- No se permite repetir un posesivo ni una cantidad dentro del mismo sintagma.
- Una cantidad explícita y un interrogativo de cantidad son mutuamente excluyentes.
- Las cantidades deben ser representables como enteros sin signo de 32 bits y respetar el máximo establecido por la regla externa `es.numero.maximo`.
- Los clíticos se consumen mientras el token no presente una lectura verbal conjugada.
- Los marcadores temporales deben ser compatibles entre sí y con la interpretación verbal.
- El auxiliar de la construcción perifrástica se recupera mediante la regla externa `es.perifrasis.auxiliar`.
- La preposición de la construcción debe coincidir con la regla `es.perifrasis.preposicion` y estar reconocida como palabra funcional.
- La interpretación morfológica del auxiliar debe satisfacer el tiempo establecido mediante `es.perifrasis.tiempo_auxiliar`.
- La construcción perifrástica reconocida se interpreta como futuro y conserva el infinitivo principal.
- La concordancia entre sujeto y verbo se comprueba mediante las reglas externas `es.concordancia.*`, utilizando la persona y el número de la interpretación morfológica.
- La ausencia o invalidez de las reglas necesarias impide aprobar la interpretación correspondiente.
- Después del primer signo de interrogación de cierre solamente se admiten signos adicionales de interrogación.
- La entrada debe consumirse completamente.

### 2.4. Prioridad de alternativas y asignación de papeles

El analizador intenta reconocer primero una cláusula con sujeto explícito, seguida del grupo verbal y un objeto opcional. Si esta alternativa falla, intenta una cláusula con el verbo antepuesto.

Cuando el verbo aparece antes de los sintagmas nominales, se utilizan los siguientes criterios:

- Un primer sintagma precedido por una preposición se interpreta como objeto.
- Un primer sintagma pronominal sin preposición se interpreta como sujeto.
- Un primer sintagma nominal asociado a un verbo registrado como intransitivo se interpreta como sujeto.
- En los demás casos, el primer sintagma pospuesto se interpreta como objeto.

Si aparece un segundo sintagma, debe ocupar un papel disponible. Cuando el primero es objeto, el segundo solamente puede ocupar el papel de sujeto si es pronominal.

Los interrogativos reciben un papel adverbial, de sujeto o de objeto según su categoría, la presencia de una preposición, la transitividad verbal y los complementos reconocidos.

Cuando no existe un sujeto explícito ni un interrogativo con función de sujeto, se consulta la regla externa `es.omitido.<persona><numero>` para recuperar el pronombre correspondiente.

Si no existe un objeto explícito y se reconocieron clíticos, el primero de ellos se utiliza como referencia pronominal del objeto.

### 2.5. Desambiguación ortográfica y nominal

Las formas acentuadas que admiten una interpretación pronominal tienen prioridad sobre las interpretaciones nominales alternativas. En los demás casos se intenta reconocer primero el sintagma nominal y posteriormente el pronombre.

La normalización conserva la información de acentuación y mayúsculas para permitir esta desambiguación.

Los artículos indefinidos aislados un y una no se convierten automáticamente en cantidades durante la normalización. Su interpretación posterior depende de la clasificación y de la posición que ocupan dentro del sintagma.

Las ambigüedades de significado se resuelven mediante las reglas externas de selección de sentidos cuando existe información suficiente. Si el sistema no dispone de una interpretación aplicable, la pregunta se retiene.

### 2.6. Retroceso y resultado del análisis

El analizador conserva la posición de lectura y restaura los diagnósticos y avisos correspondientes cuando descarta alternativas sintácticas.

El reconocimiento satisfactorio produce una representación intermedia que contiene el tipo de oración, el interrogativo y su papel, la negación, el tiempo verbal, el lema y la raíz del verbo principal, la persona gramatical, el número verbal, la identificación del futuro perifrástico, el sujeto, el objeto y los avisos del procesamiento.

El reconocimiento sintáctico no garantiza por sí solo la autorización de una traducción. La generación y validación de ambas lenguas constituyen comprobaciones posteriores obligatorias.

## 3. Autómatas
### 3.1. Autómata léxico del español

El analizador léxico implementado en `src/lexer.zig` utiliza un autómata finito determinista escrito manualmente. Su entrada corresponde al texto producido por el normalizador.

**Estados internos**

| Estado | Función |
|---|---|
| `INICIO` | Identifica el comienzo de un token. |
| `PALABRA` | Reconoce una secuencia de letras ASCII. |
| `NUMERO` | Reconoce una secuencia de dígitos decimales. |

El estado inicial es `INICIO`. Los estados `PALABRA` y `NUMERO` representan secuencias reconocidas que se emiten al encontrar un carácter delimitador o el final de la entrada.

**Representación gráfica del autómata**

```mermaid
stateDiagram-v2
    direction TB

    state "INICIO" as INICIO
    state "PALABRA" as PALABRA
    state "NUMERO" as NUMERO

    [*] --> INICIO

    INICIO --> INICIO: Espacio / ignorar
    INICIO --> INICIO: ? / emitir PREGUNTA
    INICIO --> INICIO: Otro / emitir ERROR

    INICIO --> PALABRA: Letra / registrar inicio
    INICIO --> NUMERO: Digito / registrar inicio

    PALABRA --> PALABRA: Letra
    NUMERO --> NUMERO: Digito

    PALABRA --> INICIO: No letra / emitir y reprocesar
    NUMERO --> INICIO: No digito / emitir y reprocesar

    note right of PALABRA
        Reconocimiento de letras ASCII
    end note

    note right of NUMERO
        Reconocimiento de digitos decimales
    end note
```

*Figura 1. Autómata finito determinista del analizador léxico del español. Elaboración propia a partir de la implementación de `src/lexer.zig`.*

Los tokens PREGUNTA y ERROR se emiten mediante acciones desde el estado INICIO, sin constituir estados adicionales. El final de la entrada se procesa como un espacio virtual para cerrar cualquier token pendiente.

**Tabla de transiciones**

| Estado actual | Entrada | Estado siguiente | Acción |
|---|---|---|---|
| INICIO | Letra | PALABRA | Registrar inicio del token. |
| INICIO | Dígito | NUMERO | Registrar inicio del token. |
| INICIO | Espacio | INICIO | Ignorar separador. |
| INICIO | `?` | INICIO | Emitir token PREGUNTA. |
| INICIO | Otro carácter | INICIO | Emitir token ERROR. |
| PALABRA | Letra | PALABRA | Continuar reconocimiento. |
| PALABRA | Otro carácter | INICIO | Emitir PALABRA y reprocesar el carácter. |
| NUMERO | Dígito | NUMERO | Continuar reconocimiento. |
| NUMERO | Otro carácter | INICIO | Emitir NUMERO y reprocesar el carácter. |

El final de la entrada se procesa mediante un espacio virtual que permite cerrar cualquier token pendiente.

Las categorías emitidas son `palabra`, `numero`, `pregunta` y `error_`. Las dos últimas corresponden a acciones de emisión y no a estados internos adicionales.

Cada token contiene:

| Atributo | Descripción |
|---|---|
| `clase` | Categoría léxica reconocida. |
| `lexema` | Fragmento del texto normalizado. |
| `ini` | Posición inicial en el texto normalizado. |
| `fin` | Posición final exclusiva en el texto normalizado. |
| `orig` | Posición inicial en el texto original. |
| `mayus` | Indica si el primer carácter era mayúscula. |
| `acento` | Indica si algún carácter del token contenía tilde. |

Las posiciones corresponden a desplazamientos de bytes, no necesariamente a índices de caracteres Unicode. La información ortográfica conservada permite generar diagnósticos y resolver ambigüedades durante las fases posteriores.

### 3.2. Autómata léxico alienígena

El analizador léxico de Kethari y Ozh se implementa mediante la función `lexAlien()` de `src/valid.zig`. Ambas lenguas comparten el procedimiento de reconocimiento léxico, mientras que la clasificación de palabras y la interpretación sintáctica utilizan las reglas correspondientes a cada lengua.

El autómata reconoce secuencias de letras y combinaciones de palabras separadas internamente por guiones. Estas últimas permiten representar cantidades mediante los sistemas numéricos de las lenguas alienígenas.

**Estados internos**

| Estado | Función |
|---|---|
| `INICIO` | Identifica el comienzo de una palabra e ignora los espacios separadores. |
| `PALABRA` | Reconoce una secuencia de caracteres admitidos. |
| `GUION` | Comprueba que un guion interno esté seguido por otro carácter admitido. |

El estado inicial es `INICIO`. El estado `PALABRA` permite completar y emitir un token cuando se encuentra un espacio o el final de la entrada.

**Representación gráfica del autómata**

```mermaid
stateDiagram-v2
    direction TB

    state "INICIO" as INICIO
    state "PALABRA" as PALABRA
    state "GUION" as GUION
    state "RECHAZO" as RECHAZO

    [*] --> INICIO

    INICIO --> INICIO: Espacio / ignorar
    INICIO --> PALABRA: Letra / registrar inicio
    INICIO --> RECHAZO: Otro caracter

    PALABRA --> PALABRA: Letra
    PALABRA --> GUION: Guion
    PALABRA --> INICIO: Espacio / emitir palabra
    PALABRA --> RECHAZO: Otro caracter

    GUION --> PALABRA: Letra
    GUION --> RECHAZO: No letra

    RECHAZO --> [*]: Devolver diagnostico
```

*Figura 2. Autómata finito determinista del analizador léxico alienígena. Elaboración propia a partir de la implementación de `src/valid.zig`.*

El elemento RECHAZO representa la terminación del reconocimiento por error y no constituye un estado adicional del enumerado interno del autómata.

**Tabla de transiciones**

| Estado actual | Entrada | Estado siguiente | Acción |
|---|---|---|---|
| INICIO | Letra admitida | PALABRA | Registrar posición inicial. |
| INICIO | Espacio | INICIO | Ignorar separador. |
| INICIO | Otro carácter | Rechazo | Devolver diagnóstico. |
| PALABRA | Letra admitida | PALABRA | Continuar reconocimiento. |
| PALABRA | Guion | GUION | Comprobar continuación de la palabra. |
| PALABRA | Espacio | INICIO | Emitir palabra reconocida. |
| PALABRA | Otro carácter | Rechazo | Devolver diagnóstico. |
| GUION | Letra admitida | PALABRA | Continuar reconocimiento. |
| GUION | Otro carácter | Rechazo | Informar guion mal colocado. |

**Ejemplos de reconocimiento**

| Entrada | Resultado léxico | Justificación |
|---|---|---|
| `anir` | Aceptada | Secuencia de letras admitidas. |
| `ʔenka` | Aceptada | Secuencia con caracteres no ASCII. |
| `thüm` | Aceptada | Secuencia con caracteres no ASCII. |
| `ra-sel` | Aceptada | Guion interno seguido por letras. |
| `ois-ulo` | Aceptada | Guion interno seguido por letras. |
| `-ra` | Rechazada | Guion al comienzo de una palabra. |
| `ra-` | Rechazada | Guion sin continuación. |
| `ra--sel` | Rechazada | Guiones consecutivos. |
| `123` | Rechazada | Dígitos decimales no admitidos. |
| `parn?` | Rechazada | Signo de interrogación no admitido. |

**Tratamiento de caracteres y posiciones**

La función `esLetra()` admite letras ASCII y bytes con valores iguales o superiores a `0x80`. Este mecanismo permite procesar representaciones UTF-8 de caracteres utilizados en las lenguas alienígenas, como ʔ y ü.

Sin embargo, no constituye una validación completa de Unicode ni garantiza que todos los bytes no ASCII correspondan a caracteres lingüísticamente válidos.

Las posiciones utilizadas durante el reconocimiento y los diagnósticos corresponden a desplazamientos de bytes.

El separador reconocido directamente por el autómata es el espacio ASCII. El final de la entrada se procesa mediante un espacio virtual para cerrar la última palabra o detectar un guion incompleto.

**Clasificación posterior**

Las palabras reconocidas se clasifican mediante el léxico y las reglas correspondientes a Kethari u Ozh. Las categorías internas del validador son:

| Categoría | Descripción |
|---|---|
| `pron` | Pronombre. |
| `noun` | Sustantivo. |
| `num` | Cantidad numérica. |
| `interr` | Interrogativo. |
| `verb` | Verbo. |
| `part` | Partícula. |
| `tm_pas` | Marcador temporal de pasado. |
| `tm_fut` | Marcador temporal de futuro. |
| `neg` | Marcador de negación. |

El reconocimiento léxico no garantiza que una palabra exista en el conocimiento lingüístico ni que la oración sea sintácticamente válida. Estas comprobaciones se realizan posteriormente mediante la clasificación, el reconocimiento sintáctico y la comparación con la representación intermedia.

La aprobación de una traducción requiere superar todas las comprobaciones correspondientes a la lengua de destino.

## 4. Fases del procesamiento lingüístico

El sistema implementa ocho fases de procesamiento que permiten interpretar una entrada en español, construir una representación intermedia y generar traducciones verificadas en Kethari y Ozh.

Las fases de generación y validación se desarrollan detalladamente en la sección 5.

**Flujo general del procesamiento**

```mermaid
flowchart TD
    A["Pregunta en español"] --> B["1. Normalización"]
    B --> C["2. Análisis léxico"]
    C --> D["3. Corrección ortográfica"]
    D --> E["4. Análisis morfológico"]
    E --> F["5. Análisis sintáctico"]
    F --> G["6. Representación intermedia"]

    G --> H["7. Generador Kethari"]
    G --> I["7. Generador Ozh"]

    H --> J["8. Validador Kethari"]
    I --> K["8. Validador Ozh"]

    J --> L["Evaluación del resultado"]
    K --> L

    L --> M["Registro y autorización lógica"]

    BD[("SQLite: conocimiento lingüístico")]
    BD -.-> D
    BD -.-> E
    BD -.-> F
    BD -.-> H
    BD -.-> I
    BD -.-> J
    BD -.-> K

    M --> BD
```

*Figura 3. Flujo general de las fases del procesamiento lingüístico.*

El diagrama representa la organización conceptual de las fases. El procesamiento real incluye consultas al conocimiento lingüístico, recuperación de metadatos, diagnósticos y persistencia de información antes y durante la ejecución.

### 4.1. Normalización

El normalizador, implementado en `src/norm.zig`, transforma la entrada original en una representación adecuada para el reconocimiento léxico.

Sus principales operaciones son:

- Conversión de letras reconocidas a minúsculas.
- Tratamiento de tildes y caracteres españoles admitidos.
- Tratamiento de signos de puntuación y separadores.
- Identificación del carácter interrogativo de la entrada.
- Conversión de cantidades escritas en letras a su representación decimal.
- Conservación de las posiciones y características ortográficas originales.

La estructura `Norm` contiene los siguientes atributos:

| Campo | Descripción |
|---|---|
| `texto` | Texto normalizado. |
| `orig` | Correspondencia entre los bytes procesados y las posiciones originales. |
| `mayus` | Información de mayúsculas. |
| `acento` | Información de acentuación. |
| `pregunta` | Identificación del carácter interrogativo de la entrada. |

El tratamiento de caracteres españoles codificados en UTF-8 comprueba los bytes de continuación antes de consumir las secuencias reconocidas.

Las cantidades escritas en letras se convierten mediante operaciones aritméticas comprobadas. Cuando una cantidad supera la capacidad del tipo `u32`, se utiliza una representación decimal fuera de rango que posteriormente provoca su rechazo.

Los artículos indefinidos aislados un y una se conservan para evitar interpretarlos automáticamente como cantidades explícitas.

El normalizador no implementa un procedimiento general de normalización Unicode. Su alcance corresponde a los caracteres y construcciones contemplados por la implementación.

### 4.2. Análisis léxico

El analizador léxico, implementado en `src/lexer.zig`, transforma el texto normalizado en una secuencia de tokens.

Utiliza un autómata finito determinista escrito manualmente, cuyos estados, transiciones, categorías y atributos se describen en la sección 3.1.

Los tokens conservan sus límites dentro del texto normalizado, su posición de origen y los atributos de mayúsculas y acentuación necesarios para las fases posteriores.

Las transiciones entre letras y dígitos permiten reconocer tokens consecutivos sin depender exclusivamente de espacios como separadores.

### 4.3. Corrección ortográfica

El corrector utiliza la distancia de Levenshtein, implementada mediante programación dinámica, para determinar el número mínimo de inserciones, eliminaciones y sustituciones necesarias para transformar una palabra en otra.

El vocabulario utilizado se construye a partir del conocimiento lingüístico almacenado en SQLite, incluyendo las formas verbales reconocidas.

La configuración del corrector se recupera mediante reglas externas.

| Regla | Valor vigente del manual | Función |
|---|---:|---|
| `es.corrector.largo_corto` | 5 | Longitud máxima para aplicar el umbral de palabras cortas. |
| `es.corrector.dist_corta` | 1 | Distancia máxima para palabras cortas. |
| `es.corrector.dist_larga` | 2 | Distancia máxima para palabras largas. |

Estos valores corresponden a la configuración del manual y pueden actualizarse sin recompilar el ejecutable.

La corrección automática aplica las siguientes restricciones:

- Conserva las palabras y expresiones compuestas reconocidas.
- No sustituye un token individual por una expresión de varias palabras.
- No corrige automáticamente palabras desconocidas de menos de tres letras.
- Exige un candidato óptimo único dentro del umbral permitido.
- Conserva la palabra original cuando existen empates o no hay candidatos admisibles.

Cuando la configuración está ausente o contiene valores inválidos, se desactiva la corrección automática y se genera un diagnóstico.

#### Conservación de metadatos

Las sustituciones actualizan las posiciones del texto procesado sin perder la referencia de origen de los tokens.

La información de mayúsculas, acentuación y carácter interrogativo se conserva durante la integración con el analizador léxico.

Los caracteres incorporados mediante una corrección utilizan referencias derivadas del token original. Estas referencias representan la procedencia de la sustitución, no la existencia literal de los caracteres añadidos en la entrada.

Después de la corrección se aplica nuevamente el reconocimiento de cantidades sobre la representación que conserva los metadatos.

### 4.4. Análisis morfológico verbal

El analizador morfológico, implementado en `src/morfo.zig`, identifica las características de las formas verbales mediante las terminaciones y formas irregulares almacenadas en la tabla `morfologia`.

Cada interpretación morfológica contiene los siguientes atributos:

| Campo | Descripción |
|---|---|
| `lema` | Infinitivo correspondiente a la forma verbal. |
| `raiz` | Raíz léxica obtenida a partir del infinitivo. |
| `tiempo` | Presente, pasado o futuro. |
| `persona` | Primera, segunda o tercera persona gramatical. |
| `plural` | Identificación del número plural. |
| `acento` | Información de acentuación de la forma verbal. |

#### Reconocimiento de formas regulares

El reconocimiento de formas regulares identifica las terminaciones aplicables y reconstruye el infinitivo correspondiente. El verbo reconstruido debe existir en el conocimiento léxico.

Las terminaciones y características morfológicas se recuperan desde el conocimiento externo almacenado en SQLite.

#### Reconocimiento de formas irregulares

Las formas irregulares se recuperan directamente del conocimiento almacenado.

Cuando existe una forma irregular para una combinación de lema, tiempo, persona y número, se evita admitir una conjugación regular incompatible para esa misma combinación.

Las reglas con tiempos desconocidos o personas gramaticales inválidas no producen interpretaciones aceptadas mediante valores predeterminados.

Cuando una forma admite varias interpretaciones, la información de acentuación permite establecer un orden de preferencia entre las lecturas disponibles.

#### Obtención de la raíz léxica

La función `raizInfinitivo()` obtiene la raíz léxica mediante la eliminación de la terminación del infinitivo correspondiente a las conjugaciones -ar, -er e -ir.

Este procedimiento se aplica tanto a las interpretaciones regulares como a las irregulares.

La raíz obtenida corresponde al lema y no necesariamente al segmento superficial utilizado en una conjugación irregular.

Por ejemplo, la forma verbal vimos se asocia con el infinitivo ver y con la raíz léxica v.

#### Ejemplos de interpretación morfológica

| Forma verbal | Lema | Raíz | Tiempo | Persona | Número |
|---|---|---|---|---|---|
| queremos | querer | quer | Presente | Primera | Plural |
| enviaron | enviar | envi | Pasado | Tercera | Plural |
| vendrán | venir | ven | Futuro | Tercera | Plural |
| vimos | ver | v | Pasado | Primera | Plural |
| esperarán | esperar | esper | Futuro | Tercera | Plural |

Las formas que admiten varias interpretaciones temporales requieren información adicional para establecer su significado. Cuando no existe información suficiente, el sistema aplica el orden de preferencia de las interpretaciones disponibles.

#### Construcciones perifrásticas

La construcción perifrástica se completa durante el análisis sintáctico.

La interpretación conserva el lema y la raíz del infinitivo principal, la persona y el número del auxiliar y el tiempo futuro correspondiente a la construcción.

El reconocimiento del auxiliar, la preposición y el tiempo requerido se realiza mediante las reglas complementarias del español almacenadas en SQLite.

### 4.5. Análisis sintáctico

El analizador sintáctico, implementado en `src/parser.zig`, utiliza un procedimiento descendente recursivo sobre las producciones BNF documentadas en la sección 2.

Los tokens se clasifican mediante el conocimiento léxico, las palabras funcionales y las interpretaciones morfológicas disponibles.

El parser identifica los componentes de la oración, resuelve sus papeles gramaticales y comprueba la concordancia de persona y número entre el sujeto y el verbo.

También considera:

- Interrogativos y su función gramatical.
- Sujetos explícitos y omitidos.
- Negación verbal y determinantes negativos.
- Plurales, posesivos y cantidades.
- Marcadores temporales.
- Construcciones de futuro perifrástico.
- Ambigüedades entre pronombres, artículos y posesivos.
- Construcciones copulativas con sujeto explícito.

La información de acentuación permite distinguir interpretaciones pronominales de otras categorías que comparten la misma representación normalizada.

El reconocimiento de alternativas utiliza retroceso, restaurando la posición y los diagnósticos correspondientes cuando una alternativa es descartada.

Las entradas incompatibles con las estructuras admitidas generan un diagnóstico y permanecen retenidas.

El analizador reconoce un subconjunto del español definido para el proyecto. Las correspondencias de concordancia y los componentes de la construcción perifrástica se recuperan desde el conocimiento lingüístico externo.

#### Configuración externa de la concordancia

El archivo `datos/reglas_es.txt` contiene doce reglas de concordancia que establecen la persona y el número requeridos para los sujetos reconocidos.

| Clave de la regla | Valor | Interpretación |
|---|---|---|
| `concordancia.yo` | `1s` | Primera persona singular. |
| `concordancia.tu` | `2s` | Segunda persona singular. |
| `concordancia.usted` | `3s` | Tercera persona singular. |
| `concordancia.el` | `3s` | Tercera persona singular. |
| `concordancia.ella` | `3s` | Tercera persona singular. |
| `concordancia.nosotros` | `1p` | Primera persona plural. |
| `concordancia.ustedes` | `3p` | Tercera persona plural. |
| `concordancia.ellos` | `3p` | Tercera persona plural. |
| `concordancia.ellas` | `3p` | Tercera persona plural. |
| `concordancia.nominal.singular` | `3s` | Sujeto nominal singular. |
| `concordancia.nominal.plural` | `3p` | Sujeto nominal plural. |
| `concordancia.interrogativo` | `3s` | Concordancia del sujeto interrogativo contemplado. |

Las reglas pertenecen a la lengua `es`. Sus valores contienen una persona gramatical entre 1 y 3 y un indicador de número: `s` para singular o `p` para plural.

El analizador recupera la regla correspondiente al sujeto identificado y comprueba su compatibilidad con las interpretaciones morfológicas del verbo.

Cuando la concordancia no puede establecerse correctamente, la entrada se retiene con un diagnóstico.

#### Configuración externa del futuro perifrástico

El archivo complementario incorpora tres reglas adicionales:

| Clave de la regla | Valor vigente | Función |
|---|---|---|
| `perifrasis.auxiliar` | `ir` | Identifica el lema del auxiliar. |
| `perifrasis.preposicion` | `a` | Establece la preposición requerida. |
| `perifrasis.tiempo_auxiliar` | `presente` | Determina el tiempo requerido del auxiliar. |

El reconocimiento comprueba que exista una interpretación morfológica válida del auxiliar, seguida de la preposición configurada y de un infinitivo reconocido.

La construcción resultante se interpreta como futuro, conservando las características de concordancia del auxiliar y el significado del verbo principal.

Por ejemplo, en la oración Ellos van a llegar, el auxiliar van aporta la tercera persona plural y el infinitivo llegar aporta el significado verbal principal.

Las quince reglas complementarias pueden actualizarse mediante el cargador de conocimiento sin recompilar el ejecutable, dentro de las estructuras gramaticales soportadas.

Estas reglas fueron elaboradas durante el desarrollo del proyecto y no constituyen nuevas señales oficiales de Axios.

### 4.6. Representación intermedia

La representación intermedia, implementada en `src/ir.zig`, permite separar el análisis del español de la generación de las lenguas alienígenas.

La estructura `IR` contiene los siguientes componentes:

| Campo | Descripción |
|---|---|
| `pregunta` | Identifica si la oración es interrogativa. |
| `interr` | Interrogativo y papel gramatical correspondiente. |
| `neg` | Indica la presencia de negación. |
| `tiempo` | Tiempo verbal interpretado. |
| `verbo` | Infinitivo del verbo principal. |
| `raiz` | Raíz léxica del verbo principal. |
| `persona` | Persona gramatical de la interpretación verbal. |
| `plural_verbal` | Identificación del número verbal cuando está disponible. |
| `futuro_perifrastico` | Identifica una construcción de futuro perifrástico. |
| `sujeto` | Sintagma nominal correspondiente al sujeto. |
| `objeto` | Sintagma nominal correspondiente al objeto. |
| `avisos` | Advertencias asociadas con la interpretación. |

Los sintagmas nominales se representan mediante la estructura `NP`.

| Campo | Descripción |
|---|---|
| `pron` | Pronombre reconocido. |
| `nombre` | Lema del sustantivo. |
| `hint` | Indicación del sentido léxico correspondiente. |
| `plural` | Información de número plural. |
| `num` | Cantidad numérica asociada. |
| `poseedor` | Referencia pronominal del poseedor. |
| `determinante_negativo` | Presencia de un determinante nominal negativo. |
| `cuantos` | Identificación de un sintagma interrogativo de cantidad. |

El interrogativo contiene la palabra reconocida y su papel gramatical, que puede corresponder al sujeto, al objeto o a una función adverbial.

**Ejemplo de representación intermedia**

Entrada: Nosotros vimos veintiséis estrellas.

```mermaid
flowchart TD
    A["Oración"]
    A --> B["Tipo: afirmativa"]
    A --> C["Negación: no"]
    A --> D["Tiempo: pasado"]
    A --> E["Verbo: ver"]
    A --> R["Raíz: v"]
    A --> P["Persona: primera"]
    A --> N["Número: plural"]
    A --> FP["Futuro perifrástico: no"]
    A --> F["Sujeto: NP"]
    A --> G["Objeto: NP"]

    F --> H["Pronombre: nosotros"]
    F --> S["Sentido: exclusivo"]

    G --> I["Nombre: estrella"]
    G --> J["Plural: sí"]
    G --> K["Cantidad: 26"]
```

*Figura 4. Representación intermedia simplificada de una oración afirmativa.*

La figura muestra los atributos principales del árbol. Se omiten los campos opcionales que no son necesarios para explicar el ejemplo.

#### Representación del futuro perifrástico

Entrada: Nosotros no vamos a enviar mensajes.

La representación intermedia conserva el lema enviar, la raíz envi, la primera persona plural, el tiempo futuro y la negación de la oración.

El atributo `futuro_perifrastico` identifica que el tiempo futuro procede de una construcción perifrástica.

La generación de Kethari y Ozh utiliza el significado verbal principal y el tiempo interpretado, sin requerir una traducción independiente del auxiliar español.

### 4.7. Generación y validación

La séptima fase genera las traducciones en Kethari y Ozh mediante las equivalencias léxicas y las reglas gramaticales correspondientes.

La octava fase vuelve a analizar cada traducción mediante un procedimiento léxico y sintáctico independiente del generador.

Las interpretaciones reconstruidas se comparan con la representación intermedia original para comprobar la conservación del significado.

Una traducción completa requiere resultados válidos en ambas lenguas. La autorización lógica también comprueba la consistencia del estado y de los resultados persistidos.

Las reglas de generación, conversión numérica y validación se desarrollan en la sección 5.

## 5. Generación y validación

El sistema dispone de dos procedimientos de generación, correspondientes a Kethari y Ozh, implementados en `src/gen.zig`. Ambos utilizan la misma representación intermedia y consultan las equivalencias léxicas y reglas gramaticales almacenadas en SQLite.

Las traducciones generadas se someten posteriormente a un análisis léxico y sintáctico independiente, implementado en `src/valid.zig`.

Las reglas vigentes proceden del conocimiento lingüístico incorporado mediante el manual externo y sus actualizaciones.

| Característica | Kethari | Ozh |
|---|---|---|
| Orden afirmativo | S O V | T N V P S O |
| Orden interrogativo | I S O V P | T N V P S O I |
| Negación | Prefijo `nu-` | Partícula `ne` |
| Pasado | Sufijo verbal `-ok` | Marcador `ʔoka` |
| Presente | Forma verbal sin sufijo temporal | Ausencia de marcador temporal explícito |
| Futuro | Sufijo verbal `-ime` | Marcador `venu` |
| Interrogación | Partícula final `ka` | Prefijo verbal `ʔa-` |
| Plural nominal | Sufijo `-esh` | Sin sufijo nominal obligatorio |
| Sistema numérico | Base 6 | Base 10 |
| Partículas evidenciales | No contempladas | `zi`, `mar`, `tho` |

Los valores de esta tabla corresponden a la configuración lingüística vigente. Las casillas representan componentes gramaticales que pueden estar ausentes cuando la estructura de la oración no requiere su utilización.

Las partículas evidenciales de Ozh no constituyen marcadores temporales por sí mismas. Su selección durante la generación se explica en la sección 5.9.

### 5.1. Generación mediante plantillas

Los generadores recuperan las equivalencias léxicas correspondientes al sujeto, objeto, verbo, interrogativo y poseedor a partir de los atributos de la representación intermedia.

Las plantillas gramaticales se consultan mediante las reglas externas `orden.afirmativa` y `orden.pregunta` de cada lengua.

| Casilla | Componente |
|---|---|
| S | Sujeto. |
| O | Objeto. |
| V | Verbo. |
| I | Interrogativo. |
| P | Partícula. |
| T | Marcador temporal. |
| N | Negación. |

El contexto lingüístico comprueba que cada plantilla contenga las casillas requeridas por la lengua y el tipo de oración, sin duplicados ni componentes desconocidos.

#### Generación de Kethari

La estructura vigente utiliza el orden sujeto, objeto y verbo para las oraciones afirmativas.

Los interrogativos se colocan al comienzo de la oración y se incorpora la partícula interrogativa final.

El verbo se construye mediante la raíz alienígena recuperada del léxico y los afijos correspondientes a la negación y al tiempo verbal.

Los sustantivos incorporan el marcador de plural cuando corresponde. Las cantidades y los poseedores se colocan según las reglas nominales externas.

#### Generación de Ozh

La estructura vigente coloca el marcador temporal, la negación, el verbo, la partícula evidencial, el sujeto y el objeto en el orden establecido por la plantilla.

Las oraciones interrogativas incorporan el prefijo verbal correspondiente y, cuando existe un interrogativo explícito, lo sitúan en la casilla definida por la plantilla.

El tiempo verbal se expresa mediante marcadores independientes. La partícula evidencial se selecciona mediante la convención configurada para la generación.

Las cantidades y los poseedores se colocan según las reglas nominales correspondientes a Ozh.

#### Tratamiento de equivalencias ausentes

Cuando una palabra o regla necesaria no está disponible, el generador devuelve un diagnóstico en lugar de inventar una equivalencia.

Los resultados de ambas lenguas se procesan independientemente. Una traducción válida en una sola lengua puede conservarse como resultado parcial, pero no autoriza la transmisión completa.

#### Ejemplo de generación

Entrada: Ellos no quieren paz.

| Componente | Kethari | Ozh |
|---|---|---|
| Sujeto | `iresh` | `oruvi` |
| Objeto | `parn` | `ilu` |
| Verbo | `thal` | `lom` |
| Negación | `nu-` | `ne` |
| Tiempo | Presente sin sufijo | Sin marcador temporal |
| Partícula evidencial | No aplica | `mar` |

Resultado Kethari: `iresh parn nuthal`.

Resultado Ozh: `ne lom mar oruvi ilu`.

La selección de las equivalencias y su organización dependen del conocimiento vigente y de las características de la representación intermedia.

### 5.2. Validación sintáctica independiente

El validador implementado en `src/valid.zig` vuelve a interpretar la traducción generada sin utilizar el resultado del generador como prueba de su corrección.

El procedimiento comparte el conocimiento lingüístico vigente con el generador, pero realiza su propio reconocimiento léxico y sintáctico.

La validación comprende las siguientes operaciones:

1. Reconocimiento de tokens mediante el autómata léxico alienígena.
2. Clasificación de palabras mediante el léxico y las reglas vigentes.
3. Identificación del verbo y del tipo de oración.
4. Recuperación de la plantilla gramatical correspondiente.
5. Reconocimiento recursivo de las casillas de la plantilla.
6. Interpretación de sintagmas nominales y cantidades.
7. Reconstrucción de los papeles gramaticales.
8. Comparación de las interpretaciones con la representación intermedia original.

El reconocimiento sintáctico considera las posibles distribuciones de los tokens entre las casillas de la plantilla. Las alternativas deben consumir completamente la entrada y respetar las categorías admitidas.

Las casillas obligatorias deben estar presentes. Las casillas opcionales pueden permanecer vacías cuando la estructura lingüística lo permite.

El validador comprueba las posiciones nominales, los afijos verbales, los marcadores temporales, las partículas y las equivalencias léxicas correspondientes.

Cuando existen varias interpretaciones sintácticamente admisibles, se conservan las alternativas reconocidas. La traducción se aprueba únicamente cuando alguna de ellas coincide con la representación intermedia original.

Las convenciones de asignación de papeles interrogativos se describen en la decisión D-08 de la bitácora.

**Flujo de validación**

```mermaid
flowchart TD
    A["Traducción generada"] --> B["Análisis léxico"]
    B --> C{"Tokens válidos"}
    C -->|No| R["Rechazar y registrar diagnóstico"]
    C -->|Sí| D["Clasificación lingüística"]
    D --> E["Reconocimiento de plantilla"]
    E --> F{"Estructura reconocida"}
    F -->|No| R
    F -->|Sí| G["Reconstruir interpretaciones"]
    G --> H{"Alguna interpretación coincide con la IR"}
    H -->|No| R
    H -->|Sí| I["Aprobar traducción de la lengua"]
```

*Figura 5. Procedimiento de validación independiente de una traducción.*

La aprobación individual de una lengua no equivale a la autorización completa de la pregunta. La autorización requiere resultados válidos en ambas lenguas y un estado persistido consistente.

#### Interpretación de señales

El sistema también utiliza el analizador alienígena para interpretar señales previamente recibidas.

A diferencia de la validación de una traducción generada, la interpretación de una señal no dispone necesariamente de una representación intermedia original contra la cual comparar su significado.

Por ello, la interpretación obtenida constituye una lectura lingüística basada en el conocimiento disponible. Cuando existen varias lecturas posibles, se conserva la advertencia de ambigüedad.

La interpretación satisfactoria de una señal no constituye por sí sola una confirmación independiente de su significado.

### 5.3. Actualización del conocimiento gramatical

Las modificaciones de orden se incorporan mediante el cargador de archivos y se recuperan desde SQLite al actualizar el contexto. El generador y el validador aplican las nuevas reglas sin modificar el código fuente ni recompilar el ejecutable.

La configuración permite reorganizar las casillas gramaticales soportadas y modificar las posiciones nominales. La incorporación de categorías gramaticales nuevas requeriría ampliar el analizador.

### 5.4. Representación y validación numérica

Las cantidades se representan mediante sistemas de numeración posicional. Kethari utiliza base 6 y Ozh utiliza base 10, de acuerdo con el conocimiento vigente almacenado en SQLite.

Las bases numéricas, las equivalencias de los dígitos y el límite máximo permitido se consultan desde las directivas `REGLA` y `NUM` del manual externo. El límite vigente es de 9999.

La generación numérica utiliza divisiones sucesivas y residuos para obtener los dígitos correspondientes. La interpretación realiza la operación inversa mediante acumulación posicional.

Ambos procesos verifican la existencia y validez de la configuración numérica, la disponibilidad de los dígitos utilizados y el cumplimiento del límite permitido. No se utilizan bases ni límites predeterminados cuando la configuración está ausente o es inválida.

Las operaciones de suma y multiplicación emplean aritmética comprobada mediante `std.math.add` y `std.math.mul`, evitando desbordamientos del tipo `u32`.

El normalizador aplica estas comprobaciones a las cantidades escritas en español. Cuando una secuencia numérica desborda la capacidad del tipo, se representa internamente mediante un marcador decimal no representable, que posteriormente es rechazado por el parser.

El parser comprueba el límite vigente antes de incorporar una cantidad a la representación intermedia. Las cantidades no representables o superiores al límite configurado impiden la aprobación de la traducción.

El validador utiliza la interpretación numérica para recuperar el valor de las cantidades alienígenas y comprobar su correspondencia con la representación intermedia.

La implementación fue verificada exhaustivamente mediante las 10.000 cantidades comprendidas entre 0 y 9999 en cada lengua, obteniendo 20.000 conversiones de ida y vuelta sin fallos.

#### Equivalencias numéricas vigentes

| Valor del dígito | Kethari | Ozh |
|---:|---|---|
| 0 | `vo` | `zu` |
| 1 | `ti` | `ois` |
| 2 | `ra` | `dav` |
| 3 | `sel` | `kru` |
| 4 | `mok` | `fem` |
| 5 | `pai` | `ulo` |
| 6 | No aplica | `sab` |
| 7 | No aplica | `nir` |
| 8 | No aplica | `tok` |
| 9 | No aplica | `hev` |

Los dígitos se recuperan del conocimiento externo y no constituyen equivalencias incorporadas directamente al algoritmo de conversión.

#### Ejemplo de conversión: 26

En Kethari, la cantidad decimal 26 se representa en base 6 mediante los dígitos 4 y 2.

- 26 dividido entre 6 produce cociente 4 y residuo 2.
- 4 dividido entre 6 produce cociente 0 y residuo 4.
- Los residuos se organizan en orden inverso.
- El resultado posicional es 42 en base 6.
- Las equivalencias correspondientes son `mok` y `ra`.

Representación Kethari: `mok-ra`.

En Ozh, la cantidad se representa mediante los dígitos decimales 2 y 6, cuyas equivalencias son `dav` y `sab`.

Representación Ozh: `dav-sab`.

La interpretación inversa recupera el valor original:

- Kethari: 4 × 6 + 2 = 26.
- Ozh: 2 × 10 + 6 = 26.

#### Valores de referencia

| Decimal | Kethari | Ozh |
|---:|---|---|
| 0 | `vo` | `zu` |
| 5 | `pai` | `ulo` |
| 6 | `ti-vo` | `sab` |
| 10 | `ti-mok` | `ois-zu` |
| 15 | `ra-sel` | `ois-ulo` |
| 26 | `mok-ra` | `dav-sab` |
| 36 | `ti-vo-vo` | `kru-sab` |
| 100 | `ra-mok-mok` | `ois-zu-zu` |

El intérprete rechaza representaciones con componentes vacíos, dígitos desconocidos, ceros iniciales innecesarios en cantidades de varios dígitos, desbordamientos o valores superiores al máximo configurado.

### 5.5. Versionamiento temporal del conocimiento

El sistema incorpora un mecanismo de versionamiento que permite actualizar el conocimiento lingüístico mediante archivos externos, sin modificar ni recompilar el código fuente.

Cada carga efectiva genera una revisión identificada mediante un número consecutivo, una fecha de registro en UTC con precisión de milisegundos y el archivo de origen.

Las entradas del léxico y las reglas gramaticales conservan sus versiones anteriores mediante intervalos de vigencia semiabiertos `[revision_desde, revision_hasta)`. Cuando se modifica una entrada, se cierra su intervalo anterior y se registra una nueva versión.

El conocimiento auxiliar, compuesto por números, palabras funcionales, información morfológica y reglas de pluralización, se conserva mediante instantáneas asociadas a cada revisión.

Las operaciones de carga se realizan dentro de transacciones SQLite. Si se detectan errores, los cambios se revierten. Las recargas de los archivos oficiales previamente incorporados no generan revisiones adicionales ni reactivan significados obsoletos.

Cada pregunta registra la revisión del conocimiento utilizada durante su procesamiento, permitiendo relacionar las traducciones almacenadas con el contexto lingüístico correspondiente.

La interfaz de línea de comandos permite consultar las revisiones disponibles, recuperar significados históricos mediante identificadores de revisión o fechas UTC y consultar el historial de preguntas.

La corrección oficial de `teka` demuestra el funcionamiento del mecanismo: las revisiones anteriores conservan su significado de tierra (suelo), mientras que la revisión posterior establece territorio reclamado. El término Ozh `mak` conserva su significado original.

Para las bases de datos anteriores al mecanismo de versionamiento, se incorpora una migración que establece una revisión inicial del conocimiento vigente, sin atribuir retrospectivamente revisiones a registros cuyo contexto histórico exacto no puede determinarse.

Las reglas complementarias del español se incorporan mediante el mismo mecanismo de carga y versionamiento utilizado para las demás reglas gramaticales.

En una base de datos nueva, la secuencia de carga recomendada comprende el manual inicial, las reglas complementarias del español y los archivos de señales de las semanas 1 y 2.

Las modificaciones efectivas de las reglas complementarias generan revisiones del conocimiento. Sus valores anteriores permanecen disponibles mediante los intervalos de vigencia correspondientes.

La recarga de una configuración idéntica no genera una revisión adicional. Las cargas inválidas se revierten mediante las transacciones implementadas por el cargador.

#### Alcance del versionamiento

Las revisiones representan el estado consolidado del conocimiento
después de una carga efectiva. Los cambios intermedios realizados
dentro de una misma revisión no constituyen revisiones independientes.

El mecanismo evita reactivar equivalencias históricas mediante la
recarga de archivos previamente incorporados. La restauración
deliberada de una equivalencia histórica requeriría un mecanismo
explícito adicional.

La reconstrucción histórica depende de la información efectivamente
registrada. Las bases anteriores al versionamiento pueden contener
preguntas o versiones cuyo contexto temporal exacto no es recuperable.

Las modificaciones del conocimiento deben realizarse mediante el
cargador de archivos para conservar las garantías de versionamiento,
trazabilidad y consistencia.

### 5.6. Trazabilidad de las traducciones

El sistema registra las referencias léxicas y gramaticales consultadas durante la generación y validación de cada traducción, diferenciando las lenguas Kethari y Ozh.

Cada lengua dispone de registros independientes que se reinician al comenzar su procesamiento. La generación y la validación mantienen referencias separadas, evitando que los recursos consultados durante una fase o lengua se atribuyan incorrectamente a otra.

Las referencias se consolidan sin duplicados y se almacenan junto con el texto generado, el resultado de la validación, el detalle del procesamiento y la revisión del conocimiento utilizada por la pregunta.

Se conservan los siguientes conjuntos de referencias:

| Campo | Descripción |
|---|---|
| `lexico_ids` | Referencias léxicas consolidadas. |
| `reglas_ids` | Referencias gramaticales consolidadas. |
| `lexico_generacion_ids` | Entradas léxicas consultadas durante la generación. |
| `reglas_generacion_ids` | Reglas consultadas durante la generación. |
| `lexico_validacion_ids` | Entradas léxicas consultadas durante la validación. |
| `reglas_validacion_ids` | Reglas consultadas durante la validación. |
| `validacion_ejecutada` | Indica si se ejecutó el validador. |
| `trazabilidad_version` | Identifica el formato de trazabilidad del registro. |

El registro de consultas permite conocer los recursos lingüísticos examinados durante el procesamiento. Una referencia consultada no implica necesariamente que haya determinado el resultado final, especialmente cuando el validador considera interpretaciones alternativas.

Cuando una lengua no puede generar una traducción, se conserva el motivo del fallo y las referencias obtenidas durante la generación, sin atribuir referencias a una validación que no se ejecutó.

Las preguntas retenidas antes de la generación permanecen registradas en el historial, sin crear traducciones inexistentes.

El comando `historial` permite consultar las preguntas, sus correcciones, los resultados por lengua, las referencias consolidadas y las referencias diferenciadas por fase. Los identificadores se resuelven contra las versiones almacenadas del léxico y las reglas, conservando los significados y valores originales incluso después de actualizar el conocimiento.

Las bases de datos existentes se actualizan mediante una migración idempotente. Los registros anteriores conservan sus referencias originales y se identifican como registros sin trazabilidad detallada por fases. No se reconstruyen datos que no fueron registrados durante su procesamiento.

La trazabilidad detallada comprende las consultas léxicas y gramaticales de los generadores y validadores. El conocimiento auxiliar permanece asociado a la revisión utilizada por la pregunta.

Las reglas de concordancia y construcción perifrástica utilizadas durante el análisis del español permanecen asociadas a la revisión del conocimiento registrada por la pregunta.

El registro detallado de identificadores por fase corresponde a la generación y validación de las lenguas alienígenas. No se atribuyen a estas fases las consultas realizadas exclusivamente durante el análisis sintáctico del español.

### 5.7. Procedencia y evidencias del conocimiento léxico

El sistema registra la procedencia de las equivalencias lingüísticas mediante evidencias asociadas a versiones concretas del léxico. Estas evidencias permiten identificar el origen de una equivalencia, su lengua, significado, revisión y grado de certeza.

Se distinguen cinco tipos de evidencia:

| Tipo | Descripción |
|---|---|
| `manual` | Equivalencia declarada en el manual externo. |
| `senal` | Asociación obtenida mediante el análisis lingüístico de una señal. |
| `correccion` | Modificación explícita de un significado mediante una directiva CORRECCION. |
| `herencia` | Equivalencia conservada en una lengua no afectada por una corrección. |
| `legado` | Información recuperada de registros anteriores al mecanismo de evidencias. |

Las evidencias se clasifican según su grado de certeza:

| Certeza | Interpretación |
|---|---|
| `confirmada` | Equivalencia respaldada por una declaración explícita del conocimiento incorporado. |
| `ambigua` | Asociación que presenta alternativas léxicas o semánticas. |
| `no_verificada` | Asociación cuya confirmación independiente no puede establecerse. |

El análisis de señales utiliza el contexto lingüístico correspondiente a su incorporación. Las referencias léxicas reconocidas se relacionan con la señal y con la revisión del conocimiento. La ambigüedad léxica se distingue de la existencia de múltiples interpretaciones sintácticas.

Una asociación obtenida mediante el análisis de una señal no constituye por sí sola una confirmación independiente de su significado. Las señales de voz desconocida se conservan sin atribuirles equivalencias léxicas no verificadas.

Las correcciones explícitas conservan la procedencia del cambio y mantienen independientes las equivalencias de Kethari y Ozh. La corrección oficial de `teka` establece el significado territorio reclamado en Kethari, mientras que `mak` conserva su significado de tierra en Ozh.

Cuando una carga contiene correcciones consecutivas, los cambios intermedios se conservan en el registro de correcciones. El versionamiento léxico representa el estado consolidado de la revisión, evitando intervalos de vigencia vacíos.

Las consultas por término, revisión y fecha permiten recuperar las evidencias disponibles sin incorporar información posterior al contexto histórico solicitado.

La migración de bases anteriores conserva los registros existentes y recupera sus equivalencias como evidencias de tipo `legado`, clasificadas como `no_verificada`. No se atribuyen fechas, revisiones, líneas de origen ni asociaciones con señales que no puedan determinarse.

La carga transaccional y las restricciones de unicidad evitan la duplicación de evidencias durante las recargas.

### 5.8. Procesamiento transaccional y recuperación de errores

El traductor registra inicialmente la pregunta original, su fecha de recepción y la revisión del conocimiento utilizada con estado `procesando`.

Las operaciones posteriores de procesamiento se ejecutan dentro de una transacción SQLite. Esta transacción comprende el almacenamiento de las correcciones ortográficas, los resultados de generación y validación de ambas lenguas, sus referencias de trazabilidad y la actualización del estado final.

El estado final se establece después de almacenar los resultados correspondientes. Las operaciones de escritura verifican que se haya modificado la cantidad esperada de registros, evitando considerar exitosas operaciones omitidas silenciosamente por SQLite.

Cuando ocurre un fallo técnico, las operaciones incompletas se revierten. La pregunta original permanece registrada y, cuando la persistencia lo permite, se actualiza su estado a `error` junto con el diagnóstico correspondiente.

Los errores técnicos se distinguen de los errores lingüísticos. Una pregunta sintácticamente incorrecta permanece retenida, mientras que una traducción aprobada únicamente en una lengua conserva el estado parcial.

Si una interrupción impide finalizar el procesamiento, el comando `recuperar` permite identificar las preguntas pendientes, eliminar sus resultados incompletos y registrar el fallo sin perder la información original.

La recuperación es transaccional e idempotente y debe ejecutarse sin otras instancias del traductor procesando preguntas.

#### Estados del procesamiento

| Estado | Interpretación |
|---|---|
| `procesando` | Pregunta registrada cuyo procesamiento todavía no ha finalizado. |
| `traducida` | Resultados aprobados en ambas lenguas. |
| `parcial` | Resultado aprobado únicamente en una lengua. |
| `retenida` | Entrada que no satisface las comprobaciones lingüísticas necesarias. |
| `error` | Fallo técnico durante el procesamiento. |

**Ciclo de procesamiento**

```mermaid
stateDiagram-v2
    [*] --> procesando: Registrar pregunta

    procesando --> traducida: Ambas lenguas aprobadas
    procesando --> parcial: Una lengua aprobada
    procesando --> retenida: Rechazo lingüístico
    procesando --> error: Fallo técnico
    procesando --> error: Recuperación de interrupción

    traducida --> [*]
    parcial --> [*]
    retenida --> [*]
    error --> [*]
```

*Figura 6. Estados del procesamiento de una pregunta.*

#### Autorización lógica

La autorización se comprueba mediante el procedimiento `transmisionAutorizada`.

Para los registros actuales se exige un estado `traducida`, exactamente dos resultados correspondientes a las lenguas requeridas, textos no vacíos, validaciones aprobadas y constancia de que ambos validadores fueron ejecutados.

Los registros anteriores al formato de trazabilidad detallada conservan su información histórica de aprobación, sin atribuirles comprobaciones que no fueron registradas.

Los estados parcial, retenida, procesando y error no permiten autorizar una transmisión completa.

La autorización representa una decisión lógica del sistema. No implica el envío físico de una señal ni la existencia de un dispositivo de comunicación externo.

### 5.9. Convenciones, hipótesis y ambigüedades lingüísticas

El conocimiento lingüístico del sistema distingue las equivalencias declaradas en el manual, las asociaciones obtenidas mediante el análisis de señales y las convenciones adoptadas para resolver aspectos no determinados completamente.

#### Partículas evidenciales de Ozh

Las partículas evidenciales expresan información relacionada con la procedencia del conocimiento comunicado.

| Partícula | Interpretación evidencial |
|---|---|
| `zi` | Lo vimos. |
| `mar` | Nos lo dijeron. |
| `tho` | Lo deducimos. |

El tiempo verbal se interpreta mediante los marcadores temporales correspondientes. Las partículas evidenciales no determinan por sí mismas el tiempo verbal.

La representación intermedia del español no contiene un atributo independiente de evidencialidad. Por esta razón, el generador utiliza una convención de selección basada en el tiempo interpretado.

| Tiempo de la representación intermedia | Partícula seleccionada |
|---|---|
| Pasado | `zi` |
| Presente | `mar` |
| Futuro | `tho` |

Esta correspondencia constituye una decisión de implementación y no una regla lingüística universal de Ozh.

El validador admite las partículas reconocidas independientemente del marcador temporal correspondiente.

#### Señales con partículas distintas de la convención de generación

| Señal | Interpretación temporal | Observación |
|---|---|---|
| `lom tho oruvi ilu` | Presente | La partícula tho no implica futuro. |
| `ne lom tho oruvi ilu` | Presente | La negación no modifica el tiempo verbal. |
| `ʔoka dra zi ʔenka vesh` | Pasado | El marcador ʔoka establece el pasado. |
| `venu sur tho ois-ulo gor` | Futuro | El marcador venu establece el futuro. |

Estas señales demuestran la necesidad de separar los marcadores temporales de las partículas evidenciales.

#### Discrepancia temporal en una señal de la primera semana

La señal Ozh del día 4 contiene la transcripción:

`ne ʔim zi ʔenka gor`

La salida proporcionada por el decodificador oficial es:

No vimos ninguna nave.

Sin embargo, la transcripción no contiene el marcador temporal explícito `ʔoka`.

El analizador implementado interpreta la ausencia de marcador temporal como presente. Por tanto, su lectura temporal no coincide completamente con la salida oficial de esta señal.

La discrepancia se conserva como una limitación lingüística pendiente de aclaración. No se modifica la señal original ni se establece que la partícula `zi` implique necesariamente pasado.

#### Sentido inclusivo y exclusivo de nosotros

Kethari distingue dos interpretaciones del pronombre nosotros:

| Equivalencia | Sentido |
|---|---|
| `anul` | Inclusivo. |
| `anir` | Exclusivo. |

Cuando la entrada española no determina explícitamente el sentido, el sistema utiliza la configuración externa `es.sentido.nosotros`.

La selección puede modificarse sin recompilar el ejecutable. Las traducciones anteriores conservan la revisión y las referencias lingüísticas utilizadas durante su procesamiento.

#### Corrección del significado de teka

El término Kethari `teka` se encontraba inicialmente asociado al significado tierra, entendido como suelo.

La corrección oficial de la segunda semana establece el significado territorio reclamado.

El sistema conserva las versiones históricas de la equivalencia y registra la procedencia de la corrección.

La modificación afecta únicamente a Kethari. El término Ozh `mak` conserva su significado de tierra.

No se incorpora una equivalencia Ozh para territorio reclamado sin conocimiento que la respalde.

#### Ambigüedad sintáctica

Las estructuras alienígenas pueden admitir varias distribuciones de los componentes nominales y pronominales.

Durante la validación de traducciones, el sistema utiliza la representación intermedia original para comprobar si alguna interpretación conserva el significado requerido.

Durante la interpretación de señales, la ausencia de una representación intermedia original limita la posibilidad de seleccionar inequívocamente una lectura.

Las advertencias de ambigüedad se conservan y no se presentan las hipótesis obtenidas como confirmaciones independientes.

#### Alcance del conocimiento lingüístico

La actualización externa permite modificar las equivalencias y reglas soportadas por la arquitectura existente.

No obstante, el sistema no constituye un mecanismo de aprendizaje autónomo capaz de descubrir y confirmar cualquier regla lingüística a partir de señales desconocidas.

La incorporación de nuevas categorías gramaticales o estructuras no contempladas puede requerir modificaciones del código.

La señal de voz desconocida se conserva como información recibida, sin inventar una transcripción ni atribuirle asociaciones léxicas no verificadas.

## 6. Modelo de datos (SQLite)

El sistema utiliza SQLite como mecanismo de almacenamiento persistente. El esquema se encuentra definido en `src/esquema.sql` y su administración se realiza mediante `src/db.zig`.

La base de datos contiene 18 tablas, distribuidas en cuatro componentes funcionales:

| Componente | Cantidad de tablas |
|---|---:|
| Conocimiento lingüístico y señales | 7 |
| Versionamiento temporal | 7 |
| Historial de procesamiento | 3 |
| Procedencia y evidencias léxicas | 1 |
| Total | 18 |

Esta organización permite separar el conocimiento lingüístico del historial de procesamiento, conservar las versiones anteriores y recuperar la procedencia de las equivalencias utilizadas.

### 6.1. Conocimiento lingüístico

Las tablas de conocimiento lingüístico contienen las equivalencias, reglas, palabras funcionales, formas morfológicas, cantidades y señales incorporadas mediante archivos externos.

| Tabla | Campos | Clave primaria |
|---|---|---|
| `lexico` | id, clase, es, sentido, kethari, ozh, desde, hasta, origen, revision_desde, revision_hasta | id |
| `reglas` | id, lengua, clave, valor, desde, hasta, origen, revision_desde, revision_hasta | id |
| `es_funcional` | palabra, categoria, valor | palabra, categoria |
| `morfologia` | tipo, forma, lema, tiempo, persona, numero, acento | Sin clave primaria explícita |
| `plural_es` | fin, quita, anade, orden | orden |
| `numeros` | lengua, valor, palabra | lengua, palabra |
| `senales` | id, dia, voz, transcripcion, salida, origen, cargada, revision_id | id |

#### Léxico

La tabla `lexico` almacena las equivalencias entre español, Kethari y Ozh.

Cada registro identifica una versión concreta de una equivalencia y contiene su categoría, significado, sentido, procedencia e intervalo de vigencia.

Una equivalencia puede estar disponible únicamente en una lengua. La ausencia de una palabra en la otra lengua no autoriza al sistema a inventar una traducción.

#### Reglas gramaticales

La tabla `reglas` contiene parámetros identificados mediante una lengua, una clave y un valor.

Entre los parámetros almacenados se encuentran las plantillas sintácticas, los afijos, los marcadores temporales, las posiciones nominales, las bases numéricas y la configuración del corrector ortográfico.

Las modificaciones conservan las versiones anteriores mediante intervalos de vigencia.

#### Palabras funcionales y morfología

La tabla `es_funcional` almacena las palabras funcionales del español y sus categorías.

La tabla `morfologia` contiene terminaciones regulares y formas verbales irregulares, junto con sus características de tiempo, persona, número y acentuación.

La combinación de tipo, forma, lema, tiempo, persona y número posee una restricción de unicidad.

La tabla `plural_es` almacena las transformaciones utilizadas para reconocer plurales del español. El campo `orden` identifica cada regla y permite establecer su orden de aplicación.

#### Sistemas numéricos

La tabla `numeros` almacena las palabras numéricas del español y las equivalencias de los dígitos de las lenguas alienígenas.

Su clave primaria compuesta evita repetir una misma palabra numérica dentro de una lengua.

#### Señales recibidas

La tabla `senales` conserva el día, la voz, la transcripción, la salida del decodificador, el origen documental, la fecha de incorporación y la revisión correspondiente.

La combinación de día, voz y transcripción posee una restricción de unicidad que evita duplicar una señal durante las recargas.

Las señales de voz desconocida se conservan aunque no dispongan de una transcripción interpretable.

### 6.2. Versionamiento temporal

El versionamiento permite conservar los estados anteriores del conocimiento lingüístico y recuperar la información disponible durante el procesamiento de una pregunta.

| Tabla | Campos | Clave primaria |
|---|---|---|
| `revisiones` | id, fecha, origen, tipo | id |
| `instantaneas` | revision_id | revision_id |
| `numeros_revision` | revision_id, lengua, valor, palabra | revision_id, lengua, palabra |
| `funcional_revision` | revision_id, palabra, categoria, valor | revision_id, palabra, categoria |
| `morfologia_revision` | revision_id, tipo, forma, lema, tiempo, persona, numero, acento | revision_id, tipo, forma, lema, tiempo, persona, numero |
| `plural_revision` | revision_id, fin, quita, anade, orden | revision_id, orden |
| `correcciones_lexicas` | lengua, palabra, anterior, nuevo, revision_id, origen, linea | lengua, palabra, anterior, nuevo |

#### Revisiones

Cada revisión contiene un identificador consecutivo, una fecha de registro en UTC con precisión de milisegundos, el origen de la información y el tipo de revisión.

Los tipos admitidos son `carga` y `migracion`.

Los identificadores permiten establecer el orden de las modificaciones incluso cuando varias operaciones presentan fechas iguales.

#### Intervalos de vigencia

Las tablas `lexico` y `reglas` contienen los campos `revision_desde` y `revision_hasta`.

Los intervalos se interpretan como semiabiertos: la revisión inicial está incluida y la revisión final está excluida.

Una versión vigente no dispone de revisión de cierre.

Las versiones anteriores se conservan para permitir consultas históricas y recuperar las referencias utilizadas en traducciones previas.

Los campos de revisión pueden ser nulos en registros históricos cuyo contexto temporal exacto no pudo determinarse durante una migración.

#### Instantáneas

Las tablas `numeros_revision`, `funcional_revision`, `morfologia_revision` y `plural_revision` conservan copias del conocimiento auxiliar correspondiente a una revisión.

La tabla `instantaneas` identifica las revisiones que disponen de una instantánea completa.

Este mecanismo permite recuperar el conocimiento auxiliar sin depender exclusivamente de los valores vigentes.

#### Correcciones léxicas

La tabla `correcciones_lexicas` registra las modificaciones explícitas de significado incorporadas mediante directivas CORRECCION.

Cada registro conserva:

- Lengua afectada.
- Palabra corregida.
- Significado anterior.
- Significado nuevo.
- Revisión de incorporación.
- Archivo de origen.
- Línea de la directiva, cuando está disponible.

La clave primaria compuesta evita aplicar repetidamente una misma corrección semántica.

El registro de correcciones léxicas es independiente de las correcciones ortográficas realizadas sobre las preguntas.

### 6.3. Historial de procesamiento

El historial conserva las preguntas recibidas, las correcciones ortográficas y los resultados obtenidos para cada lengua.

| Tabla | Campos | Clave primaria |
|---|---|---|
| `preguntas` | id, fecha, original, normalizado, corregido, estado, motivo, arbol, revision_id | id |
| `correcciones` | id, pregunta_id, original, corregida, distancia | id |
| `traducciones` | id, pregunta_id, lengua, texto, valida, detalle, lexico_ids, reglas_ids, lexico_generacion_ids, reglas_generacion_ids, lexico_validacion_ids, reglas_validacion_ids, validacion_ejecutada, trazabilidad_version | id |

#### Preguntas

La tabla `preguntas` conserva la entrada original y las representaciones obtenidas durante el procesamiento.

El campo `arbol` almacena la representación textual de la estructura intermedia.

El campo `revision_id` identifica el conocimiento utilizado durante el procesamiento.

Los estados del procesamiento se describen en la sección 5.8.

#### Correcciones ortográficas

La tabla `correcciones` almacena las sustituciones realizadas por el corrector ortográfico.

Cada registro identifica la pregunta correspondiente, la palabra original, la palabra corregida y la distancia de Levenshtein.

Una pregunta puede contener varias correcciones o ninguna.

#### Traducciones

La tabla `traducciones` conserva los resultados de generación y validación de Kethari y Ozh.

Cada registro identifica la pregunta, la lengua, el texto generado, el resultado de la validación y el detalle correspondiente.

Las referencias lingüísticas se almacenan mediante los siguientes campos:

| Campo | Contenido |
|---|---|
| `lexico_ids` | Referencias léxicas consolidadas. |
| `reglas_ids` | Referencias gramaticales consolidadas. |
| `lexico_generacion_ids` | Referencias léxicas consultadas durante la generación. |
| `reglas_generacion_ids` | Referencias gramaticales consultadas durante la generación. |
| `lexico_validacion_ids` | Referencias léxicas consultadas durante la validación. |
| `reglas_validacion_ids` | Referencias gramaticales consultadas durante la validación. |
| `validacion_ejecutada` | Indica si se ejecutó el validador. |
| `trazabilidad_version` | Identifica el formato de trazabilidad utilizado. |

Las referencias se almacenan como listas de identificadores separadas por comas. Estos campos no constituyen claves foráneas individuales de SQLite.

La aplicación y las pruebas verifican la consistencia de las referencias registradas.

El formato de trazabilidad 0 corresponde a registros anteriores al seguimiento detallado por fases. El formato 1 corresponde a los registros actuales.

Un valor nulo en `validacion_ejecutada` representa información histórica desconocida.

### 6.4. Relaciones del modelo de datos

El siguiente diagrama representa las 18 tablas del esquema y las relaciones establecidas mediante claves foráneas.

```mermaid
erDiagram
    revisiones {
        INTEGER id PK
        TEXT fecha
        TEXT origen
        TEXT tipo
    }

    lexico {
        INTEGER id PK
        TEXT clase
        TEXT es
        TEXT sentido
        TEXT kethari
        TEXT ozh
        TEXT desde
        TEXT hasta
        TEXT origen
        INTEGER revision_desde FK
        INTEGER revision_hasta FK
    }

    reglas {
        INTEGER id PK
        TEXT lengua
        TEXT clave
        TEXT valor
        TEXT desde
        TEXT hasta
        TEXT origen
        INTEGER revision_desde FK
        INTEGER revision_hasta FK
    }

    es_funcional {
        TEXT palabra PK
        TEXT categoria PK
        TEXT valor
    }

    morfologia {
        TEXT tipo
        TEXT forma
        TEXT lema
        TEXT tiempo
        INTEGER persona
        TEXT numero
        INTEGER acento
    }

    plural_es {
        TEXT fin
        TEXT quita
        TEXT anade
        INTEGER orden PK
    }

    numeros {
        TEXT lengua PK
        INTEGER valor
        TEXT palabra PK
    }

    senales {
        INTEGER id PK
        INTEGER dia
        TEXT voz
        TEXT transcripcion
        TEXT salida
        TEXT origen
        TEXT cargada
        INTEGER revision_id FK
    }

    instantaneas {
        INTEGER revision_id PK, FK
    }

    numeros_revision {
        INTEGER revision_id PK, FK
        TEXT lengua PK
        INTEGER valor
        TEXT palabra PK
    }

    funcional_revision {
        INTEGER revision_id PK, FK
        TEXT palabra PK
        TEXT categoria PK
        TEXT valor
    }

    morfologia_revision {
        INTEGER revision_id PK, FK
        TEXT tipo PK
        TEXT forma PK
        TEXT lema PK
        TEXT tiempo PK
        INTEGER persona PK
        TEXT numero PK
        INTEGER acento
    }

    plural_revision {
        INTEGER revision_id PK, FK
        TEXT fin
        TEXT quita
        TEXT anade
        INTEGER orden PK
    }

    correcciones_lexicas {
        TEXT lengua PK
        TEXT palabra PK
        TEXT anterior PK
        TEXT nuevo PK
        INTEGER revision_id FK
        TEXT origen
        INTEGER linea
    }

    preguntas {
        INTEGER id PK
        TEXT fecha
        TEXT original
        TEXT normalizado
        TEXT corregido
        TEXT estado
        TEXT motivo
        TEXT arbol
        INTEGER revision_id FK
    }

    correcciones {
        INTEGER id PK
        INTEGER pregunta_id FK
        TEXT original
        TEXT corregida
        INTEGER distancia
    }

    traducciones {
        INTEGER id PK
        INTEGER pregunta_id FK
        TEXT lengua
        TEXT texto
        INTEGER valida
        TEXT detalle
        TEXT lexico_ids
        TEXT reglas_ids
        TEXT lexico_generacion_ids
        TEXT reglas_generacion_ids
        TEXT lexico_validacion_ids
        TEXT reglas_validacion_ids
        INTEGER validacion_ejecutada
        INTEGER trazabilidad_version
    }

    evidencias_lexicas {
        INTEGER id PK
        INTEGER lexico_id FK
        INTEGER senal_id FK
        INTEGER revision_id FK
        TEXT lengua
        TEXT tipo
        TEXT certeza
        TEXT palabra
        TEXT significado
        TEXT origen
        INTEGER linea
        TEXT detalle
    }

    revisiones |o..o{ lexico : inicia_vigencia
    revisiones |o..o{ lexico : finaliza_vigencia
    revisiones |o..o{ reglas : inicia_vigencia
    revisiones |o..o{ reglas : finaliza_vigencia

    revisiones ||--o| instantaneas : identifica
    revisiones ||--o{ numeros_revision : conserva
    revisiones ||--o{ funcional_revision : conserva
    revisiones ||--o{ morfologia_revision : conserva
    revisiones ||--o{ plural_revision : conserva

    revisiones ||..o{ correcciones_lexicas : incorpora
    revisiones |o..o{ senales : incorpora
    revisiones |o..o{ preguntas : contextualiza
    revisiones |o..o{ evidencias_lexicas : registra

    preguntas ||..o{ correcciones : contiene
    preguntas ||..o{ traducciones : produce

    lexico ||..o{ evidencias_lexicas : respalda
    senales |o..o{ evidencias_lexicas : fundamenta
```

*Figura 7. Diagrama entidad-relación del modelo de datos SQLite.*

Las siglas PK y FK representan claves primarias y claves foráneas, respectivamente.

Las tablas auxiliares vigentes no poseen relaciones físicas directas con sus correspondientes tablas históricas. Las instantáneas se construyen mediante operaciones de copia realizadas por la aplicación.

Las referencias léxicas y gramaticales almacenadas como listas dentro de `traducciones` tampoco se representan como claves foráneas físicas.

#### Relaciones y cardinalidades

| Entidad principal | Entidad relacionada | Cardinalidad |
|---|---|---|
| revisiones | lexico | Una revisión puede iniciar o finalizar múltiples versiones léxicas. |
| revisiones | reglas | Una revisión puede iniciar o finalizar múltiples versiones gramaticales. |
| revisiones | instantaneas | Una revisión puede disponer de una instantánea completa. |
| revisiones | Tablas auxiliares históricas | Una revisión puede contener múltiples registros auxiliares. |
| revisiones | correcciones_lexicas | Una revisión puede incorporar múltiples correcciones semánticas. |
| revisiones | senales | Una revisión puede incorporar múltiples señales. |
| revisiones | preguntas | Una revisión puede contextualizar múltiples preguntas. |
| revisiones | evidencias_lexicas | Una revisión puede registrar múltiples evidencias. |
| preguntas | correcciones | Una pregunta puede contener múltiples correcciones ortográficas. |
| preguntas | traducciones | Una pregunta puede contener múltiples registros de traducción según el esquema físico. |
| lexico | evidencias_lexicas | Una versión léxica puede disponer de múltiples evidencias. |
| senales | evidencias_lexicas | Una señal puede respaldar múltiples asociaciones léxicas. |

La aplicación genera resultados para dos lenguas: Kethari y Ozh. La restricción de exactamente dos traducciones completas y aprobadas se verifica durante la autorización lógica.

El esquema SQL no establece una restricción UNIQUE sobre la combinación de pregunta y lengua. Por tanto, la consistencia de esa combinación depende del procedimiento de procesamiento y de las verificaciones de autorización.

### 6.5. Procedencia y evidencias léxicas

La tabla `evidencias_lexicas` permite conservar la procedencia de las equivalencias lingüísticas.

| Campo | Tipo | Descripción |
|---|---|---|
| `id` | INTEGER | Identificador de la evidencia. |
| `lexico_id` | INTEGER | Versión léxica relacionada. |
| `senal_id` | INTEGER | Señal asociada, cuando corresponde. |
| `revision_id` | INTEGER | Revisión de incorporación, cuando es verificable. |
| `lengua` | TEXT | Kethari u Ozh. |
| `tipo` | TEXT | Clasificación de la procedencia. |
| `certeza` | TEXT | Grado de certeza de la asociación. |
| `palabra` | TEXT | Equivalencia alienígena relacionada. |
| `significado` | TEXT | Significado asociado. |
| `origen` | TEXT | Procedencia documental. |
| `linea` | INTEGER | Línea del archivo de origen, cuando está disponible. |
| `detalle` | TEXT | Información complementaria de la evidencia. |

La clave primaria corresponde al campo `id`.

Las claves foráneas relacionan las evidencias con las tablas `lexico`, `senales` y `revisiones`.

La referencia a una versión léxica es obligatoria. La referencia a una señal es obligatoria para las evidencias de tipo `senal` y no se utiliza en los demás tipos.

Las evidencias pueden carecer de una revisión histórica verificable cuando proceden de registros anteriores al mecanismo de versionamiento.

Las restricciones de unicidad impiden registrar repetidamente una misma asociación documental o lingüística.

Los tipos de evidencia y grados de certeza se describen en la sección 5.7.

### 6.6. Integridad y consistencia de la información

La integridad del modelo se mantiene mediante claves primarias, claves foráneas, restricciones de unicidad, comprobaciones de valores, transacciones y validaciones realizadas por la aplicación.

| Mecanismo | Finalidad |
|---|---|
| Claves primarias | Identificar inequívocamente los registros. |
| Claves foráneas | Relacionar las entidades correspondientes. |
| Restricciones UNIQUE | Evitar duplicaciones específicas. |
| Restricciones CHECK | Limitar determinados valores y combinaciones. |
| Transacciones | Evitar persistir operaciones incompletas. |
| Validaciones de aplicación | Comprobar estados, cantidades de resultados y referencias lingüísticas. |
| Migraciones | Incorporar modificaciones del esquema conservando los datos existentes. |

Las operaciones de carga y procesamiento se ejecutan mediante transacciones para evitar estados parcialmente actualizados.

Cuando se produce un fallo técnico, las operaciones incompletas se revierten y se conserva la pregunta original siempre que la base de datos permita registrar el diagnóstico.

La recuperación actúa exclusivamente sobre preguntas que permanecen en estado `procesando`.

Los registros históricos inconsistentes se muestran con una advertencia y no reciben autorización de transmisión.

Las referencias almacenadas como listas y las reglas de autorización lógica se comprueban mediante la aplicación, dado que no todas estas restricciones están representadas directamente en el esquema SQL.

### 6.7. Consultas históricas y recuperación de información

La interfaz de línea de comandos permite consultar el conocimiento y el historial sin modificar los registros existentes.

| Comando | Finalidad |
|---|---|
| `revisiones` | Consultar las revisiones del conocimiento incorporado. |
| `palabra` | Consultar equivalencias y significados vigentes o históricos. |
| `evidencias` | Recuperar la procedencia de las equivalencias por término, revisión o fecha. |
| `historial` | Consultar preguntas, correcciones, traducciones, estados y referencias lingüísticas. |
| `recuperar` | Finalizar como error los procesamientos interrumpidos y eliminar sus resultados incompletos. |

El comando `recuperar` constituye una operación de mantenimiento que modifica los registros pendientes. Debe ejecutarse sin otras instancias del traductor procesando preguntas.

La información histórica se recupera mediante los identificadores de revisión, los intervalos de vigencia, las instantáneas y las referencias registradas durante la generación y validación.

El sistema no reconstruye información histórica que no fue almacenada originalmente ni atribuye revisiones o evidencias sin respaldo verificable.

## 7. Análisis de errores y limitaciones

El sistema incorpora mecanismos de detección, tratamiento y registro de errores durante el procesamiento lingüístico, la generación de traducciones, la validación y la persistencia de información.

Su propósito es evitar la generación de equivalencias sin respaldo y bloquear la autorización de resultados incompletos o inconsistentes.

### 7.1. Errores lingüísticos

| Situación | Comportamiento del sistema |
|---|---|
| Entrada con mayúsculas, tildes o signos de interrogación | Normaliza el texto conservando los metadatos necesarios. |
| Error ortográfico con candidato óptimo único | Aplica la corrección y registra la sustitución. |
| Empate entre candidatos ortográficos | Conserva la palabra original y genera un diagnóstico. |
| Palabra desconocida sin candidato admisible | Conserva la palabra y permite que las fases posteriores determinen su aceptación o rechazo. |
| Palabra desconocida de menos de tres letras | No aplica una corrección automática. |
| Candidato compuesto para una palabra individual | Descarta la sustitución automática. |
| Configuración del corrector ausente o inválida | Desactiva la corrección automática y genera un diagnóstico. |
| Palabra fuera del conocimiento lingüístico | Retiene la entrada cuando no puede interpretarla. |
| Ambigüedad entre pronombre y artículo | Considera la acentuación y el contexto sintáctico. |
| Ambigüedad entre pronombre y posesivo | Considera la función gramatical dentro del sintagma. |
| Artículo indefinido frente a cantidad explícita | Conserva la interpretación correspondiente a la estructura reconocida. |
| Discordancia entre sujeto y verbo | Rechaza la interpretación incompatible. |
| Forma regular incompatible con una conjugación irregular | Descarta la interpretación morfológica incompatible. |
| Características morfológicas inválidas | Descarta la interpretación correspondiente. |
| Alternativa sintáctica no válida | Restaura el estado necesario para evaluar otras alternativas. |
| Texto adicional después de una pregunta | Retiene la entrada cuando contiene elementos no consumidos por la gramática. |
| Estructura fuera de la gramática admitida | Retiene la entrada y registra un diagnóstico. |

### 7.2. Errores de generación y validación

| Situación | Comportamiento del sistema |
|---|---|
| Equivalencia léxica ausente | No inventa una palabra en la lengua de destino. |
| Regla gramatical requerida ausente o inválida | Rechaza la operación que depende de dicha regla. |
| Plantilla sintáctica inválida | Rechaza la configuración correspondiente. |
| Cantidad superior al máximo configurado | Rechaza la cantidad fuera de rango. |
| Desbordamiento aritmético | Impide aceptar una representación numérica inválida. |
| Dígito alienígena desconocido | Rechaza la conversión o interpretación correspondiente. |
| Representación numérica mal formada | Rechaza componentes vacíos, dígitos inválidos o ceros iniciales innecesarios. |
| Traducción incompatible con la representación intermedia | El validador no aprueba el resultado. |
| Traducción aprobada únicamente en una lengua | Conserva el resultado parcial sin autorizar la transmisión completa. |
| Señal con voz desconocida | Conserva la información recibida sin inventar una transcripción. |
| Señal con varias interpretaciones posibles | Registra la lectura obtenida y su advertencia de ambigüedad. |

### 7.3. Errores de persistencia y consistencia

| Situación | Comportamiento del sistema |
|---|---|
| Archivo de conocimiento con directivas inválidas | Revierte la carga y conserva el conocimiento anterior. |
| Recarga de información previamente incorporada | Evita duplicaciones y reactivaciones históricas no intencionadas. |
| Fallo técnico durante la persistencia | Revierte las operaciones incompletas y registra el diagnóstico cuando es posible. |
| Operación SQL omitida silenciosamente | Comprueba los registros afectados y evita finalizar incorrectamente el procesamiento. |
| Procesamiento interrumpido | Permite recuperar la pregunta mediante el comando `recuperar`. |
| Historial inconsistente | Informa la inconsistencia y bloquea la autorización lógica. |
| Información histórica no disponible | Conserva la ausencia del dato sin reconstruir información ficticia. |

La recuperación de procesamientos interrumpidos conserva las preguntas originales y no modifica los registros previamente finalizados.

### 7.4. Limitaciones lingüísticas

El sistema reconoce un subconjunto del español y de las lenguas alienígenas definido por el conocimiento disponible y las estructuras contempladas por la implementación.

Las principales limitaciones son:

- Las preguntas de respuesta afirmativa o negativa que no contienen signos interrogativos ni otros indicadores reconocibles pueden interpretarse como afirmaciones.
- La gramática admite una estructura verbal principal por oración, incluyendo las construcciones perifrásticas contempladas.
- No se admite de manera general la coordinación de oraciones, las subordinadas, los adjetivos ni los complementos verbales complejos.
- El reconocimiento de adverbios se limita a las categorías contempladas por la gramática y el conocimiento disponible.
- El plural nominal de Ozh no dispone de un marcador obligatorio equivalente al de Kethari.
- La raíz verbal corresponde a la raíz léxica obtenida del infinitivo y no representa necesariamente las variaciones superficiales de las conjugaciones irregulares.
- Las reglas externas de concordancia se limitan a las categorías de sujetos contempladas por el analizador.
- El reconocimiento de construcciones perifrásticas se limita al patrón auxiliar conjugado, preposición e infinitivo configurado en el conocimiento lingüístico.
- Las formas verbales que admiten varias interpretaciones temporales pueden requerir información contextual adicional para determinar inequívocamente su significado.
- La normalización reconoce los caracteres contemplados por la implementación, pero no constituye un procedimiento general de normalización Unicode.
- La corrección ortográfica utiliza distancia de edición y no realiza una evaluación semántica general del contexto.
- La conversión de cantidades escritas en letras antes de la corrección puede limitar la reconstrucción de determinadas expresiones numéricas que contienen errores ortográficos.

### 7.5. Limitaciones del conocimiento y de la interpretación

Las equivalencias lingüísticas dependen del manual y de las actualizaciones incorporadas al sistema.

La actualización mediante archivos externos permite modificar el conocimiento soportado por la arquitectura, pero no garantiza el reconocimiento automático de categorías gramaticales completamente nuevas.

La selección de partículas evidenciales de Ozh durante la generación constituye una convención de implementación. La discrepancia temporal identificada en la señal Ozh del día 4 se conserva como una limitación pendiente de aclaración, según lo documentado en la sección 5.9.

Las asociaciones léxicas obtenidas mediante señales representan interpretaciones derivadas del conocimiento disponible. No constituyen necesariamente confirmaciones independientes de los significados.

El sistema conserva las señales desconocidas y las equivalencias incompletas sin inventar información para completar las traducciones.

### 7.6. Limitaciones del historial y la autorización

La recuperación histórica depende de las revisiones, referencias y evidencias efectivamente almacenadas.

Los registros anteriores al mecanismo de versionamiento pueden carecer de información suficiente para reconstruir su contexto lingüístico exacto.

La recarga de archivos históricos no permite restaurar deliberadamente equivalencias anteriores. Una restauración intencionada requeriría un mecanismo explícito adicional.

Las garantías de consistencia del conocimiento dependen de que las modificaciones se realicen mediante los procedimientos de carga implementados.

La autorización de transmisión constituye una decisión lógica basada en los resultados de generación, validación y persistencia. El proyecto no implementa un dispositivo físico de transmisión de señales.

Las limitaciones identificadas delimitan el alcance del sistema y permiten diferenciar las funcionalidades verificadas de aquellas que requieren ampliaciones posteriores.

## 8. Uso de herramientas de inteligencia artificial (declaración)

Durante el desarrollo del proyecto Expediente Axios se utilizaron herramientas de inteligencia artificial como apoyo para el análisis del problema, la implementación, la verificación y la documentación técnica.

### 8.1. Herramientas utilizadas

| Herramienta | Utilización |
|---|---|
| Claude (Anthropic) | Apoyo durante el análisis inicial del enunciado, la propuesta de arquitectura y la generación inicial de código y documentación. |
| ChatGPT (OpenAI) | Revisión de requisitos, análisis del código existente, identificación de problemas, propuesta de modificaciones, diseño de pruebas y actualización de la documentación técnica. |

### 8.2. Aplicación durante el desarrollo

La asistencia de inteligencia artificial se utilizó en actividades relacionadas con:

- Análisis de los requisitos del proyecto.
- Revisión de los componentes implementados.
- Identificación de inconsistencias lingüísticas y técnicas.
- Propuesta de modificaciones al código Zig.
- Diseño de pruebas automatizadas y casos de regresión.
- Elaboración de procedimientos de verificación de SQLite.
- Actualización de la gramática BNF y los autómatas.
- Documentación de decisiones, restricciones y limitaciones.

### 8.3. Verificación de los resultados

Las propuestas obtenidas mediante estas herramientas fueron incorporadas y verificadas en el entorno local de desarrollo mediante Zig 0.14.1.

La verificación incluyó compilaciones, pruebas automatizadas, ejecución del traductor, comprobaciones de persistencia y consultas históricas.

Los resultados de las pruebas corresponden a ejecuciones realizadas sobre el proyecto y no a estimaciones generadas por las herramientas de inteligencia artificial.

Los cambios se registraron mediante Git, conservando la trazabilidad de las actividades realizadas.

### 8.4. Responsabilidad académica

La inteligencia artificial se utilizó como herramienta de asistencia durante el desarrollo.

Cada integrante es responsable de comprender, revisar, verificar y sustentar las funcionalidades, decisiones técnicas y modificaciones correspondientes a su participación.

Las limitaciones identificadas se documentan explícitamente y no se presentan como funcionalidades completamente resueltas cuando las comprobaciones realizadas no permiten demostrarlo.

## 9. Pruebas y resultados de verificación

El proyecto dispone de una suite de pruebas automatizadas implementada en `src/pruebas.zig`, complementada mediante comprobaciones funcionales del ejecutable y auditorías de persistencia en SQLite.

Las pruebas permiten verificar los componentes lingüísticos, las reglas externas, la generación, la validación, el versionamiento del conocimiento y la consistencia del historial.

### 9.1. Entorno y ejecución

| Elemento | Configuración |
|---|---|
| Lenguaje de implementación | Zig |
| Versión utilizada | 0.14.1 |
| Entorno de verificación | Windows |
| Motor de persistencia | SQLite |
| Archivo principal de pruebas | `src/pruebas.zig` |
| Corpus de regresión | `pruebas/pares.txt` |
| Fecha de verificación | 1 de diciembre de 2026 |

La compilación se realiza mediante:

```bash
zig build --summary all
```

La suite automatizada se ejecuta mediante:

```bash
zig build test --summary all
```

Las pruebas que requieren modificaciones temporales del conocimiento utilizan contextos o bases de datos aisladas, evitando modificar los archivos oficiales.

### 9.2. Distribución de las pruebas automatizadas

| Actividad | Componente verificado | Pruebas incorporadas | Total acumulado |
|---|---|---:|---:|
| AXF-01 | Verificación de la suite inicial | 0 | 12 |
| AXF-02 | Configuración gramatical externa y validación | 6 | 18 |
| AXF-03 | Conversión numérica y límites | 6 | 24 |
| AXF-04 | Versionamiento temporal del conocimiento | 27 | 51 |
| AXF-05 | Trazabilidad e historial de traducciones | 12 | 63 |
| AXF-06 | Procedencia y evidencias léxicas | 11 | 74 |
| AXF-07 | Normalización, lexer y corrector ortográfico | 29 | 103 |
| AXF-08 | Morfología, parser y representación intermedia | 31 | 134 |
| AXF-09 | Control de errores, transacciones y recuperación | 20 | 154 |
| AXF-10 | Regresión lingüística integral | 18 | 172 |
| AXF-11 | Actualización documental y verificación de regresión | 0 | 172 |
| AXF-12 | Raíces verbales, reglas externas del español y representación intermedia | 16 | 188 |
| Total | 12 pruebas iniciales y 176 adicionales | 176 | 188 |

**Evolución de la suite automatizada**

```mermaid
xychart-beta
    title "Evolucion de las pruebas automatizadas"
    x-axis ["AXF-01", "AXF-02", "AXF-03", "AXF-04", "AXF-05", "AXF-06", "AXF-07", "AXF-08", "AXF-09", "AXF-10"]
    y-axis "Pruebas aprobadas" 0 --> 180
    line [12, 18, 24, 51, 63, 74, 103, 134, 154, 172]
```

*Figura 8. Evolución acumulada de las pruebas automatizadas.*

Los detalles de las actividades y sus resultados individuales se conservan en `docs/REGISTRO_DESARROLLO.md`.

### 9.3. Verificación de los componentes

| Componente | Aspectos comprobados |
|---|---|
| Normalización | Caracteres españoles, posiciones originales, mayúsculas, acentuación, interrogación y cantidades. |
| Análisis léxico | Categorías de tokens, transiciones, límites y posiciones. |
| Corrección ortográfica | Distancia de Levenshtein, candidatos únicos, empates, umbrales externos y conservación de metadatos. |
| Morfología verbal | Formas regulares e irregulares, tiempo, persona, número y rechazo de interpretaciones inválidas. |
| Análisis sintáctico | Concordancia, interrogativos, negación, posesivos, cantidades, sujetos y retroceso. |
| Representación intermedia | Conservación de los atributos gramaticales y semánticos. |
| Generación | Equivalencias léxicas, plantillas externas, afijos y posiciones nominales. |
| Validación | Reconocimiento independiente, estructuras inválidas y correspondencia con la representación intermedia. |
| Conversión numérica | Bases, límites, desbordamientos, dígitos y conversiones inversas. |
| Versionamiento | Revisiones, intervalos, instantáneas, recargas y reconstrucción histórica. |
| Trazabilidad | Referencias por lengua y fase, persistencia y conservación histórica. |
| Evidencias léxicas | Procedencia, certeza, señales, correcciones y migraciones. |
| Procesamiento transaccional | Reversión de operaciones, recuperación, consistencia y autorización. |

#### Verificación de la configuración externa del español

La etapa final incorporó dieciséis pruebas automatizadas relacionadas con la obtención de raíces léxicas, las características morfológicas, la carga de reglas complementarias, la concordancia gramatical, el futuro perifrástico y la representación intermedia.

| Aspecto verificado | Resultado |
|---|---|
| Obtención de raíces léxicas | Aprobado |
| Interpretación de formas regulares e irregulares | Aprobado |
| Carga de quince reglas complementarias | Aprobado |
| Recarga idempotente del conocimiento | Aprobado |
| Reversión de cargas inválidas | Aprobado |
| Concordancia pronominal y nominal | Aprobado |
| Reconocimiento de construcciones perifrásticas | Aprobado |
| Conservación de la negación | Aprobado |
| Rechazo de construcciones incompatibles | Aprobado |
| Conservación de atributos morfológicos en la IR | Aprobado |
| Actualización externa de reglas | Aprobado |
| Tratamiento de configuraciones ausentes | Aprobado |
| Reconstrucción histórica de reglas | Aprobado |

Las pruebas de modificación del conocimiento se realizaron utilizando bases de datos y configuraciones aisladas.

Los resultados acumulados de la suite fueron de 188 pruebas aprobadas, sin fallos.

### 9.4. Regresión de los pares lingüísticos

La suite verifica los 52 pares originales almacenados en `pruebas/pares.txt`.

El corpus contiene entradas que deben traducirse correctamente y entradas cuyo resultado esperado es el rechazo.

| Resultado esperado | Cantidad | Resultado obtenido |
|---|---:|---|
| Preguntas traducidas y autorizadas | 45 | 45 |
| Preguntas retenidas y no autorizadas | 7 | 7 |
| Total de pares verificados | 52 | 52 |
| Fallos de regresión | 0 | 0 |

Las siete preguntas retenidas corresponden a casos de rechazo esperado. No representan fallos de la suite.

La comprobación integral verifica las traducciones, sus estados y la autorización lógica correspondiente.

### 9.5. Verificación de las señales oficiales

El sistema incorpora las señales oficiales de las semanas 1 y 2.

| Origen | Kethari | Ozh | Voz desconocida | Total |
|---|---:|---:|---:|---:|
| Semana 1 | 7 | 7 | 1 | 15 |
| Semana 2 | 3 | 3 | 0 | 6 |
| Total | 10 | 10 | 1 | 21 |

Las comprobaciones verifican:

- Incorporación de las 21 señales oficiales.
- Reconocimiento lingüístico de las 20 señales con transcripción interpretable.
- Conservación de la señal de voz desconocida.
- Ausencia de asociaciones léxicas inventadas para la señal desconocida.
- Independencia entre partículas evidenciales y marcadores temporales de Ozh.
- Incorporación de la corrección semántica oficial de `teka`.
- Conservación de las equivalencias históricas.
- Actualización de la configuración inclusiva y exclusiva de nosotros.

El reconocimiento de una señal no implica necesariamente una coincidencia completa con todos los atributos de la salida oficial del decodificador.

La discrepancia temporal de la señal Ozh del día 4 se documenta en la sección 5.9.

### 9.6. Verificación numérica

Las pruebas realizan conversiones exhaustivas de ida y vuelta para todos los valores comprendidos entre 0 y 9999 en ambas lenguas alienígenas.

| Indicador | Resultado |
|---|---:|
| Cantidades verificadas en Kethari | 10.000 |
| Cantidades verificadas en Ozh | 10.000 |
| Conversiones de ida y vuelta | 20.000 |
| Operaciones individuales de conversión | 40.000 |
| Valores numéricos de referencia | 13 |
| Fallos | 0 |

Cada conversión de ida y vuelta comprende la generación de la representación alienígena y su interpretación posterior como cantidad decimal.

Los valores de referencia se verifican en ambas lenguas.

Las pruebas también comprueban representaciones inválidas, ausencia de configuración, límites y desbordamientos aritméticos.

### 9.7. Verificación de la persistencia

Además de las pruebas automatizadas, se realizaron auditorías específicas sobre bases de datos SQLite y sobre el ejecutable compilado.

| Auditoría | Comprobaciones aprobadas |
|---|---:|
| Versionamiento temporal e integridad de SQLite | 30/30 |
| Persistencia de referencias lingüísticas | 161/161 |
| Consultas de trazabilidad histórica | 24/24 |
| Correcciones léxicas consecutivas | 14/14 |
| Migración de evidencias léxicas | 28/28 |
| Procesamiento transaccional y recuperación | 44/44 |

Estas auditorías corresponden a ejecuciones realizadas durante las actividades respectivas. Sus comprobaciones no se suman al número de pruebas automatizadas de Zig.

En una base de datos nueva, la incorporación del manual y de las señales oficiales permitió verificar tres revisiones, tres instantáneas y 21 señales.

La auditoría de procedencia léxica obtuvo la siguiente distribución:

| Tipo de evidencia | Cantidad |
|---|---:|
| Manual | 88 |
| Señal | 74 |
| Corrección | 1 |
| Herencia | 1 |
| Total | 164 |

Las cantidades corresponden al conjunto de conocimiento utilizado durante dicha auditoría y pueden variar cuando se incorporan nuevas actualizaciones.

Las pruebas de migración comprobaron la conservación de los datos anteriores y la ausencia de atribuciones históricas sin respaldo.

### 9.8. Resultados consolidados

La última ejecución de la suite automatizada obtuvo los siguientes resultados:

| Indicador | Resultado |
|---|---|
| Versión de Zig | 0.14.1 |
| Compilación | 3/3 pasos satisfactorios |
| Pruebas automatizadas | 188/188 aprobadas |
| Pruebas iniciales | 12 |
| Pruebas adicionales | 176 |
| Tasa de aprobación de la suite | 100 % |
| Pares de regresión | 52/52 |
| Preguntas traducidas y autorizadas del corpus | 45 |
| Preguntas retenidas correctamente del corpus | 7 |
| Señales oficiales incorporadas | 21 |
| Señales interpretables reconocidas | 20 |
| Señales sin transcripción | 1 |
| Conversiones numéricas de ida y vuelta | 20.000 |
| Valores numéricos de referencia | 13 |
| Reglas complementarias del español | 15 |
| Pruebas incorporadas en AXF-12 | 16 |
| Código de salida de compilación | 0 |
| Fallos de la suite | 0 |
| Código de salida de las pruebas | 0 |

Salida representativa de la ejecución:

```text
pares: 52 probados, 0 fallos

AXF-03: kethari: 10000 cantidades verificadas
AXF-03: ozh: 10000 cantidades verificadas
AXF-03: total 20000 conversiones de ida y vuelta sin fallos
AXF-03: 13 valores de referencia verificados en ambas lenguas

AXF-10: regresion integral: 52 pares
AXF-10: traducidas y autorizadas: 45
AXF-10: retenidas y no autorizadas: 7

AXF-10: senales oficiales: 21
AXF-10: senales kethari: 10
AXF-10: senales ozh: 10
AXF-10: senales interpretadas: 20
AXF-10: senales sin transcripcion: 1

AXF-12 CP-13: Ellos van a llegar
IR: (oracion tipo=afirmacion interr=- neg=no tiempo=futuro verbo=llegar raiz=lleg persona=3 numero=plural futuro_perifrastico=si sujeto=(np pron=ellos) objeto=-)

AXF-12 CP-13: Nosotros no vamos a enviar mensajes
IR: (oracion tipo=afirmacion interr=- neg=si tiempo=futuro verbo=enviar raiz=envi persona=1 numero=plural futuro_perifrastico=si sujeto=(np pron=nosotros sentido=excl) objeto=(np nombre=mensaje plural))

Build Summary: 3/3 steps succeeded; 188/188 tests passed
```

Durante la ejecución también aparecen diagnósticos correspondientes a pruebas de rechazo de archivos con directivas inválidas. Estos mensajes forman parte de las comprobaciones negativas esperadas.

### 9.9. Alcance de la verificación

La aprobación de la suite demuestra que los casos implementados obtuvieron los resultados esperados.

El porcentaje de aprobación de las pruebas no equivale a un porcentaje de cobertura del código fuente ni demuestra el reconocimiento de todas las construcciones posibles del español.

Tampoco implica que todas las interpretaciones lingüísticas obtenidas a partir de las señales constituyan significados confirmados de manera independiente.

Las limitaciones del sistema se conservan en las secciones 5.9 y 7.

El manual, los archivos oficiales de señales y el corpus original de regresión permanecieron sin modificaciones durante las actividades de revisión y ampliación de pruebas.
