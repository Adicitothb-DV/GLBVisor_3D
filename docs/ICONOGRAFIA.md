# Iconografía

La app usa `phosphoricons_flutter` 1.1.1 (MIT), basado en Phosphor Icons v2.1.
Las vistas importan `AppIcons`, no el paquete. El peso por defecto es Regular;
`AppIcons.icon` permite elegir Thin, Light, Regular, Bold, Fill o Duotone.
Los estilos se declaran con constantes Phosphor marcadas como proveedores
estáticos, de modo que Flutter puede tree-shakear los glifos que no se usan.

| Significado de AppIcons | Glifo Phosphor | Uso |
|---|---|---|
| `back` | CaretLeft | Volver |
| `close` | X | Cerrar hojas, paneles y selección |
| `settings` | GearSix | Ajustes |
| `diagnostics` | ChartLineUp | Abrir diagnóstico |
| `diagnosticsClose` | CaretUp | Cerrar diagnóstico |
| `tools` | Toolbox | Menú de herramientas |
| `cameraMovement` | CameraRotate | Grupo de movimiento de cámara |
| `capture` | Aperture | Grupo Captura |
| `model` | Cube | Modelo de ejemplo y miniaturas de modelos |
| `openFile` | FolderOpen | Abrir archivo |
| `recentFiles` | ClockCounterClockwise | Recientes |
| `emptyRecents` | Tray | Estado vacío de Recientes |
| `delete` | Trash | Quitar o borrar |
| `moreOptions` | DotsThreeVertical | Acciones de un reciente |
| `resetCamera` | Crosshair | Restablecer cámara |
| `autoRotate` | ArrowsClockwise | Iniciar auto-giro |
| `stopAutoRotate` | ArrowsCounterClockwise | Detener auto-giro |
| `animation` | FilmStrip | Grupo de animación |
| `play` | Play | Reproducir |
| `pause` | Pause | Pausar |
| `restartAnimation` | Rewind | Reiniciar animación |
| `loop` | Repeat | Activar o desactivar bucle |
| `loopOnce` | RepeatOnce | Animación sin bucle |
| `add` | Plus | Abrir menú circular |
| `sceneControls` | SlidersHorizontal | Grupo Escena |
| `light` | Sun | Luz |
| `background` | PaintBucket | Fondo |
| `visualization` | CubeTransparent | Modo de visualización |
| `measurement` | Ruler | Medir |
| `bounds` | BoundingBox | Caja de límites |
| `pieces` | Shapes | Piezas |
| `hierarchy` | TreeStructure | Jerarquía de piezas |
| `views` | Compass | Grupo de vistas |
| `front` | ArrowUp | Vista Frente |
| `right` | ArrowRight | Vista Derecha |
| `rear` | ArrowDown | Vista Atrás |
| `left` | ArrowLeft | Vista Izquierda |
| `top` | CaretDoubleUp | Vista Arriba |
| `bottom` | CaretDoubleDown | Vista Abajo |
| `isometric` | CubeFocus | Vista Isométrica |
| `info` | Info | Grupo Información |
| `modelDetails` | FileText | Datos del modelo |
| `screenshot` | Camera | Acción de guardar captura |
| `developer` | Wrench | Herramientas de diagnóstico |
| `transparentBackground` | Stack | Fondo transparente |
| `texture` | Image | Origen de textura B |
| `textureA` | ImageSquare | Origen de textura A |
| `reload` | ArrowClockwise | Reintentar o recargar |
| `pixelGrid` | GridFour | Medir píxeles |
| `magentaBackground` | Drop | Fondo magenta |
| `themeBackground` | Palette | Fondo del tema |
| `culling` | EyeClosed | Activar culling |
| `sunBoost` | SunDim | Prueba de intensidad de luz |
| `iblDisabled` | Moon | Desactivar IBL |
| `error` | WarningCircle | Error |
| `copy` | Copy | Copiar texto |
| `search` | MagnifyingGlass | Buscar piezas |
| `visible` | Eye | Mostrar |
| `hidden` | EyeSlash | Ocultar |
| `isolate` | FunnelSimple | Aislar pieza |
| `clearIsolation` | FunnelSimpleX | Quitar aislamiento |
| `zoomIn` | MagnifyingGlassPlus | Acercar a pieza |
| `zoomOut` | MagnifyingGlassMinus | Alejar de pieza |
| `expand` | CaretDown | Expandir jerarquía |
| `collapse` | CaretRight | Contraer jerarquía |
| `reset` | ArrowCounterClockwise | Restablecer ajustes o vista de piezas |

Cada significado tiene un codepoint distinto en el estilo Regular; los cambios
de estado usan glifos propios. El test `test/app_icons_test.dart` verifica la
unicidad de todo el catálogo, incluidos los significados aún no visibles en
una pantalla.
