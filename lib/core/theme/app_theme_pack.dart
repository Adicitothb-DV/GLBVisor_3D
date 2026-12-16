import 'package:material_ui/material_ui.dart';

import '../icons/app_icons.dart';
import 'app_colors.dart';

enum AppBorderStyle { smooth, pixelated }

enum AppShadowStyle { none, hardOffset, glow }

enum AppCurveFamily { standard, stepped }

enum AppCubeStyle { original, pixel, wireframe, faceted }

@immutable
class AppThemeTypography {
  const AppThemeTypography({
    this.titleFamily = 'Inter',
    this.bodyFamily = 'Inter',
    this.numericFamily = 'Inter',
    this.titleWeight = FontWeight.w600,
    this.bodyWeight = FontWeight.w400,
    this.numericWeight = FontWeight.w500,
    this.letterSpacing = 0,
  });

  final String titleFamily;
  final String bodyFamily;
  final String numericFamily;
  final FontWeight titleWeight;
  final FontWeight bodyWeight;
  final FontWeight numericWeight;
  final double letterSpacing;
}

@immutable
class AppThemeShape {
  const AppThemeShape({
    this.smallRadius = 6,
    this.mediumRadius = 10,
    this.largeRadius = 16,
    this.borderWidth = 1,
    this.borderStyle = AppBorderStyle.smooth,
    this.shadowStyle = AppShadowStyle.none,
  });

  final double smallRadius;
  final double mediumRadius;
  final double largeRadius;
  final double borderWidth;
  final AppBorderStyle borderStyle;
  final AppShadowStyle shadowStyle;
}

@immutable
class AppThemeMotion {
  const AppThemeMotion({
    this.durationMultiplier = 1,
    this.curveFamily = AppCurveFamily.standard,
  });

  final double durationMultiplier;
  final AppCurveFamily curveFamily;
}

@immutable
class AppThemePack extends ThemeExtension<AppThemePack> {
  const AppThemePack({
    required this.id,
    required this.name,
    required this.description,
    required this.lightPalette,
    required this.darkPalette,
    this.darkOnly = false,
    this.typography = const AppThemeTypography(),
    this.shape = const AppThemeShape(),
    this.motion = const AppThemeMotion(),
    this.iconWeight = AppIconWeight.regular,
    this.homeDecoration,
    this.cubeStyle = AppCubeStyle.original,
    this.loadingStyle = 'default',
  });

  final String id;
  final String name;
  final String description;
  final AppPalette lightPalette;
  final AppPalette darkPalette;
  final bool darkOnly;
  final AppThemeTypography typography;
  final AppThemeShape shape;
  final AppThemeMotion motion;
  final AppIconWeight iconWeight;
  final String? homeDecoration;
  final AppCubeStyle cubeStyle;
  final String loadingStyle;

  AppPalette paletteFor(Brightness brightness) =>
      brightness == Brightness.dark || darkOnly ? darkPalette : lightPalette;

  @override
  AppThemePack copyWith() => this;

  @override
  AppThemePack lerp(covariant AppThemePack? other, double t) =>
      other == null || t < 0.5 ? this : other;

  static AppThemePack of(BuildContext context) =>
      Theme.of(context).extension<AppThemePack>() ?? values.first;

  static const List<AppThemePack> values = <AppThemePack>[
    AppThemePack(
      id: 'original',
      name: 'Original',
      description: 'El aspecto de GLBVisor, equilibrado y familiar.',
      lightPalette: AppColors.light,
      darkPalette: AppColors.dark,
    ),
    AppThemePack(
      id: 'arcade',
      name: 'Arcade 8-bit',
      description: 'Neón de salón recreativo y geometría pixelada.',
      darkOnly: true,
      lightPalette: _arcadeDark,
      darkPalette: _arcadeDark,
      typography: AppThemeTypography(
        titleFamily: 'ArcadePixel',
        bodyFamily: 'ArcadePixel',
        numericFamily: 'ArcadePixel',
        titleWeight: FontWeight.w400,
        bodyWeight: FontWeight.w400,
        numericWeight: FontWeight.w400,
      ),
      shape: AppThemeShape(
        smallRadius: 0,
        mediumRadius: 0,
        largeRadius: 0,
        borderWidth: 2,
        borderStyle: AppBorderStyle.pixelated,
        shadowStyle: AppShadowStyle.hardOffset,
      ),
      motion: AppThemeMotion(
        durationMultiplier: 0.65,
        curveFamily: AppCurveFamily.stepped,
      ),
      iconWeight: AppIconWeight.bold,
      homeDecoration: 'pixelGrid',
      cubeStyle: AppCubeStyle.pixel,
      loadingStyle: 'arcadeDots',
    ),
    AppThemePack(
      id: 'paper',
      name: 'Papel',
      description: 'Superficies cálidas, tinta y títulos serif.',
      lightPalette: _paperLight,
      darkPalette: _paperDark,
      typography: AppThemeTypography(
        titleFamily: 'ThemeSerif',
        titleWeight: FontWeight.w400,
      ),
      iconWeight: AppIconWeight.light,
    ),
    AppThemePack(
      id: 'graphite',
      name: 'Grafito',
      description: 'Monocromo de alto contraste, como tinta electrónica.',
      lightPalette: _graphiteLight,
      darkPalette: _graphiteDark,
    ),
    AppThemePack(
      id: 'ocean',
      name: 'Océano',
      description: 'Azules profundos y acentos de agua.',
      lightPalette: _oceanLight,
      darkPalette: _oceanDark,
    ),
    AppThemePack(
      id: 'forest',
      name: 'Bosque',
      description: 'Verdes y tonos tierra tranquilos.',
      lightPalette: _forestLight,
      darkPalette: _forestDark,
    ),
    AppThemePack(
      id: 'sunset',
      name: 'Atardecer',
      description: 'Naranja y magenta con superficies translúcidas.',
      lightPalette: _sunsetLight,
      darkPalette: _sunsetDark,
      shape: AppThemeShape(shadowStyle: AppShadowStyle.glow),
    ),
    AppThemePack(
      id: 'soft-neon',
      name: 'Neón suave',
      description: 'Lila, cian y rosa con resplandor discreto.',
      lightPalette: _neonLight,
      darkPalette: _neonDark,
      shape: AppThemeShape(
        smallRadius: 12,
        mediumRadius: 20,
        largeRadius: 28,
        shadowStyle: AppShadowStyle.glow,
      ),
    ),
  ];

  static AppThemePack byId(String? id) {
    for (final AppThemePack pack in values) {
      if (pack.id == id) return pack;
    }
    return values.first;
  }
}

const AppPalette _arcadeDark = AppPalette(
  background: Color(0xFF080D1C),
  surface: Color(0xFF101A32),
  surfaceElevated: Color(0xFF192747),
  textPrimary: Color(0xFFF4F7FF),
  textSecondary: Color(0xFFC1D0EE),
  border: Color(0xFF6386CF),
  accent: Color(0xFFFFD83D),
  accentText: Color(0xFFF4F7FF),
  onAccent: Color(0xFF202035),
  error: Color(0xFFFF72B6),
  success: Color(0xFF48E7D1),
  warning: Color(0xFFFFA74B),
  canvasGradient: <Color>[Color(0xFF111B39), Color(0xFF080D1C)],
);

const AppPalette _paperLight = AppPalette(
  background: Color(0xFFF7F5EF),
  surface: Color(0xFFFFFEFA),
  surfaceElevated: Color(0xFFFFFFFF),
  textPrimary: Color(0xFF24231F),
  textSecondary: Color(0xFF625F57),
  border: Color(0xFF77736A),
  accent: Color(0xFF315C56),
  accentText: Color(0xFF315C56),
  onAccent: Color(0xFFFFFFFF),
  error: Color(0xFF9D3935),
  success: Color(0xFF315C56),
  warning: Color(0xFF785000),
  canvasGradient: <Color>[Color(0xFFEEECE5), Color(0xFFE2DFD6)],
);

const AppPalette _paperDark = AppPalette(
  background: Color(0xFF191A18),
  surface: Color(0xFF242522),
  surfaceElevated: Color(0xFF30312D),
  textPrimary: Color(0xFFF4F1E8),
  textSecondary: Color(0xFFC3BFB4),
  border: Color(0xFF8A867B),
  accent: Color(0xFF8BC7B4),
  accentText: Color(0xFF8BC7B4),
  onAccent: Color(0xFF17201D),
  error: Color(0xFFFFA09A),
  success: Color(0xFF8BC7B4),
  warning: Color(0xFFFFD27A),
  canvasGradient: <Color>[Color(0xFF282925), Color(0xFF191A18)],
);

const AppPalette _graphiteLight = AppPalette(
  background: Color(0xFFF4F4F4),
  surface: Color(0xFFFFFFFF),
  surfaceElevated: Color(0xFFFFFFFF),
  textPrimary: Color(0xFF000000),
  textSecondary: Color(0xFF454545),
  border: Color(0xFF595959),
  accent: Color(0xFF000000),
  accentText: Color(0xFF000000),
  onAccent: Color(0xFFFFFFFF),
  error: Color(0xFF3B3B3B),
  success: Color(0xFF202020),
  warning: Color(0xFF5B5B5B),
  canvasGradient: <Color>[Color(0xFFF5F5F5), Color(0xFFE6E6E6)],
);

const AppPalette _graphiteDark = AppPalette(
  background: Color(0xFF090909),
  surface: Color(0xFF171717),
  surfaceElevated: Color(0xFF242424),
  textPrimary: Color(0xFFFFFFFF),
  textSecondary: Color(0xFFCCCCCC),
  border: Color(0xFF9A9A9A),
  accent: Color(0xFFFFFFFF),
  accentText: Color(0xFFFFFFFF),
  onAccent: Color(0xFF000000),
  error: Color(0xFFFFFFFF),
  success: Color(0xFFCCCCCC),
  warning: Color(0xFFAAAAAA),
  canvasGradient: <Color>[Color(0xFF202020), Color(0xFF090909)],
);

const AppPalette _oceanLight = AppPalette(
  background: Color(0xFFEAF4F6),
  surface: Color(0xFFF8FEFF),
  surfaceElevated: Color(0xFFFFFFFF),
  textPrimary: Color(0xFF12313A),
  textSecondary: Color(0xFF3F5E65),
  border: Color(0xFF58747B),
  accent: Color(0xFF006B78),
  accentText: Color(0xFF006B78),
  onAccent: Color(0xFFFFFFFF),
  error: Color(0xFF9A373B),
  success: Color(0xFF176D5E),
  warning: Color(0xFF795000),
  canvasGradient: <Color>[Color(0xFFD8EEF1), Color(0xFFB7DCE2)],
);

const AppPalette _oceanDark = AppPalette(
  background: Color(0xFF071A20),
  surface: Color(0xFF0D2931),
  surfaceElevated: Color(0xFF153A43),
  textPrimary: Color(0xFFE5F7F8),
  textSecondary: Color(0xFFB6D7DB),
  border: Color(0xFF648C93),
  accent: Color(0xFF5DDBD0),
  accentText: Color(0xFF5DDBD0),
  onAccent: Color(0xFF062322),
  error: Color(0xFFFFA09B),
  success: Color(0xFF7BE0AE),
  warning: Color(0xFFFFD27A),
  canvasGradient: <Color>[Color(0xFF12414A), Color(0xFF071A20)],
);

const AppPalette _forestLight = AppPalette(
  background: Color(0xFFF0F4EB),
  surface: Color(0xFFFAFCF7),
  surfaceElevated: Color(0xFFFFFFFF),
  textPrimary: Color(0xFF202C20),
  textSecondary: Color(0xFF4F604C),
  border: Color(0xFF65745F),
  accent: Color(0xFF3D672E),
  accentText: Color(0xFF3D672E),
  onAccent: Color(0xFFFFFFFF),
  error: Color(0xFF9C3E36),
  success: Color(0xFF3D672E),
  warning: Color(0xFF795000),
  canvasGradient: <Color>[Color(0xFFE1EADA), Color(0xFFCEDBC5)],
);

const AppPalette _forestDark = AppPalette(
  background: Color(0xFF101811),
  surface: Color(0xFF1A261B),
  surfaceElevated: Color(0xFF263528),
  textPrimary: Color(0xFFF0F6EC),
  textSecondary: Color(0xFFC0D0BA),
  border: Color(0xFF82957C),
  accent: Color(0xFFA8D47D),
  accentText: Color(0xFFA8D47D),
  onAccent: Color(0xFF172113),
  error: Color(0xFFFFA39A),
  success: Color(0xFFA8D47D),
  warning: Color(0xFFFFD27A),
  canvasGradient: <Color>[Color(0xFF253B27), Color(0xFF101811)],
);

const AppPalette _sunsetLight = AppPalette(
  background: Color(0xFFFFF1EC),
  surface: Color(0xFFFFFAF7),
  surfaceElevated: Color(0xFFFFFFFF),
  textPrimary: Color(0xFF351D2A),
  textSecondary: Color(0xFF684452),
  border: Color(0xFF805A65),
  accent: Color(0xFF9A285A),
  accentText: Color(0xFF9A285A),
  onAccent: Color(0xFFFFFFFF),
  error: Color(0xFF9B302F),
  success: Color(0xFF28664E),
  warning: Color(0xFF795000),
  canvasGradient: <Color>[Color(0xFFFFC08A), Color(0xFFED86A5), Color(0xFFD7A7D4)],
);

const AppPalette _sunsetDark = AppPalette(
  background: Color(0xFF21131F),
  surface: Color(0xFF33202E),
  surfaceElevated: Color(0xFF442B3E),
  textPrimary: Color(0xFFFFF0F5),
  textSecondary: Color(0xFFE3C5D0),
  border: Color(0xFFAD8094),
  accent: Color(0xFFFF91A7),
  accentText: Color(0xFFFF91A7),
  onAccent: Color(0xFF35131F),
  error: Color(0xFFFFAAA2),
  success: Color(0xFF91D8B1),
  warning: Color(0xFFFFD27A),
  canvasGradient: <Color>[Color(0xFF804153), Color(0xFF21131F)],
);

const AppPalette _neonLight = AppPalette(
  background: Color(0xFFF3F0F8),
  surface: Color(0xFFFCFAFF),
  surfaceElevated: Color(0xFFFFFFFF),
  textPrimary: Color(0xFF292137),
  textSecondary: Color(0xFF5F5670),
  border: Color(0xFF746987),
  accent: Color(0xFF67418D),
  accentText: Color(0xFF67418D),
  onAccent: Color(0xFFFFFFFF),
  error: Color(0xFF9B3657),
  success: Color(0xFF17685A),
  warning: Color(0xFF795000),
  canvasGradient: <Color>[Color(0xFFE3D8F4), Color(0xFFCFEFF0)],
);

const AppPalette _neonDark = AppPalette(
  background: Color(0xFF171322),
  surface: Color(0xFF241D32),
  surfaceElevated: Color(0xFF332844),
  textPrimary: Color(0xFFF8F1FF),
  textSecondary: Color(0xFFD0C2E2),
  border: Color(0xFF9280A9),
  accent: Color(0xFFD19DFF),
  accentText: Color(0xFFD19DFF),
  onAccent: Color(0xFF271436),
  error: Color(0xFFFF9DBB),
  success: Color(0xFF7FE4D1),
  warning: Color(0xFFFFD27A),
  canvasGradient: <Color>[Color(0xFF393052), Color(0xFF171322)],
);