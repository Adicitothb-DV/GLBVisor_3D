package com.glbvisor.glbvisor

import android.content.Intent
import com.glbvisor.glbvisor.viewer.GlbVisorViewerPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Plugin local del visor 3D (no viene de un paquete pub).
        GlbVisorViewerPlugin.registerWith(flutterEngine)
    }

    /**
     * "Abrir con..." con la app ya abierta. El plugin avisa a Dart por el
     * canal; launchMode singleTop evita crear otra pantalla.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        GlbVisorViewerPlugin.handleNewIntent(intent)
    }

    override fun onStart() {
        super.onStart()
        GlbVisorViewerPlugin.notifyAppStarted()
    }

    override fun onStop() {
        GlbVisorViewerPlugin.notifyAppStopped()
        super.onStop()
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        GlbVisorViewerPlugin.notifyTrimMemory(level)
    }
}
