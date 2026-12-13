import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../features/viewer/data/filament_channel.dart';
import '../features/viewer/data/picked_file.dart';
import 'app_navigator.dart';

/// Escucha los .glb que llegan desde otras apps y abre el visor.
abstract final class FileOpenCoordinator {
  static bool _started = false;

  /// Se llama una vez al arrancar. Primero registra el aviso de intents
  /// nuevos; despues pide el archivo inicial, si lo hay.
  static void start() {
    if (_started) return;
    _started = true;

    FilamentChannel.setFileOpenedHandler((MethodCall call) async {
      if (call.method != 'openFile') return null;
      final PickedFile? file = PickedFile.fromMap(call.arguments);
      if (file != null) openViewer(file.toSource());
      return null;
    });

    // La primera navegacion necesita un Navigator montado.
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      unawaited(_openInitialFile());
    });
  }

  static Future<void> _openInitialFile() async {
    try {
      final PickedFile? file = await const FilamentChannel().getInitialFile();
      if (file != null) openViewer(file.toSource());
    } on FilamentException {
      // Sin archivo inicial o sin complemento nativo: no hay nada que abrir.
    }
  }
}
