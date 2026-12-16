import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';
import 'app_theme_pack.dart';

abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 300);
}

abstract final class AppCurves {
  static const Curve easeOutCubic = Curves.easeOutCubic;
  static const Curve easeInOutCubic = Curves.easeInOutCubic;
  static const Curve stepped = SteppedCurve();
}

class SteppedCurve extends Curve {
  const SteppedCurve({this.steps = 6});

  final int steps;

  @override
  double transformInternal(double t) {
    if (t <= 0 || t >= 1) return t;
    return (t * steps).floor() / steps;
  }
}

abstract final class AppMotion {
  /// Transicion suave (fade + deslizamiento corto) para Android.
  static const PageTransitionsTheme pageTransitions = PageTransitionsTheme(
    builders: <TargetPlatform, PageTransitionsBuilder>{
      TargetPlatform.android: FadeSlidePageTransitionsBuilder(),
    },
  );
}

/// Aparicion con fade y un deslizamiento corto desde la derecha.
class FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final AppThemePack pack = AppThemePack.of(context);
    if (AppSettings.instance.reduceMotion ||
        MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    final Animation<double> curved = CurvedAnimation(
      parent: animation,
      curve: pack.motion.curveFamily == AppCurveFamily.stepped
          ? AppCurves.stepped
          : AppCurves.easeOutCubic,
      reverseCurve: pack.motion.curveFamily == AppCurveFamily.stepped
          ? AppCurves.stepped
          : AppCurves.easeInOutCubic,
    );

    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.04, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
