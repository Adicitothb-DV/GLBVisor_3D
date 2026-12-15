# GLBVisor — Contexto completo del proyecto

> Documento de contexto para la IA que programa (Freebuff) y para futuras sesiones de planeación.
> Léelo completo antes de ejecutar cualquier prompt. Última actualización: 12 de diciembre de 2026.
> Estado: prompts 1, 2, 3, 3.1, 3.2, 3.3 y 3.4 aplicados. **El Prompt 4 (pantalla de inicio) aún NO se ha aplicado.**

---

## 1. Qué es GLBVisor

App Android (solo Android) para **visualizar** archivos `.glb`. No edita, no exporta, no requiere cuenta ni internet.
Existe porque las apps de Android para ver GLB son de paga y las versiones web no gustan al dueño.

Prioridades, en orden:
1. **Optimización** (fluidez, batería, memoria, tamaño del APK).
2. **UX/flujo** limpio: abrir un modelo debe tomar 1 o 2 toques.
3. **Diseño minimalista y moderno** estilo Ubuntu/macOS. Nada de estética hacker ni oscuro saturado. Animaciones suaves donde aporten.

El dueño (Adrian) **no tiene PC ni Flutter instalado**. Todo se programa con Freebuff (IA) y se compila en **GitHub Actions**; el APK se descarga como artifact y se instala en el teléfono. No hay logcat ni depurador, por eso **los errores y diagnósticos deben verse en pantalla**.

---

## 2. Restricciones operativas (importante)

- Freebuff tiene **horas diarias limitadas** (se reinician a medianoche). Los prompts deben ser **compactos, de alcance acotado y de un solo tema**. No mezclar funciones grandes en un prompt.
- Se trabaja **prompt por prompt**, validando cada uno en el teléfono antes del siguiente.
- **Git lo hace Freebuff**, siempre al final de cada prompt: `git add -A`, commit descriptivo, `git pull --rebase origin main`, `git push origin main`. Si falla por credenciales, reportar el error exacto sin inventar nada.
- El único entorno de prueba real es el teléfono del dueño. Freebuff puede compilar en local (debug/release) y correr tests JVM/Dart, pero **no puede ver el render**. Todo lo que no pueda verificar debe declararlo.
- Verificar siempre versiones y APIs reales (pub.dev, Maven Central, documentación de Filament/Flutter). **No escribir APIs de memoria.**

---

## 3. Stack y versiones actuales

| Componente | Valor |
|---|---|
| Flutter | stable (CI y local: 3.50.3), Dart `^3.14.0` |
| UI | Material 3 con `material_ui: ^1.13.0` (paquete oficial que reemplaza el import deprecado de `material.dart`) |
| Lints | `flutter_lints: ^6.0.0` (include `flutter_lints/flutter.yaml`) |
| Fuente | Inter 4.1 (Regular 400, Medium 500, SemiBold 600), empaquetada en `assets/fonts/` |
| Motor 3D | **Google Filament 1.81.2** (`filament-android`, `gltfio-android`, `filament-utils-android`) desde Maven Central |
| Backend gráfico | OpenGL ES (se vio `OPENGL` en el dispositivo). Vulkan queda como evaluación futura |
| Android | `minSdk 26`, `compileSdk 37` (lo exige Filament 1.81.2), `targetSdk` el de la plantilla |
| Build | Gradle 9.5, AGP 9.3.1, Kotlin 2.4.20, Java 17 |
| `applicationId` / paquete | `com.glbvisor.glbvisor` |
| R8 en release | **desactivado** por estabilidad (reglas ProGuard ya referenciadas en `proguard-rules.pro`) |
| Tamaño APK release | arm64-v8a ≈ 23,6 MB; armeabi-v7a ≈ 19,5 MB; x86_64 ≈ 25,4 MB |

---

## 4. Flujo de compilación (sin PC)

Repositorio: **repo nuevo de GitHub exclusivo de GLBVisor** (no es el repo de pruebas anterior).

Workflows en `.github/workflows/`:
- `bootstrap-android.yml` — manual. Genera `android/` con `flutter create` en un directorio temporal **fuera del repo** y copia solo `android/`; luego aplica `tool/apply_android_overlay.py` (idempotente). Ya se ejecutó; `android/` está versionado. Solo se vuelve a usar para regenerar.
- `build-apk.yml` — se dispara en push a `main` y manualmente. Se salta si no existe `android/`. Corre `pub get`, `analyze` (solo errores bloquean) y `flutter build apk --release --split-per-abi`. Sube artifacts `GLBVisor-<run>-<abi>.apk` (retención 14 días). **El APK que se instala en el teléfono es `arm64-v8a`.**

**Fuente de verdad del código nativo:** `tool/android_overlay/` (Kotlin, ProGuard, tests). `android/` se mantiene sincronizado con el overlay mediante `tool/apply_android_overlay.py`. Cualquier cambio nativo debe hacerse en el overlay y sincronizarse a `android/`.

Lecciones del CI:
- Los pushes del `github-actions[bot]` **no** disparan otros workflows (hay que lanzar Build APK a mano tras un bootstrap).
- No usar pasos de respaldo/restauración de archivos: provocaron el fallo `cp: cannot stat .../backup/lib/main.dart`. Generar en carpeta temporal y copiar solo `android/`.
- La plantilla actual de Flutter usa Gradle Kotlin DSL (`build.gradle.kts`); los scripts deben soportar `.kts` y Groovy.

---

## 5. Arquitectura del visor

**Decisión central:** Filament renderiza **dentro de una textura de Flutter** (`Texture` + `TextureRegistry.SurfaceProducer`), no con PlatformView. Así los gestos y los controles flotantes (paneles de cristal) viven en Flutter sin conflictos de capas, y el rendimiento es mejor.

Reglas del lado nativo:
- **Un solo hilo dedicado** (`HandlerThread "glbvisor-render"`) es dueño de Engine, Renderer, Scene, View, Camera, SwapChain y gltfio. La lectura de archivos va en un executor de IO aparte (`glbvisor-io`) y luego se publica al hilo de render. El hilo principal solo toca `SurfaceProducer`.
- **Render bajo demanda** con `Choreographer`: no hay bucle continuo; solo se dibuja si hay cambios (`requestRender`), carga en curso o animación/auto-giro activos.
- Ciclo de vida: pausa al ir a segundo plano, reanuda al volver, destruye todo en `dispose`; la Surface puede recrearse (callbacks `onSurfaceAvailable` / `onSurfaceCleanup`).
- Iluminación: luz direccional + IBL (cubemap pequeño) con **respaldo de armónicos esféricos** (SH) si el KTX falla. Tone mapping ACES, MSAA 4x opcional, post-procesos pesados apagados.
- Carga de modelo: gltfio (`AssetLoader` + `ResourceLoader` + ubershader), recursos asíncronos, errores claros. El modelo se **centra y escala** (radio 1) para que cualquier tamaño use la misma cámara; la distancia de cámara se calcula con el aspecto real de la textura.

Canal: `MethodChannel("glbvisor/viewer")`.
Métodos actuales: `createViewer(widthPx, heightPx, clearColorArgb) → textureId`, `resize`, `loadModelAsset`, `setAutoRotate`, `setClearColor`, `dispose`, `getDiagnostics`, más acciones de depuración (fondo magenta, textura B vía `SurfaceTexture`, medir píxeles, sin culling, luz x4, sin IBL).
Códigos de error estables: `invalid_args`, `engine_error`, `load_failed`, `unsupported_extension`. Cada handler va en `try/catch(Throwable)` y devuelve `clase: mensaje`.
Argumentos numéricos siempre como `Number` (ver lección del cast Long→Int).

### Archivos principales

Kotlin (`tool/android_overlay/app/src/main/kotlin/com/glbvisor/glbvisor/`):
`MainActivity.kt`, y en `viewer/`: `FilamentRenderer.kt`, `ModelLoader.kt`, `ViewerSession.kt`, `GlbVisorViewerPlugin.kt`, `ViewerErrorCodes.kt`, `ChannelArgs.kt`, `ViewerFraming.kt`, `FlutterAssets.kt`, `GpuInfo.kt`. Tests JVM: `ChannelArgsTest`, `ViewerFramingTest` y pruebas de píxeles.

Dart (`lib/`):
- `core/theme/`: `app_colors.dart`, `app_theme.dart`, `app_motion.dart`, `app_spacing.dart`
- `core/widgets/`: `glass_panel.dart` (blur desactivable), `app_icon_button.dart` (48 dp), `app_button.dart`
- `features/viewer/`: `data/filament_channel.dart`, `viewer_controller.dart` (ChangeNotifier: idle, creating, loading, ready, error), `widgets/filament_view.dart`, `viewer_test_screen.dart`
- `main.dart` (todavía contiene la pantalla temporal **Design Preview**)

Assets: `assets/fonts/Inter-*.ttf`, `assets/models/test.glb` (Duck de Khronos, licencia SCEA anotada en README), `assets/ibl/studio_ibl.ktx` (522 600 B, generado con `cmgen` de Filament; el skybox se eliminó).

---

## 6. Sistema de diseño

Estilo limpio y suave: superficies con borde fino de 1 px, esquinas redondeadas (radios 12/16/24), elevación 0, un solo color de acento, paneles de cristal translúcidos sobre el visor. Material 3 con `ColorScheme` construido a mano. Tema **claro y oscuro automático según el sistema**.

| | Claro | Oscuro suave |
|---|---|---|
| Fondo | `#F5F5F7` | `#1C1C1E` |
| Superficie | `#FFFFFF` | `#2C2C2E` |
| Superficie elevada | `#FFFFFF` | `#3A3A3C` |
| Texto | `#1D1D1F` | `#F5F5F7` |
| Texto secundario | `#6E6E73` | `#98989D` |
| Borde/divisor | `#E5E5EA` | `#3A3A3C` |
| Acento (naranja cálido) | `#E95420` | `#FF7A45` |

Tipografía: Inter, números técnicos con cifras tabulares. Movimiento: 150 / 250 / 400 ms, curvas `easeOutCubic` y `easeInOutCubic`, transición de página fade + deslizamiento corto. Respetar `MediaQuery.disableAnimations`.
Espaciado: escala 4/8/12/16/24/32.

---

## 7. Historial: qué se ha hecho

| Paso | Resultado |
|---|---|
| 1 | Esqueleto Flutter, `.gitignore`, README, workflows `bootstrap-android` y `build-apk` |
| 2 | Sistema de diseño (temas, tipografía, motion, widgets base) y pantalla temporal Design Preview |
| 3 | Núcleo nativo Filament + Texture + plugin + pantalla Viewer Test + IBL + Duck de prueba |
| 3.1 | Bootstrap rehecho sin respaldo/restauración (generación en carpeta temporal). Commit `a1203e7` |
| 3.2 | Corregido el cast `Long→Int` (colores ARGB > `Int.MAX_VALUE`), validación de argumentos, try/catch global, panel de diagnóstico. Commits `31863ec`, `ceb048a` |
| 3.3 | IBL regenerado con `cmgen` (el anterior estaba truncado), respaldo SH, encuadre por aspecto, botones de prueba (fondo magenta, textura B). Commits `30b20ef`, `1f7bf71` |
| 3.4 | Ruta de assets de Flutter corregida (`flutter_assets/...` vía `FlutterLoader`), viewport explícito, medición de píxeles con `readPixels`, diagnóstico de renderables/materiales/GPU, toggles de prueba. Commit `dfdbbed` |

### Lecciones aprendidas (no repetir estos errores)

1. **Cast numérico:** Flutter envía enteros grandes por el canal como `Long`. Leer todo como `Number`.
2. **KTX truncado:** un archivo recortado a mano es inválido. Usar IBL generado con `cmgen`/oficial de Filament y verificar su carga.
3. **Rutas de assets:** los assets de Flutter viven bajo `flutter_assets/` en el APK; resolver siempre con `FlutterLoader.getLookupKeyForAsset`.
4. **Bot de GitHub:** sus pushes no disparan workflows.
5. **Disco:** compilar en la máquina de Freebuff puede agotar espacio (11 GB); borrar NDK/caché si falla con `No space left on device`. No es un fallo del código.
6. **Diagnóstico visible:** sin logcat, todo error relevante debe aparecer en pantalla con código y mensaje.

---

## 8. Estado actual (al 12 de diciembre de 2026)

- La app compila, se instala y la interfaz se muestra.
- El visor Filament crea el motor, carga el Duck (Carga 100 %), el IBL ya carga como `KTX · 22000`, y hay frames renderizándose (≈427 true / 1 false).
- En la última captura, **detrás del blur del panel de diagnóstico se alcanza a ver una mancha amarilla con naranja** (el pato y su pico). Es muy probable que el render ya funcione y el panel lo esté tapando. **Pendiente de confirmar** con el panel colapsado (botón chevron) y pulsando "Medir píxeles".
- Aún no hay: selector de archivos, gestos reales, pantalla de inicio real, caja envolvente, medidas, vistas predefinidas ni ajustes.
- Capturas y miniaturas de Recientes ya están implementadas; el flujo ahora tolera fallos de lectura directa del framebuffer y reduce el coste de generación de miniaturas.

### Problemas conocidos

1. **UI se encima con los botones del sistema.** La barra de navegación (salir / cambiar de app) y la barra de estado traspasan la app y tapan controles (por ejemplo el panel inferior con "Auto-giro"). Falta manejar insets/safe areas y el modo edge-to-edge.
2. **Color de fondo del visor no coincide con el tema.** Se ve beige/gris cálido frente al `#F5F5F7` del resto de la pantalla. Sospecha: el tone mapping (ACES) altera el color de limpieza. Corregir para que el fondo del visor sea idéntico al del tema (o degradado controlado).
3. **El panel de diagnóstico mezcla diagnóstico con herramientas** (fondo magenta, textura B, recargar modelo, sin culling, luz x4, sin IBL) y es grande: tapa el modelo.
4. **Design Preview sigue siendo la pantalla inicial** y muestra paleta/tipografías, que el dueño no quiere ver.
5. `Fondo magenta` y `Medir píxeles` no se han probado todavía en el dispositivo.

---

## 9. Qué falta por implementar (visión completa)

### 9.1 Funciones nuevas solicitadas por el dueño (inspiradas en otra app de paga)

Referencia visual: la app "GLB Viewer" de paga muestra el modelo con una **caja envolvente (hitbox) en alambre** con ejes de color (X rojo, Y verde, Z azul), un botón **Tamaño**, una barra inferior con **medidas "1.65 × 1.54 × 1.15 m"** y opción **"Leer en mm"**, y un botón que cicla las **vistas predefinidas** (se ve "Derecha").

Se quiere en GLBVisor:
- **Caja envolvente (hitbox)** del modelo, activable/desactivable, con ejes coloreados.
- **Medidas** (ancho × alto × profundo) con selector de unidad (m / cm / mm), calculadas en unidades reales del glTF (metros) incluyendo transformaciones de nodos.
- **Mover el modelo con el dedo**: orbitar, desplazar (pan) y zoom con pellizco; doble toque para reiniciar; inercia suave.
- **Vistas predefinidas**: Frente, Derecha, Atrás, Izquierda, Arriba, Abajo (más Isométrica por defecto), con transición animada de cámara (~300 ms, ease). Botón que cicla o abre selector.
- **Controles reorganizados:**
  - **Botón de diagnóstico a la derecha** (ícono propio) que abre/cierra el panel de diagnóstico (solo datos, sin botones de prueba).
  - **Menú de círculos desplegable a la izquierda** (speed dial): un círculo principal que, al tocarlo, despliega más círculos con las herramientas (fondo, luz, wireframe, caja, vistas, recargar, etc.). Los botones de prueba actuales migran aquí o a un submenú "Desarrollador" que se elimina o se oculta en la versión final.
- **Responsividad total:** respetar safe areas (barra de estado, barra de navegación de 3 botones o gestos, notch), orientación vertical y horizontal, pantallas pequeñas y grandes, sin desbordes ni controles tapados.

### 9.2 Funciones ya decididas (del plan original)

- Abrir archivos: selector del sistema (SAF), "Abrir con…" desde otras apps, URIs `content://`, archivos grandes sin copiar al heap.
- Recientes persistentes (nombre, tamaño, fecha, miniatura).
- Luz y entorno ajustables, fondo (colores/degradado), wireframe.
- Reproducción de animaciones del modelo (lista de animaciones, play/pausa, velocidad).
- Info del modelo: polígonos, vértices, texturas, materiales, tamaño de archivo, dimensiones.
- Captura de pantalla del visor (guardar/compartir).
- Pantalla de inicio nueva (ver §10, Prompt 4) y ajustes.
- Ícono de la app, splash, pulido final.

### 9.3 Decisiones de diseño de UX

- **Sin tabbar inferior.** La app hace una cosa; la navegación es Inicio → Visor, con Ajustes como ícono discreto.
- **Inicio:** título "GLBVisor" grande y llamativo + descripción corta + ilustración animada ligera + botón principal "Abrir archivo" + "Ver modelo de ejemplo" + lista de Recientes. **Sin paleta de colores ni tipografías de muestra.**
- **Visor:** inmersivo a pantalla completa; controles flotantes de cristal que se pueden ocultar con un toque; panel de diagnóstico compacto y plegable; menú de herramientas en círculos a la izquierda; botón de diagnóstico a la derecha.

---

## 10. Hoja de ruta de prompts (un tema por prompt)

Cada prompt termina con el paso de Git hecho por Freebuff y con una entrega que explique qué debe verse en pantalla.

| # | Tema | Estado |
|---|---|---|
| 4 | **Inicio nuevo** (sin paleta) + **base responsiva**: eliminar Design Preview, crear `home_screen.dart`, rutas, animaciones de entrada, estado vacío de Recientes, **edge-to-edge con insets/safe areas globales** (barra de estado y de navegación, notch, horizontal) | Redactado, **pendiente de ejecutar** |
| 5 | Abrir archivos: selector, "Abrir con…", `content://`, lectura eficiente, validación de GLB, errores amigables, recientes persistentes | Pendiente |
| 6 | Gestos táctiles: orbitar, pan, zoom, doble toque, inercia, límites de cámara, reinicio. **Corregir también el color de fondo (tone mapping)** | Pendiente |
| 7 | Rediseño de controles del visor: botón de **diagnóstico a la derecha**, **menú de círculos desplegable a la izquierda**, panel de diagnóstico compacto y separado de las herramientas, ocultar controles al tocar | Pendiente |
| 8 | **Caja envolvente + medidas + vistas predefinidas** (Frente/Derecha/Atrás/Izquierda/Arriba/Abajo) con transición animada y selector de unidades | Pendiente |
| 9 | Luz y entorno, fondos, wireframe, animaciones del modelo | Pendiente |
| 10 | Info del modelo y captura de pantalla | Pendiente |
| 11 | **Optimización a fondo** (ver §11) | Pendiente |
| 12 | Ajustes, ícono, splash, limpieza de herramientas de depuración, firma de release y pulido final | Pendiente |

### Notas de diseño técnico para los prompts 6 a 8

- **Gestos:** se manejan en Flutter y se envían al nativo como deltas agrupados por frame (no un mensaje por evento). Cámara orbital con yaw/pitch/distancia/objetivo; límites de pitch; zoom con límites relativos al tamaño del modelo; resolución dinámica o calidad reducida **solo mientras se interactúa**.
- **Caja envolvente:** dos opciones; Freebuff debe analizar y justificar. (a) **Nativa en Filament:** líneas con un material sin iluminación compilado con `matc` (del release de Filament) y guardado como asset `.filamat`, con colores por eje. (b) **Overlay en Flutter** proyectando las 8 esquinas con las matrices de cámara. Preferencia: (a), por sincronía exacta con el render y cero carga en Dart.
- **Medidas:** calcular con el bounding box del asset **antes** del escalado de encuadre y aplicando las transformaciones de nodos; asumir metros (convención glTF); formatear con cifras tabulares.
- **Vistas predefinidas:** convención glTF (+Y arriba, el frente del modelo mira hacia +Z). Frente = cámara en +Z, Derecha = +X, Atrás = −Z, Izquierda = −X, Arriba = +Y, Abajo = −Y. Mantener distancia y objetivo, animar la rotación con interpolación suave.
- **Menú de círculos (speed dial):** círculo principal con animación escalonada de los secundarios, áreas táctiles de 48 dp, se cierra al tocar fuera, accesible (semántica/tooltips), ubicado según safe areas.

---

## 11. Optimización (principios y lista de verificación para el prompt 11)

- Cero frames cuando no hay cambios; animaciones solo mientras hacen falta.
- Calidad adaptativa: bajar resolución/MSAA durante gestos y subirla al soltar.
- Carga de archivos grandes: no copiar por el canal; leer en el lado nativo desde el URI con `ByteBuffer` directo o archivo mapeado; límites y avisos para modelos muy pesados; cancelar cargas obsoletas.
- Liberar Asset, texturas y recursos al cerrar o cambiar de modelo; sin fugas de Engine/Surface; manejo de `onTrimMemory`.
- Verificar soporte y degradación elegante de extensiones glTF comunes (Draco, meshopt, KTX2/Basis, KHR_materials_*) y mensajes claros si no están soportadas.
- Evaluar Vulkan frente a OpenGL ES; evaluar R8 en release con reglas correctas (hoy desactivado).
- Reducir tamaño: distribuir solo `arm64-v8a` al dueño; revisar peso de assets y librerías nativas; comprobar compatibilidad con páginas de memoria de 16 KB en dispositivos nuevos.
- Medir: FPS, tiempo de carga, memoria, temperatura percibida; mostrar métricas en el panel de diagnóstico.

---

## 12. Definición de "app estable" (criterios de aceptación)

1. Abre `.glb` desde el selector y desde "Abrir con…", sin crashear, incluso con archivos inválidos o enormes (mensaje claro).
2. Orbitar, pan, zoom, doble toque y vistas predefinidas fluidos (objetivo: 60 fps en gama media) y sin consumo cuando está quieto.
3. Caja envolvente y medidas correctas y legibles; cambio de unidades.
4. Funciona en claro y oscuro; el fondo del visor coincide con el tema.
5. Ningún control queda tapado por barras del sistema, notch o gestos; funciona en vertical y horizontal y en pantallas pequeñas.
6. Rotar el teléfono, ir a segundo plano y volver conserva el modelo y la cámara (o los recupera sin error).
7. Recientes persistentes; animaciones del modelo reproducibles; info y captura funcionando.
8. Sin fugas de memoria al abrir/cerrar varios modelos seguidos.
9. APK release `arm64-v8a` pequeño y estable; herramientas de depuración eliminadas u ocultas.
10. CI verde: `flutter analyze` limpio, tests pasando, Build APK genera los artifacts.

---

## 13. Reglas fijas para cada prompt a Freebuff

- Contexto breve + tarea numerada + reglas + **entrega** (qué archivos, qué debe verse en pantalla, qué no pudo verificar).
- Verificar versiones/APIs reales; cero dependencias nuevas si no son necesarias.
- Cambios nativos en `tool/android_overlay/` y `android/` sincronizados; compilar debug y release en local; `flutter analyze` limpio; tests pasando.
- Errores y diagnósticos visibles en pantalla.
- No agregar nada fuera de lo pedido; si algo bloquea de verdad, **detenerse y explicar** en lugar de cambiar de arquitectura por cuenta propia.
- Terminar con Git hecho por Freebuff (add, commit, pull --rebase, push) y reportar el hash.
- Código en inglés; comentarios cortos en español solo si aportan.
