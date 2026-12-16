import 'package:material_ui/material_ui.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

enum AppIconWeight { thin, light, regular, bold, fill, duotone }

@immutable
class AppIconStyle extends ThemeExtension<AppIconStyle> {
  const AppIconStyle(this.weight);

  final AppIconWeight weight;

  @override
  AppIconStyle copyWith({AppIconWeight? weight}) =>
    AppIconStyle(weight ?? this.weight);

  @override
  AppIconStyle lerp(covariant AppIconStyle? other, double t) =>
    other == null || t < 0.5 ? this : other;
}

enum AppIconMeaning {
  back,
  close,
  settings,
  diagnostics,
  diagnosticsClose,
  tools,
  cameraMovement,
  capture,
  model,
  openFile,
  recentFiles,
  emptyRecents,
  delete,
  moreOptions,
  resetCamera,
  autoRotate,
  stopAutoRotate,
  animation,
  play,
  pause,
  restartAnimation,
  loop,
  loopOnce,
  add,
  sceneControls,
  light,
  background,
  visualization,
  measurement,
  bounds,
  pieces,
  hierarchy,
  views,
  front,
  right,
  rear,
  left,
  top,
  bottom,
  isometric,
  info,
  modelDetails,
  screenshot,
  developer,
  transparentBackground,
  texture,
  textureA,
  reload,
  pixelGrid,
  magentaBackground,
  themeBackground,
  culling,
  sunBoost,
  iblDisabled,
  error,
  copy,
  search,
  visible,
  hidden,
  isolate,
  clearIsolation,
  zoomIn,
  zoomOut,
  expand,
  collapse,
  reset,
}

abstract final class AppIcons {
  static const Map<AppIconMeaning, List<Object>> _glyphs =
      <AppIconMeaning, List<Object>>{
        AppIconMeaning.back: <Object>[
          PhosphorIconsThin.caretLeft,
          PhosphorIconsLight.caretLeft,
          PhosphorIconsRegular.caretLeft,
          PhosphorIconsBold.caretLeft,
          PhosphorIconsFill.caretLeft,
          PhosphorIconsDuotone.caretLeft,
        ],
        AppIconMeaning.close: <Object>[
          PhosphorIconsThin.x,
          PhosphorIconsLight.x,
          PhosphorIconsRegular.x,
          PhosphorIconsBold.x,
          PhosphorIconsFill.x,
          PhosphorIconsDuotone.x,
        ],
        AppIconMeaning.settings: <Object>[
          PhosphorIconsThin.gearSix,
          PhosphorIconsLight.gearSix,
          PhosphorIconsRegular.gearSix,
          PhosphorIconsBold.gearSix,
          PhosphorIconsFill.gearSix,
          PhosphorIconsDuotone.gearSix,
        ],
        AppIconMeaning.diagnostics: <Object>[
          PhosphorIconsThin.chartLineUp,
          PhosphorIconsLight.chartLineUp,
          PhosphorIconsRegular.chartLineUp,
          PhosphorIconsBold.chartLineUp,
          PhosphorIconsFill.chartLineUp,
          PhosphorIconsDuotone.chartLineUp,
        ],
        AppIconMeaning.diagnosticsClose: <Object>[
          PhosphorIconsThin.caretUp,
          PhosphorIconsLight.caretUp,
          PhosphorIconsRegular.caretUp,
          PhosphorIconsBold.caretUp,
          PhosphorIconsFill.caretUp,
          PhosphorIconsDuotone.caretUp,
        ],
        AppIconMeaning.tools: <Object>[
          PhosphorIconsThin.toolbox,
          PhosphorIconsLight.toolbox,
          PhosphorIconsRegular.toolbox,
          PhosphorIconsBold.toolbox,
          PhosphorIconsFill.toolbox,
          PhosphorIconsDuotone.toolbox,
        ],
        AppIconMeaning.cameraMovement: <Object>[
          PhosphorIconsThin.cameraRotate,
          PhosphorIconsLight.cameraRotate,
          PhosphorIconsRegular.cameraRotate,
          PhosphorIconsBold.cameraRotate,
          PhosphorIconsFill.cameraRotate,
          PhosphorIconsDuotone.cameraRotate,
        ],
        AppIconMeaning.capture: <Object>[
          PhosphorIconsThin.aperture,
          PhosphorIconsLight.aperture,
          PhosphorIconsRegular.aperture,
          PhosphorIconsBold.aperture,
          PhosphorIconsFill.aperture,
          PhosphorIconsDuotone.aperture,
        ],
        AppIconMeaning.model: <Object>[
          PhosphorIconsThin.cube,
          PhosphorIconsLight.cube,
          PhosphorIconsRegular.cube,
          PhosphorIconsBold.cube,
          PhosphorIconsFill.cube,
          PhosphorIconsDuotone.cube,
        ],
        AppIconMeaning.openFile: <Object>[
          PhosphorIconsThin.folderOpen,
          PhosphorIconsLight.folderOpen,
          PhosphorIconsRegular.folderOpen,
          PhosphorIconsBold.folderOpen,
          PhosphorIconsFill.folderOpen,
          PhosphorIconsDuotone.folderOpen,
        ],
        AppIconMeaning.recentFiles: <Object>[
          PhosphorIconsThin.clockCounterClockwise,
          PhosphorIconsLight.clockCounterClockwise,
          PhosphorIconsRegular.clockCounterClockwise,
          PhosphorIconsBold.clockCounterClockwise,
          PhosphorIconsFill.clockCounterClockwise,
          PhosphorIconsDuotone.clockCounterClockwise,
        ],
        AppIconMeaning.emptyRecents: <Object>[
          PhosphorIconsThin.tray,
          PhosphorIconsLight.tray,
          PhosphorIconsRegular.tray,
          PhosphorIconsBold.tray,
          PhosphorIconsFill.tray,
          PhosphorIconsDuotone.tray,
        ],
        AppIconMeaning.delete: <Object>[
          PhosphorIconsThin.trash,
          PhosphorIconsLight.trash,
          PhosphorIconsRegular.trash,
          PhosphorIconsBold.trash,
          PhosphorIconsFill.trash,
          PhosphorIconsDuotone.trash,
        ],
        AppIconMeaning.moreOptions: <Object>[
          PhosphorIconsThin.dotsThreeVertical,
          PhosphorIconsLight.dotsThreeVertical,
          PhosphorIconsRegular.dotsThreeVertical,
          PhosphorIconsBold.dotsThreeVertical,
          PhosphorIconsFill.dotsThreeVertical,
          PhosphorIconsDuotone.dotsThreeVertical,
        ],
        AppIconMeaning.resetCamera: <Object>[
          PhosphorIconsThin.crosshair,
          PhosphorIconsLight.crosshair,
          PhosphorIconsRegular.crosshair,
          PhosphorIconsBold.crosshair,
          PhosphorIconsFill.crosshair,
          PhosphorIconsDuotone.crosshair,
        ],
        AppIconMeaning.autoRotate: <Object>[
          PhosphorIconsThin.arrowsClockwise,
          PhosphorIconsLight.arrowsClockwise,
          PhosphorIconsRegular.arrowsClockwise,
          PhosphorIconsBold.arrowsClockwise,
          PhosphorIconsFill.arrowsClockwise,
          PhosphorIconsDuotone.arrowsClockwise,
        ],
        AppIconMeaning.stopAutoRotate: <Object>[
          PhosphorIconsThin.arrowsCounterClockwise,
          PhosphorIconsLight.arrowsCounterClockwise,
          PhosphorIconsRegular.arrowsCounterClockwise,
          PhosphorIconsBold.arrowsCounterClockwise,
          PhosphorIconsFill.arrowsCounterClockwise,
          PhosphorIconsDuotone.arrowsCounterClockwise,
        ],
        AppIconMeaning.animation: <Object>[
          PhosphorIconsThin.filmStrip,
          PhosphorIconsLight.filmStrip,
          PhosphorIconsRegular.filmStrip,
          PhosphorIconsBold.filmStrip,
          PhosphorIconsFill.filmStrip,
          PhosphorIconsDuotone.filmStrip,
        ],
        AppIconMeaning.play: <Object>[
          PhosphorIconsThin.play,
          PhosphorIconsLight.play,
          PhosphorIconsRegular.play,
          PhosphorIconsBold.play,
          PhosphorIconsFill.play,
          PhosphorIconsDuotone.play,
        ],
        AppIconMeaning.pause: <Object>[
          PhosphorIconsThin.pause,
          PhosphorIconsLight.pause,
          PhosphorIconsRegular.pause,
          PhosphorIconsBold.pause,
          PhosphorIconsFill.pause,
          PhosphorIconsDuotone.pause,
        ],
        AppIconMeaning.restartAnimation: <Object>[
          PhosphorIconsThin.rewind,
          PhosphorIconsLight.rewind,
          PhosphorIconsRegular.rewind,
          PhosphorIconsBold.rewind,
          PhosphorIconsFill.rewind,
          PhosphorIconsDuotone.rewind,
        ],
        AppIconMeaning.loop: <Object>[
          PhosphorIconsThin.repeat,
          PhosphorIconsLight.repeat,
          PhosphorIconsRegular.repeat,
          PhosphorIconsBold.repeat,
          PhosphorIconsFill.repeat,
          PhosphorIconsDuotone.repeat,
        ],
        AppIconMeaning.loopOnce: <Object>[
          PhosphorIconsThin.repeatOnce,
          PhosphorIconsLight.repeatOnce,
          PhosphorIconsRegular.repeatOnce,
          PhosphorIconsBold.repeatOnce,
          PhosphorIconsFill.repeatOnce,
          PhosphorIconsDuotone.repeatOnce,
        ],
        AppIconMeaning.add: <Object>[
          PhosphorIconsThin.plus,
          PhosphorIconsLight.plus,
          PhosphorIconsRegular.plus,
          PhosphorIconsBold.plus,
          PhosphorIconsFill.plus,
          PhosphorIconsDuotone.plus,
        ],
        AppIconMeaning.sceneControls: <Object>[
          PhosphorIconsThin.slidersHorizontal,
          PhosphorIconsLight.slidersHorizontal,
          PhosphorIconsRegular.slidersHorizontal,
          PhosphorIconsBold.slidersHorizontal,
          PhosphorIconsFill.slidersHorizontal,
          PhosphorIconsDuotone.slidersHorizontal,
        ],
        AppIconMeaning.light: <Object>[
          PhosphorIconsThin.sun,
          PhosphorIconsLight.sun,
          PhosphorIconsRegular.sun,
          PhosphorIconsBold.sun,
          PhosphorIconsFill.sun,
          PhosphorIconsDuotone.sun,
        ],
        AppIconMeaning.background: <Object>[
          PhosphorIconsThin.paintBucket,
          PhosphorIconsLight.paintBucket,
          PhosphorIconsRegular.paintBucket,
          PhosphorIconsBold.paintBucket,
          PhosphorIconsFill.paintBucket,
          PhosphorIconsDuotone.paintBucket,
        ],
        AppIconMeaning.visualization: <Object>[
          PhosphorIconsThin.cubeTransparent,
          PhosphorIconsLight.cubeTransparent,
          PhosphorIconsRegular.cubeTransparent,
          PhosphorIconsBold.cubeTransparent,
          PhosphorIconsFill.cubeTransparent,
          PhosphorIconsDuotone.cubeTransparent,
        ],
        AppIconMeaning.measurement: <Object>[
          PhosphorIconsThin.ruler,
          PhosphorIconsLight.ruler,
          PhosphorIconsRegular.ruler,
          PhosphorIconsBold.ruler,
          PhosphorIconsFill.ruler,
          PhosphorIconsDuotone.ruler,
        ],
        AppIconMeaning.bounds: <Object>[
          PhosphorIconsThin.boundingBox,
          PhosphorIconsLight.boundingBox,
          PhosphorIconsRegular.boundingBox,
          PhosphorIconsBold.boundingBox,
          PhosphorIconsFill.boundingBox,
          PhosphorIconsDuotone.boundingBox,
        ],
        AppIconMeaning.pieces: <Object>[
          PhosphorIconsThin.shapes,
          PhosphorIconsLight.shapes,
          PhosphorIconsRegular.shapes,
          PhosphorIconsBold.shapes,
          PhosphorIconsFill.shapes,
          PhosphorIconsDuotone.shapes,
        ],
        AppIconMeaning.hierarchy: <Object>[
          PhosphorIconsThin.treeStructure,
          PhosphorIconsLight.treeStructure,
          PhosphorIconsRegular.treeStructure,
          PhosphorIconsBold.treeStructure,
          PhosphorIconsFill.treeStructure,
          PhosphorIconsDuotone.treeStructure,
        ],
        AppIconMeaning.views: <Object>[
          PhosphorIconsThin.compass,
          PhosphorIconsLight.compass,
          PhosphorIconsRegular.compass,
          PhosphorIconsBold.compass,
          PhosphorIconsFill.compass,
          PhosphorIconsDuotone.compass,
        ],
        AppIconMeaning.front: <Object>[
          PhosphorIconsThin.arrowUp,
          PhosphorIconsLight.arrowUp,
          PhosphorIconsRegular.arrowUp,
          PhosphorIconsBold.arrowUp,
          PhosphorIconsFill.arrowUp,
          PhosphorIconsDuotone.arrowUp,
        ],
        AppIconMeaning.right: <Object>[
          PhosphorIconsThin.arrowRight,
          PhosphorIconsLight.arrowRight,
          PhosphorIconsRegular.arrowRight,
          PhosphorIconsBold.arrowRight,
          PhosphorIconsFill.arrowRight,
          PhosphorIconsDuotone.arrowRight,
        ],
        AppIconMeaning.rear: <Object>[
          PhosphorIconsThin.arrowDown,
          PhosphorIconsLight.arrowDown,
          PhosphorIconsRegular.arrowDown,
          PhosphorIconsBold.arrowDown,
          PhosphorIconsFill.arrowDown,
          PhosphorIconsDuotone.arrowDown,
        ],
        AppIconMeaning.left: <Object>[
          PhosphorIconsThin.arrowLeft,
          PhosphorIconsLight.arrowLeft,
          PhosphorIconsRegular.arrowLeft,
          PhosphorIconsBold.arrowLeft,
          PhosphorIconsFill.arrowLeft,
          PhosphorIconsDuotone.arrowLeft,
        ],
        AppIconMeaning.top: <Object>[
          PhosphorIconsThin.caretDoubleUp,
          PhosphorIconsLight.caretDoubleUp,
          PhosphorIconsRegular.caretDoubleUp,
          PhosphorIconsBold.caretDoubleUp,
          PhosphorIconsFill.caretDoubleUp,
          PhosphorIconsDuotone.caretDoubleUp,
        ],
        AppIconMeaning.bottom: <Object>[
          PhosphorIconsThin.caretDoubleDown,
          PhosphorIconsLight.caretDoubleDown,
          PhosphorIconsRegular.caretDoubleDown,
          PhosphorIconsBold.caretDoubleDown,
          PhosphorIconsFill.caretDoubleDown,
          PhosphorIconsDuotone.caretDoubleDown,
        ],
        AppIconMeaning.isometric: <Object>[
          PhosphorIconsThin.cubeFocus,
          PhosphorIconsLight.cubeFocus,
          PhosphorIconsRegular.cubeFocus,
          PhosphorIconsBold.cubeFocus,
          PhosphorIconsFill.cubeFocus,
          PhosphorIconsDuotone.cubeFocus,
        ],
        AppIconMeaning.info: <Object>[
          PhosphorIconsThin.info,
          PhosphorIconsLight.info,
          PhosphorIconsRegular.info,
          PhosphorIconsBold.info,
          PhosphorIconsFill.info,
          PhosphorIconsDuotone.info,
        ],
        AppIconMeaning.modelDetails: <Object>[
          PhosphorIconsThin.fileText,
          PhosphorIconsLight.fileText,
          PhosphorIconsRegular.fileText,
          PhosphorIconsBold.fileText,
          PhosphorIconsFill.fileText,
          PhosphorIconsDuotone.fileText,
        ],
        AppIconMeaning.screenshot: <Object>[
          PhosphorIconsThin.camera,
          PhosphorIconsLight.camera,
          PhosphorIconsRegular.camera,
          PhosphorIconsBold.camera,
          PhosphorIconsFill.camera,
          PhosphorIconsDuotone.camera,
        ],
        AppIconMeaning.developer: <Object>[
          PhosphorIconsThin.wrench,
          PhosphorIconsLight.wrench,
          PhosphorIconsRegular.wrench,
          PhosphorIconsBold.wrench,
          PhosphorIconsFill.wrench,
          PhosphorIconsDuotone.wrench,
        ],
        AppIconMeaning.transparentBackground: <Object>[
          PhosphorIconsThin.stack,
          PhosphorIconsLight.stack,
          PhosphorIconsRegular.stack,
          PhosphorIconsBold.stack,
          PhosphorIconsFill.stack,
          PhosphorIconsDuotone.stack,
        ],
        AppIconMeaning.texture: <Object>[
          PhosphorIconsThin.image,
          PhosphorIconsLight.image,
          PhosphorIconsRegular.image,
          PhosphorIconsBold.image,
          PhosphorIconsFill.image,
          PhosphorIconsDuotone.image,
        ],
        AppIconMeaning.textureA: <Object>[
          PhosphorIconsThin.imageSquare,
          PhosphorIconsLight.imageSquare,
          PhosphorIconsRegular.imageSquare,
          PhosphorIconsBold.imageSquare,
          PhosphorIconsFill.imageSquare,
          PhosphorIconsDuotone.imageSquare,
        ],
        AppIconMeaning.reload: <Object>[
          PhosphorIconsThin.arrowClockwise,
          PhosphorIconsLight.arrowClockwise,
          PhosphorIconsRegular.arrowClockwise,
          PhosphorIconsBold.arrowClockwise,
          PhosphorIconsFill.arrowClockwise,
          PhosphorIconsDuotone.arrowClockwise,
        ],
        AppIconMeaning.pixelGrid: <Object>[
          PhosphorIconsThin.gridFour,
          PhosphorIconsLight.gridFour,
          PhosphorIconsRegular.gridFour,
          PhosphorIconsBold.gridFour,
          PhosphorIconsFill.gridFour,
          PhosphorIconsDuotone.gridFour,
        ],
        AppIconMeaning.magentaBackground: <Object>[
          PhosphorIconsThin.drop,
          PhosphorIconsLight.drop,
          PhosphorIconsRegular.drop,
          PhosphorIconsBold.drop,
          PhosphorIconsFill.drop,
          PhosphorIconsDuotone.drop,
        ],
        AppIconMeaning.themeBackground: <Object>[
          PhosphorIconsThin.palette,
          PhosphorIconsLight.palette,
          PhosphorIconsRegular.palette,
          PhosphorIconsBold.palette,
          PhosphorIconsFill.palette,
          PhosphorIconsDuotone.palette,
        ],
        AppIconMeaning.culling: <Object>[
          PhosphorIconsThin.eyeClosed,
          PhosphorIconsLight.eyeClosed,
          PhosphorIconsRegular.eyeClosed,
          PhosphorIconsBold.eyeClosed,
          PhosphorIconsFill.eyeClosed,
          PhosphorIconsDuotone.eyeClosed,
        ],
        AppIconMeaning.sunBoost: <Object>[
          PhosphorIconsThin.sunDim,
          PhosphorIconsLight.sunDim,
          PhosphorIconsRegular.sunDim,
          PhosphorIconsBold.sunDim,
          PhosphorIconsFill.sunDim,
          PhosphorIconsDuotone.sunDim,
        ],
        AppIconMeaning.iblDisabled: <Object>[
          PhosphorIconsThin.moon,
          PhosphorIconsLight.moon,
          PhosphorIconsRegular.moon,
          PhosphorIconsBold.moon,
          PhosphorIconsFill.moon,
          PhosphorIconsDuotone.moon,
        ],
        AppIconMeaning.error: <Object>[
          PhosphorIconsThin.warningCircle,
          PhosphorIconsLight.warningCircle,
          PhosphorIconsRegular.warningCircle,
          PhosphorIconsBold.warningCircle,
          PhosphorIconsFill.warningCircle,
          PhosphorIconsDuotone.warningCircle,
        ],
        AppIconMeaning.copy: <Object>[
          PhosphorIconsThin.copy,
          PhosphorIconsLight.copy,
          PhosphorIconsRegular.copy,
          PhosphorIconsBold.copy,
          PhosphorIconsFill.copy,
          PhosphorIconsDuotone.copy,
        ],
        AppIconMeaning.search: <Object>[
          PhosphorIconsThin.magnifyingGlass,
          PhosphorIconsLight.magnifyingGlass,
          PhosphorIconsRegular.magnifyingGlass,
          PhosphorIconsBold.magnifyingGlass,
          PhosphorIconsFill.magnifyingGlass,
          PhosphorIconsDuotone.magnifyingGlass,
        ],
        AppIconMeaning.visible: <Object>[
          PhosphorIconsThin.eye,
          PhosphorIconsLight.eye,
          PhosphorIconsRegular.eye,
          PhosphorIconsBold.eye,
          PhosphorIconsFill.eye,
          PhosphorIconsDuotone.eye,
        ],
        AppIconMeaning.hidden: <Object>[
          PhosphorIconsThin.eyeSlash,
          PhosphorIconsLight.eyeSlash,
          PhosphorIconsRegular.eyeSlash,
          PhosphorIconsBold.eyeSlash,
          PhosphorIconsFill.eyeSlash,
          PhosphorIconsDuotone.eyeSlash,
        ],
        AppIconMeaning.isolate: <Object>[
          PhosphorIconsThin.funnelSimple,
          PhosphorIconsLight.funnelSimple,
          PhosphorIconsRegular.funnelSimple,
          PhosphorIconsBold.funnelSimple,
          PhosphorIconsFill.funnelSimple,
          PhosphorIconsDuotone.funnelSimple,
        ],
        AppIconMeaning.clearIsolation: <Object>[
          PhosphorIconsThin.funnelSimpleX,
          PhosphorIconsLight.funnelSimpleX,
          PhosphorIconsRegular.funnelSimpleX,
          PhosphorIconsBold.funnelSimpleX,
          PhosphorIconsFill.funnelSimpleX,
          PhosphorIconsDuotone.funnelSimpleX,
        ],
        AppIconMeaning.zoomIn: <Object>[
          PhosphorIconsThin.magnifyingGlassPlus,
          PhosphorIconsLight.magnifyingGlassPlus,
          PhosphorIconsRegular.magnifyingGlassPlus,
          PhosphorIconsBold.magnifyingGlassPlus,
          PhosphorIconsFill.magnifyingGlassPlus,
          PhosphorIconsDuotone.magnifyingGlassPlus,
        ],
        AppIconMeaning.zoomOut: <Object>[
          PhosphorIconsThin.magnifyingGlassMinus,
          PhosphorIconsLight.magnifyingGlassMinus,
          PhosphorIconsRegular.magnifyingGlassMinus,
          PhosphorIconsBold.magnifyingGlassMinus,
          PhosphorIconsFill.magnifyingGlassMinus,
          PhosphorIconsDuotone.magnifyingGlassMinus,
        ],
        AppIconMeaning.expand: <Object>[
          PhosphorIconsThin.caretDown,
          PhosphorIconsLight.caretDown,
          PhosphorIconsRegular.caretDown,
          PhosphorIconsBold.caretDown,
          PhosphorIconsFill.caretDown,
          PhosphorIconsDuotone.caretDown,
        ],
        AppIconMeaning.collapse: <Object>[
          PhosphorIconsThin.caretRight,
          PhosphorIconsLight.caretRight,
          PhosphorIconsRegular.caretRight,
          PhosphorIconsBold.caretRight,
          PhosphorIconsFill.caretRight,
          PhosphorIconsDuotone.caretRight,
        ],
        AppIconMeaning.reset: <Object>[
          PhosphorIconsThin.arrowCounterClockwise,
          PhosphorIconsLight.arrowCounterClockwise,
          PhosphorIconsRegular.arrowCounterClockwise,
          PhosphorIconsBold.arrowCounterClockwise,
          PhosphorIconsFill.arrowCounterClockwise,
          PhosphorIconsDuotone.arrowCounterClockwise,
        ],
      };

  static Object _glyph(
    AppIconMeaning meaning,
    AppIconWeight weight,
  ) {
    final List<Object>? weights = _glyphs[meaning];
    if (weights == null || weights.length != AppIconWeight.values.length) {
      throw StateError('Falta el icono semántico: ${meaning.name}.');
    }
    return weights[weight.index];
  }

  static IconData data(
    AppIconMeaning meaning, {
    AppIconWeight weight = AppIconWeight.regular,
  }) {
    final Object glyph = _glyph(meaning, weight);
    if (glyph case IconData iconData) return iconData;
    throw ArgumentError.value(
      weight,
      'weight',
      'Usa icon() para renderizar iconos duotono.',
    );
  }

  static IconData dataFor(
    BuildContext context,
    AppIconMeaning meaning, {
    AppIconWeight? weight,
  }) {
    final AppIconWeight resolvedWeight =
        weight ??
        Theme.of(context).extension<AppIconStyle>()?.weight ??
        AppIconWeight.regular;
    return data(meaning, weight: resolvedWeight);
  }

  static Widget icon(
    AppIconMeaning meaning, {
    AppIconWeight? weight,
    double? size = 20,
    Color? color,
  }) {
    return Builder(
      builder: (BuildContext context) => _buildIcon(
        meaning,
        weight ??
            Theme.of(context).extension<AppIconStyle>()?.weight ??
            AppIconWeight.regular,
        size: size,
        color: color,
      ),
    );
  }

  static Widget _buildIcon(
    AppIconMeaning meaning,
    AppIconWeight weight, {
    double? size,
    Color? color,
  }) {
    final Object glyph = _glyph(meaning, weight);
    return switch (glyph) {
      IconData iconData => Icon(iconData, size: size, color: color),
      PhosphorDuotoneIconData duotoneData => PhosphorIcon(
        duotoneData,
        size: size,
        color: color,
      ),
      _ => throw StateError('Tipo de icono no reconocido: ${meaning.name}.'),
    };
  }
}
