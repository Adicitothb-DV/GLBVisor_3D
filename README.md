# GLBVisor

GLBVisor es una aplicación Android para abrir y visualizar archivos `.glb`
(glTF Binary). La interfaz está hecha con Flutter y el renderizado 3D se
implementa en Kotlin con Google Filament.

La aplicación no edita ni exporta modelos. La selección de archivos y la
visualización funcionan en el dispositivo; no se necesita una cuenta ni una
conexión de red para usarla.

## Funcionalidades implementadas

- Inicio con acceso al selector de archivos, al modelo de ejemplo y a Ajustes.
- Apertura de archivos `.glb` mediante el selector del sistema (SAF) o desde
  otra aplicación con **Abrir con**.
- Los archivos abiertos con **Abrir con** solo se agregan a **Recientes** si
  Android concede permiso de lectura persistente; si no se concede, el archivo
  se abre con normalidad pero no aparece en Recientes.
- **Recientes** conserva hasta 20 modelos abiertos correctamente desde URI
  persistentes o `file://`; no agrega el modelo de ejemplo ni cargas fallidas.
  Los permisos persistentes se liberan al quitar definitivamente una entrada.
- Lectura nativa de URI `content://` y `file://`; los bytes del modelo no se
  envían por el canal Flutter.
- Validación de cabecera y versión GLB, longitud declarada, primer bloque JSON,
  tamaño máximo de 300 MB, extensiones requeridas y referencias a recursos
  externos. Los errores se presentan con mensajes legibles.
- Renderizado Filament en una textura integrada en Flutter, auto-giro opcional,
  encuadre automático e iluminación basada en imagen con alternativa de
  armónicos esféricos.
- Reproducción de animaciones glTF con selector, línea de tiempo, velocidad y
  bucle; los controles aparecen solo cuando el modelo contiene animaciones.
- Panel de diagnóstico para inspeccionar el render y ejecutar controles
  temporales de diagnóstico (por ejemplo, medición de píxeles, iluminación y
  culling), con tiempos de frame promedio/p95, callbacks en reposo, carga del
  modelo, heap nativo aproximado, entradas de cámara y calidad actual.
- Ajustes por categorías para apariencia, visor, rendimiento, datos y acerca de.
- Ocho temas completos con modo claro/oscuro cuando corresponde, acento
  personalizable, previews en vivo y una preferencia de movimiento reducido.
- Luz, fondos y visualización por modelo en el menú circular de Escena;
  preferencias de luz y fondo se conservan entre sesiones.
- Auto-giro y caja al abrir, unidades, inversión de gestos, sensibilidad,
  zoom focal, MSAA y calidad adaptativa configurables.
- Diseño Material 3, Inter, títulos serif para Papel, tipografía pixelada para
  Arcade 8-bit, animaciones de inicio y respeto por las áreas seguras.
- Iconos Phosphor con pesos seleccionables a través del catálogo semántico
  `AppIcons`, con el peso definido por el tema.

## Arquitectura

Flutter presenta las pantallas y controles. Filament dibuja en una textura
registrada con `TextureRegistry`; no se usa un `PlatformView`.

- `lib/`: aplicación Flutter, navegación, tema, widgets, pantallas y puente
  tipado `MethodChannel("glbvisor/viewer")`.
- `android/`: aplicación Android, integración nativa con Filament y pruebas
  unitarias Kotlin.
- `tool/android_overlay/`: fuente de verdad de los archivos Kotlin y reglas
  ProGuard que se copian a `android/`.
- `tool/apply_android_overlay.py`: sincroniza el overlay y configura Gradle,
  manifiesto y dependencias de Filament; se puede ejecutar repetidamente.
- `tool/make_bad_glb.py`: genera modelos GLB dañados en `build/bad_glb/` para
  probar los mensajes de error.
- `assets/`: fuentes Inter, DM Serif Display y Silkscreen; modelo GLB de
  ejemplo y entorno IBL. Las fuentes nuevas se empaquetan localmente y sus
  licencias OFL aparecen en la página de licencias.
- `lib/core/icons/app_icons.dart`: catálogo semántico único de iconos; las
  pantallas no dependen directamente del paquete de iconos.
- `docs/ICONOGRAFIA.md`: tabla de significados, glifos y criterios de uso.
- `test/`: pruebas Flutter/Dart.
- `docs/GLBVisor_CONTEXTO.md`: contexto técnico e historial de desarrollo.
- `.github/workflows/`: workflows para preparar Android y compilar APKs.

### Renderizado nativo

El plugin local `GlbVisorViewerPlugin` expone el visor por el MethodChannel.
`ViewerSession` separa las responsabilidades: el hilo principal gestiona la
superficie de Flutter, `glbvisor-render` es dueño de los objetos de Filament y
un executor de IO lee y valida los archivos. `Choreographer` solicita frames
bajo demanda mientras hay cambios, una carga en curso, un gesto de cámara,
reproducción de animación o auto-giro; en pausa no se producen frames
adicionales. La calidad Auto ajusta resolución y MSAA en ventanas de 120
frames, y la calidad se reduce durante gestos/animaciones y se restaura al
terminar el movimiento. El `Engine` se reutiliza al abrir otros modelos en
primer plano y se libera por presión de memoria o tras 60 segundos en segundo
plano; el render se pausa mientras la app está en segundo plano.

`ModelLoader` usa gltfio para cargar los modelos de forma asíncrona y
obtiene de su `Animator` los nombres y duraciones de las animaciones. Modelos
de más de 150 MB o 2 millones de triángulos muestran un aviso y comienzan en
calidad Ahorro.
`ViewerFraming` centra y escala automáticamente el modelo para encuadrarlo.
La escena usa una luz direccional e iluminación IBL; si no se puede cargar el
entorno KTX, se aplica una alternativa de armónicos esféricos. MSAA se usa
cuando el dispositivo lo admite; de lo contrario, se configura FXAA.

El canal nativo admite, entre otros, crear y redimensionar el visor, cargar un
asset o una URI, cambiar el color de fondo, activar el auto-giro, consultar
diagnósticos, consultar y controlar animaciones (`animationInfo`,
`playAnimation`, `pauseAnimation`, `seekAnimation`, `setAnimationSpeed` y
`setAnimationLoop`) y liberar recursos. Los códigos de error compartidos entre
Kotlin y Dart se definen en `ViewerErrorCodes.kt` y `filament_channel.dart`.

## Tecnologías y requisitos

- Flutter SDK estable con Dart `>=3.14.0 <4.0.0` (según `pubspec.yaml`).
- Android SDK con Android API 37 para compilar; la aplicación requiere Android
  API 26 o posterior (`minSdk = 26`).
- JDK 17. El wrapper incluido descarga y usa Gradle 9.5.
- Android Studio o las herramientas de línea de comandos de Android SDK para
  configurar un dispositivo/emulador y sus licencias.
- Google Filament 1.81.2 (`filament-android`, `gltfio-android` y
  `filament-utils-android`), Material UI para Flutter y `flutter_lints`.

El `applicationId` es `com.glbvisor.glbvisor`. El build release actual utiliza
la configuración de firma de depuración de Android; no es una firma de
publicación para distribuir en una tienda.

## Preparar el entorno

Clona el repositorio y comprueba que Flutter, Java y Android SDK estén
configurados:

```sh
git clone https://github.com/Adicitothb-DV/GLBVisor_3D.git
cd GLBVisor_3D
flutter doctor -v
flutter pub get
```

La carpeta `android/` está versionada. Normalmente no es necesario ejecutar el
bootstrap. Si se está preparando un checkout que no contiene esa carpeta,
ejecuta manualmente **Bootstrap Android** en la pestaña **Actions** de GitHub.
El workflow genera la plantilla Android fuera del repositorio cuando hace
falta y aplica el overlay nativo.

## Ejecutar y validar

Con un dispositivo Android o emulador conectado (API 26 o posterior):

```sh
flutter run
```

Comandos de validación local:

```sh
flutter analyze
flutter test
cd android
./gradlew test
```

Las pruebas Dart están en `test/`; las pruebas JVM de Kotlin están en
`android/app/src/test/` y se mantienen en el overlay correspondiente.

### Probar un GLB animado

Descarga [Fox.glb](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/main/Models/Fox/glTF-Binary/Fox.glb)
de los [glTF Sample Assets de Khronos](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/Fox)
al teléfono y ábrelo desde GLBVisor con el selector de archivos o desde otra
app. El modelo no se incluye en este repositorio. Revisa
[la licencia del modelo Fox](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/main/Models/Fox/LICENSE.md)
y cumple sus condiciones de atribución.

Para generar APKs release separados por arquitectura:

```sh
flutter build apk --release --split-per-abi
```

## Compilación en GitHub Actions

- **Build APK** se ejecuta en cada push a `main` o manualmente. Obtiene las
  dependencias, ejecuta `flutter analyze` y construye APKs release separados
  para `armeabi-v7a`, `arm64-v8a` y `x86_64`. Los resultados se publican como
  artifacts de Actions y se conservan durante 14 días. Para la mayoría de los
  teléfonos Android de 64 bits, descarga el artifact `arm64-v8a`. El resumen
  del job informa el tamaño de cada APK y comprueba la alineación de 16 KB
  cuando el `zipalign` del runner admite `-P 16`; este paso es informativo y no
  bloquea el build.
- **Bootstrap Android** es manual. Se usa solo cuando falta la plataforma
  Android o cuando se necesita volver a aplicar el overlay.

### Minificación R8 de release

`tool/apply_android_overlay.py` activa `isMinifyEnabled = true` y
`isShrinkResources = true` en `android/app/build.gradle.kts`, y copia
`tool/android_overlay/app/proguard-rules.pro` para preservar Filament/gltfio,
el plugin local y los metadatos de Kotlin necesarios.

Si un APK release minificado no abre, desactiva ambas opciones en
`android/app/build.gradle.kts`:

```kotlin
isMinifyEnabled = false
isShrinkResources = false
```

Vuelve a generar el APK con `flutter build apk --release --split-per-abi`.
Es un rollback temporal. Para volver a release minificado, cambia ambas
opciones a `true` o ejecuta `python3 tool/apply_android_overlay.py`; el script
normaliza incluso valores `false` y vuelve a activar R8. **Bootstrap Android**
también lo activa al regenerar la plataforma.

## Licencias de recursos

- **Inter 4.1:** SIL Open Font License 1.1.
- **DM Serif Display Regular:** SIL Open Font License 1.1; fuente de títulos del
  tema Papel.
- **Silkscreen Regular:** SIL Open Font License 1.1; fuente pixelada del tema
  Arcade 8-bit.
- **Filament 1.81.2:** Apache License 2.0. El texto se incluye en
  `assets/licenses/Filament-Apache-2.0.txt` y aparece en la página de licencias.
- **Modelo de ejemplo `assets/models/test.glb`:** Duck de Khronos
  glTF-Sample-Assets; copyright 2006 Sony, bajo SCEA Shared Source License 1.0.
  Consulta
  [la licencia del asset](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/main/LICENSES/SCEA.txt).
  El texto también se incluye en `assets/licenses/Model-SCEA.txt` y en la
  página de licencias.
- **`assets/ibl/studio_ibl.ktx`:** entorno derivado del `default_env` de
  Filament, distribuido bajo Apache License 2.0 y generado con `cmgen`.
- **`phosphoricons_flutter` 1.1.1:** paquete comunitario bajo MIT, basado en
  Phosphor Icons v2.1; las fuentes oficiales de Phosphor también son MIT.
  `phosphor_flutter` oficial 2.1.0 conserva `PhosphorIconData extends IconData`,
  incompatible con la API `final` de `IconData` en Dart 3.x. El paquete elegido
  usa alias `IconData`, declara `@staticIconProvider` en sus seis estilos y
  mantiene activos los icon tree-shaker de Flutter: el catálogo solo referencia
  los glifos usados en la app (no el catálogo completo de 1500+ iconos).
