# AGENTS.md

Editor PDF local-first en Flutter. Este archivo cubre **la verificación de documentación de
dependencias**. Las reglas de arquitectura, licencias y flujo de trabajo del proyecto están en
`docs/ROADMAP.md`, que manda sobre este archivo.

## Documentación actualizada (MCP context7)

Este proyecto tiene disponible el **MCP de context7** (https://context7.com/). Antes de proponer
código para las dependencias listadas abajo, consulta la documentación de la **versión exacta
instalada** — no la última publicada, no la que recuerdes.

context7 indexa **pub.dev**, no solo npm. Para este repo es especialmente necesario: está en
Riverpod 3 y Freezed 3, y **prácticamente todo ejemplo publicado de las 2.x no compila**.

### Flujo

1. `resolve-library-id` con el nombre del paquete.
2. `query-docs` con el ID resuelto, la versión de la tabla y el tema concreto.
3. Si la versión exacta no está indexada, usa la minor más cercana **por debajo** y di
   explícitamente en la respuesta qué versión consultaste.

Comprobar que está disponible antes de confiar en él: `claude mcp list` → `context7` Connected
(en OpenCode, `opencode mcp list`). Si no lo está, **dilo en la respuesta** y sigue con
conocimiento propio; no finjas haberlo consultado.

**IDs útiles ya resueltos** (evita repetir `resolve-library-id` en cada sesión):

| Paquete            | ID a usar                                  | Aviso                                                        |
| ------------------ | ------------------------------------------ | ------------------------------------------------------------ |
| `flutter_riverpod` | `/websites/pub_dev_flutter_riverpod_3_3_1` | **Versión exacta de la instalada.** Es el que hay que usar   |
| `riverpod` (guías) | `/rrousselgit/riverpod`                    | Tiene `riverpod-v3.0.2`; útil para conceptos, no para la API |
| `freezed`          | `/rrousselgit/freezed`                     | ⚠️ **Sin versiones pineables** — ver aviso abajo             |

⚠️ **`freezed` no se puede pinear en context7.** Solo existe la entrada genérica, que sigue `master`.
Y la versión instalada aquí es una **preliberación** (ver tabla). Para freezed, la referencia fiable
es su `migration_guide.md` de v2→v3, no los ejemplos sueltos.

⚠️ **Los snippets de context7 no están escritos para el `analysis_options.yaml` de este repo.**
`flutter_lints` 6 es bastante más estricto que el 3/4 que asumen los ejemplos. Pasa siempre
`flutter analyze` (0 issues esperado) antes de dar por buena una respuesta.

### Versiones instaladas (fuente de verdad: `pubspec.lock`)

Versiones **resueltas del lockfile**, no los rangos `^` del `pubspec.yaml`.

| Paquete              | Versión           | Nota                                                     |
| -------------------- | ----------------- | -------------------------------------------------------- |
| Flutter SDK          | **3.44.1** stable | Fijado en `.tool-versions`                               |
| Dart SDK             | **3.12.1**        | `environment: sdk: ^3.12.1`                              |
| `flutter_riverpod`   | **3.3.1**         | ⚠️ **v3, no v2**                                         |
| `riverpod` (core)    | **3.2.1**         | Transitiva; la API pública se usa vía `flutter_riverpod` |
| `freezed`            | **3.2.6-dev.1**   | ⚠️ **v3 y además preliberación** — ver abajo             |
| `freezed_annotation` | **3.1.0**         |                                                          |
| `pdfrx`              | **2.4.3**         | ⚠️ v2 reescribió la API de widgets respecto a v1         |
| `pdf`                | **3.12.0**        | Generación de PDF para exportar                          |
| `printing`           | **5.14.3**        | Acompaña a `pdf`                                         |
| `file_selector`      | **1.1.0**         |                                                          |
| `json_annotation`    | **4.12.0**        | Con `json_serializable` **6.14.0**                       |
| `build_runner`       | **2.15.0**        |                                                          |
| `uuid`               | **4.5.3**         |                                                          |
| `path_provider`      | **2.1.5**         |                                                          |
| `flutter_lints`      | **6.0.0**         | ⚠️ v6: reglas bastante más estrictas que 3/4             |

### Trampas de versión (consultar también — aquí el modelo suele asumir mal)

| Paquete            | Versión         | Trampa                                                                                                                                      |
| ------------------ | --------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `flutter_riverpod` | **3.3.1**       | Es **v3**: `StateProvider` y `StateNotifierProvider` están deprecados a favor de `Notifier` / `AsyncNotifier`. Los ejemplos 2.x no compilan |
| `AsyncValue`       | (Riverpod 3)    | `valueOrNull` **desapareció** en v3: el accesor es `value`. `when`/`maybeWhen`/`whenData` en cambio **siguen vigentes** — ver abajo         |
| `freezed`          | **3.2.6-dev.1** | Es **v3**: `sealed`/`abstract` explícito obligatorio, y **ya no genera `.when` / `.map`** (no están deprecados: no existen)                 |
| `pdfrx`            | **2.4.3**       | Es **v2**: la API de widgets se reescribió respecto a v1                                                                                    |
| `flutter_lints`    | **6.0.0**       | Es **v6**: código que pasaba el analyze con 3/4 puede no pasarlo aquí                                                                       |
| Dart SDK           | **3.12.1**      | Muy por delante del 3.19/3.24 de Flutter que se asume por defecto                                                                           |

### ⚠️ `freezed` está en una preliberación

`pubspec.yaml` pide `^3.2.5`, pero `pubspec.lock` resuelve a **`3.2.6-dev.1`**, que es una versión
de desarrollo. Consecuencias prácticas:

- La doc publicada corresponde a las estables 3.2.x. Puede haber diferencias no documentadas.
- **No "arregles" el lockfile** bajando a la estable por iniciativa propia: cambiar la versión de un
  generador de código obliga a regenerar todo y es una decisión del propietario, no una limpieza.
- Si algo generado no cuadra con la doc, dilo en la respuesta antes de tocar nada.

### `.when()` — dos cosas distintas que NO hay que unificar

Este es el error más fácil de cometer en este repo. Hay tres usos de `.when(` y **ninguno se toca**:

1. **`AsyncValue.when(...)`** (Riverpod) — en `viewer_screen.dart` y `thumbnail_rail.dart`.
   **Sigue plenamente vigente en flutter_riverpod 3.3.1**, verificado en su doc: `when`, `maybeWhen`,
   `whenData`, `whenOrNull`, `map`, `maybeMap` siguen existiendo. No está deprecado.
2. **`Result.when(...)`** — método **escrito a mano** en `lib/core/result/result.dart`. `Result` es
   una `sealed class` propia, sin freezed ni code-gen. Es código del proyecto, no de una librería.
3. **`Iterable.map(...)`** — el `map` de Dart de toda la vida.

Lo que Freezed 3 eliminó es el `.when`/`.map` **que generaba él** para sus uniones. Este repo ya no
lo usa: sus uniones freezed (`Annotation`, `PageRect`, `PdfPoint`) se consumen con `switch`
expression y pattern matching. **No propagues la eliminación de freezed a los otros dos casos.**

### ⚠️ `valueOrNull` existe en `Result`, pero NO en `AsyncValue`

La otra cara de la misma confusión, y ésta sí rompe la compilación:

| Tipo                         | Accesor correcto | `valueOrNull`                    |
| ---------------------------- | ---------------- | -------------------------------- |
| `Result<T>` (del repo)       | `valueOrNull`    | ✅ existe — escrito a mano       |
| `AsyncValue<T>` (Riverpod 3) | `value`          | ❌ **no existe** — era API de v2 |

Verificado en el fuente instalado (`riverpod-3.2.1/lib/src/core/async_value.dart:551`):
`ValueT? get value`. Escribir `asyncValue.valueOrNull` da `undefined_getter` en el analyze.
Dentro de un `AsyncNotifier`, para leer el estado actual: `state.value ?? const []`.

### ⚠️ `flutter_lints` 6 rechaza `(_, __)`

Comprobado ejecutando el analyze: la regla `unnecessary_underscores` marca como issue el idioma
clásico de descartar varios parámetros con guiones bajos crecientes. En callbacks como el `error`
de `AsyncValue.when` hay que escribir `(_, _)`, no `(_, __)`.

Es representativo del resto: casi todos los ejemplos publicados de Riverpod y Flutter usan `(_, __)`
porque se escribieron con `flutter_lints` 3/4. **Copiar un snippet y dar por bueno el resultado sin
pasar `flutter analyze` es el fallo más probable en este repo.**

### Convenciones que no se deducen de la doc

- **Providers escritos a mano, sin code-gen.** `riverpod_annotation` y `riverpod_generator` **no
  están instalados**. El patrón del repo es declarar la clase y el provider explícitamente:

  ```dart
  class CurrentPageNotifier extends Notifier<int> {
    @override
    int build() => 0;
    void set(int pageNumber) => state = pageNumber;
  }

  final currentPageProvider =
      NotifierProvider<CurrentPageNotifier, int>(CurrentPageNotifier.new);
  ```

  La doc de Riverpod empuja fuerte hacia `@riverpod` con generación de código. **No introduzcas
  code-gen de Riverpod**: añadiría dos dependencias y rompería el estilo de los 8 providers actuales.

- **Uniones freezed con `sealed` + pattern matching**, nunca `when`/`map`. Tras editar una entidad:
  `dart run build_runner build --delete-conflicting-outputs`.
- `domain` no importa Flutter ni librerías externas; `presentation` no importa `data`.
- Identificadores en inglés, textos de UI en español.

### Límites

- context7 sirve para **verificar**, no para migrar. No apliques cambios de versión ni
  "modernices" código que funciona sin que se pida explícitamente.
- Si la doc actual recomienda un patrón distinto al que ya usa el repo, **no reescribas**:
  señálalo y sigue la convención existente salvo que el propietario decida lo contrario.
- Activación **reactiva y acotada**: solo código nuevo o modificado en la tarea en curso.
  Nunca como barrido ("revisa todo el proyecto contra la doc actual").
- No lo uses para lógica de negocio, refactors o debugging propio — solo para la API del paquete.
- **Las restricciones del proyecto mandan sobre la doc oficial.** En particular la de licencias:
  solo MIT / BSD / Apache-2.0; Syncfusion y SDKs comerciales están prohibidos. Si context7
  recomienda un paquete que no cumple, no lo propongas.

## Comandos

```bash
flutter analyze                                        # 0 issues esperado
flutter test                                           # todos los tests
dart run build_runner build --delete-conflicting-outputs  # tras editar entidades con code-gen
flutter run -d windows
```

## Convenciones

- Mensajes de commit **en inglés**, imperativo, asunto conciso + cuerpo cuando
  el cambio no sea trivial. **Nunca** `Co-Authored-By` ni "Generated with...".
- No se hace `push` sin OK explícito del propietario. Los commits locales se
  acumulan.
- Formato de Markdown: Prettier por defecto. Tablas estilo GitHub-flavored.
