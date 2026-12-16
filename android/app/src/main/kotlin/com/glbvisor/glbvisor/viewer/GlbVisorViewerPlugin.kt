package com.glbvisor.glbvisor.viewer

import android.app.Activity
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.google.android.filament.utils.Utils
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import io.flutter.view.TextureRegistry
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.Executors

/**
 * Plugin local: expone el visor nativo por el canal "glbvisor/viewer".
 * El hilo principal solo gestiona la Surface; Filament vive en ViewerSession.
 *
 * Tambien abre archivos del telefono: selector SAF (pickFile), "Abrir con..."
 * (getInitialFile y avisos openFile) y carga por URI (loadModelUri).
 *
 * Todos los argumentos se leen como Number y se validan. Cualquier excepcion
 * de un handler se convierte en un FlutterError con codigo estable.
 */
class GlbVisorViewerPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.ActivityResultListener {

    companion object {
        private const val TAG = "GlbVisor"
        private const val CHANNEL = "glbvisor/viewer"
        private const val DEFAULT_CLEAR_COLOR = 0xFF000000.toInt()
        private const val REQUEST_PICK_FILE = 0x6C62
        private const val REPOSITORY_URL =
            "https://github.com/Adicitothb-DV/GLBVisor_3D"

        @Volatile
        private var nativesLoaded = false

        /** Instancia viva, para reenviar los intents nuevos de MainActivity. */
        @Volatile
        private var current: GlbVisorViewerPlugin? = null

        /** Registro manual desde MainActivity. */
        fun registerWith(engine: FlutterEngine) {
            engine.plugins.add(GlbVisorViewerPlugin())
        }

        /**
         * MainActivity llama aqui desde onNewIntent. Si no hay plugin adjunto
         * (raro), el intent se pierde: getInitialFile lo recupera al crear.
         */
        fun handleNewIntent(intent: Intent?) {
            current?.notifyOpenedIntent(intent)
        }

        fun notifyAppStarted() {
            current?.session?.onAppForeground()
        }

        fun notifyAppStopped() {
            current?.session?.onAppBackground()
        }

        fun notifyTrimMemory(level: Int) {
            current?.session?.onTrimMemory(level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN)
        }

        private fun ensureNatives() {
            if (nativesLoaded) return
            Utils.init()
            nativesLoaded = true
        }

        private fun describeThrowable(error: Throwable): String {
            val message = error.message?.takeIf { it.isNotBlank() } ?: "sin mensaje"
            return "${error.javaClass.name}: $message"
        }
    }

    private var context: Context? = null
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var textureRegistry: TextureRegistry? = null
    private var channel: MethodChannel? = null
    private var session: ViewerSession? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val fileIoExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "glbvisor-files")
    }

    /** Respuesta pendiente del selector de archivos. */
    private var pendingPick: MethodChannel.Result? = null

    /** El intent inicial solo se entrega una vez. */
    private var initialIntentHandled = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        try {
            ensureNatives()
        } catch (error: Throwable) {
            Log.e(TAG, "No se pudieron cargar las librerias nativas de Filament", error)
        }
        context = binding.applicationContext
        textureRegistry = binding.textureRegistry
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        current = this
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        session?.shutdown()
        session = null
        fileIoExecutor.shutdown()
        context = null
        textureRegistry = null
        if (current === this) current = null
    }

    // ActivityAware

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        attachActivity(binding)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        attachActivity(null)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        attachActivity(binding)
    }

    override fun onDetachedFromActivity() {
        attachActivity(null)
        cancelPick()
    }

    private fun attachActivity(binding: ActivityPluginBinding?) {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = binding
        activity = binding?.activity
        binding?.addActivityResultListener(this)
    }

    // ActivityResultListener

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK_FILE) return false
        val result = pendingPick ?: return true
        pendingPick = null
        val currentContext = context
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null || currentContext == null) {
            // Cancelado por el usuario: null, sin error.
            result.success(null)
            return true
        }
        result.success(FileIntentSupport.describe(currentContext, uri, persist(currentContext, uri)))
        return true
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        // Evita "Reply already submitted" si un handler responde y luego falla.
        val safe = SafeResult(result)
        try {
            dispatch(call, safe)
        } catch (error: Throwable) {
            Log.e(TAG, "Fallo el metodo ${call.method}", error)
            safe.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "Error en ${call.method}: ${describeThrowable(error)}",
                null,
            )
        }
    }

    private fun dispatch(call: MethodCall, result: MethodChannel.Result) {
        // El selector y el intent no necesitan el visor creado.
        when (call.method) {
            "pickFile" -> {
                pickFile(result)
                return
            }

            "getInitialFile" -> {
                getInitialFile(result)
                return
            }

            "releaseUri" -> {
                releaseUri(call, result)
                return
            }

            "checkUri" -> {
                checkUri(call, result)
                return
            }
        }

        val currentContext = context
        val registry = textureRegistry
        if (currentContext == null || registry == null) {
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "El plugin no esta adjunto al motor de Flutter.",
                null,
            )
            return
        }

        when (call.method) {
            "createViewer" -> createViewer(call, result, currentContext, registry)
            "resize" -> resize(call, result)
            "loadModelAsset" -> loadModelAsset(call, result)
            "loadModelUri" -> loadModelUri(call, result)
            "modelInfo" -> modelInfo(result)
            "capturePixels" -> capturePixels(result)
            "saveScreenshot" -> saveScreenshot(call, result)
            "shareScreenshot" -> shareScreenshot(call, result)
            "saveThumbnail" -> saveThumbnail(call, result)
            "deleteThumbnail" -> deleteThumbnail(call, result)
            "setAutoRotate" -> setAutoRotate(call, result)
            "setQualityPreset" -> setQualityPreset(call, result)
            "setMsaaEnabled" -> setMsaaEnabled(call, result)
            "getAppInfo" -> getAppInfo(result, currentContext)
            "getThumbnailStats" -> getThumbnailStats(result, currentContext)
            "clearThumbnails" -> clearThumbnails(result, currentContext)
            "openRepository" -> openRepository(result)
            "animationInfo" -> animationInfo(result)
            "playAnimation" -> playAnimation(call, result)
            "pauseAnimation" -> pauseAnimation(result)
            "seekAnimation" -> seekAnimation(call, result)
            "setAnimationSpeed" -> setAnimationSpeed(call, result)
            "setAnimationLoop" -> setAnimationLoop(call, result)
            "setClearColor" -> setClearColor(call, result)
            "setBackgroundMode" -> setBackgroundMode(call, result)
            "setLighting" -> setLighting(call, result)
            "setVisualMode" -> setVisualMode(call, result)
            "cameraGesture" -> cameraGesture(call, result)
            "cameraFling" -> cameraFling(call, result)
            "cameraTouchDown" -> cameraTouchDown(result)
            "cameraTouchUp" -> cameraTouchUp(result)
            "resetCamera" -> resetCamera(call, result)
            "setBoundsVisible" -> setBoundsVisible(call, result)
            "setViewPreset" -> setViewPreset(call, result)
            "listPieces" -> listPieces(result)
            "pickPiece" -> pickPiece(call, result)
            "selectPiece" -> selectPiece(call, result)
            "setPieceVisible" -> setPieceVisible(call, result)
            "isolatePiece" -> isolatePiece(call, result)
            "clearIsolation" -> clearIsolation(result)
            "focusPiece" -> focusPiece(call, result)
            "restoreCamera" -> restoreCamera(result)
            "getPieceInfo" -> getPieceInfo(call, result)
            "resetPieces" -> resetPieces(result)
            "setTextureSource" -> setTextureSource(call, result)
            "measurePixels" -> measurePixels(result)
            "probeToggle" -> probeToggle(call, result)
            "getDiagnostics" -> getDiagnostics(result)
            "dispose" -> {
                val active = session
                if (active == null) {
                    result.success(null)
                } else {
                    active.releaseViewer(result)
                }
            }

            else -> result.notImplemented()
        }
    }

    /** Abre el selector del sistema y espera el resultado. */
    private fun pickFile(result: MethodChannel.Result) {
        val active = activity
        if (active == null) {
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "La pantalla no esta disponible para abrir el selector.",
                null,
            )
            return
        }
        if (pendingPick != null) {
            result.error(
                ViewerErrorCodes.INVALID_ARGS,
                "Ya hay un selector de archivos abierto.",
                null,
            )
            return
        }
        pendingPick = result
        try {
            active.startActivityForResult(
                FileIntentSupport.openPickerIntent(),
                REQUEST_PICK_FILE,
            )
        } catch (error: Throwable) {
            pendingPick = null
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "No se pudo abrir el selector: ${describeThrowable(error)}",
                null,
            )
        }
    }

    /** Archivo con el que se abrio la app (arranque en frio). */
    private fun getInitialFile(result: MethodChannel.Result) {
        if (initialIntentHandled) {
            result.success(null)
            return
        }
        initialIntentHandled = true
        val currentContext = context
        val intent = activity?.intent
        val uri = FileIntentSupport.fileUriFrom(intent)
        if (currentContext == null || uri == null) {
            result.success(null)
            return
        }
        result.success(
            FileIntentSupport.describe(currentContext, uri, persist(currentContext, uri)),
        )
    }

    /** La app ya estaba abierta y llego un "Abrir con...". */
    private fun notifyOpenedIntent(intent: Intent?) {
        val currentContext = context ?: return
        val uri = FileIntentSupport.fileUriFrom(intent) ?: return
        val payload = FileIntentSupport.describe(
            currentContext,
            uri,
            persist(currentContext, uri),
        )
        try {
            channel?.invokeMethod("openFile", payload)
        } catch (error: Throwable) {
            Log.e(TAG, "No se pudo avisar a Dart del archivo abierto", error)
        }
    }

    /**
     * En ACTION_VIEW el permiso persistente casi nunca se concede; un fallo no
     * es un error.
     */
    private fun persist(currentContext: Context, uri: Uri): Boolean =
        FileIntentSupport.persist(currentContext, uri)

    /** Libera un permiso persistente previamente concedido. */
    private fun releaseUri(call: MethodCall, result: MethodChannel.Result) {
        val uriValue = call.argument<Any?>("uri")
        val raw = ChannelArgs.text(uriValue)
            ?: return invalid(result, "uri", "una URI de archivo no vacia", uriValue)
        val uri = try {
            Uri.parse(raw)
        } catch (error: Throwable) {
            return invalid(result, "uri", "una URI de archivo valida", uriValue)
        }
        if (uri.scheme?.lowercase() !in setOf("content", "file")) {
            return invalid(result, "uri", "una URI con esquema content:// o file://", uriValue)
        }
        val currentContext = context
        if (currentContext == null) {
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "El plugin no esta adjunto al motor de Flutter.",
                null,
            )
            return
        }
        FileIntentSupport.releasePersistable(currentContext, uri)
        result.success(null)
    }

    /** Comprueba rapidamente si el archivo sigue accesible. */
    private fun checkUri(call: MethodCall, result: MethodChannel.Result) {
        val uriValue = call.argument<Any?>("uri")
        val raw = ChannelArgs.text(uriValue)
            ?: return invalid(result, "uri", "una URI de archivo no vacia", uriValue)
        val uri = try {
            Uri.parse(raw)
        } catch (error: Throwable) {
            return invalid(result, "uri", "una URI de archivo valida", uriValue)
        }
        if (uri.scheme?.lowercase() !in setOf("content", "file")) {
            return invalid(result, "uri", "una URI con esquema content:// o file://", uriValue)
        }
        val currentContext = context
        if (currentContext == null) {
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "El plugin no esta adjunto al motor de Flutter.",
                null,
            )
            return
        }
        result.success(FileIntentSupport.isAccessible(currentContext, uri))
    }

    private fun cancelPick() {
        val result = pendingPick ?: return
        pendingPick = null
        result.error(
            ViewerErrorCodes.LOAD_CANCELLED,
            "El selector se cerro con la pantalla.",
            null,
        )
    }

    private fun createViewer(
        call: MethodCall,
        result: MethodChannel.Result,
        currentContext: Context,
        registry: TextureRegistry,
    ) {
        val widthValue = call.argument<Any?>("widthPx")
        val width = ChannelArgs.pixels(widthValue)
            ?: return invalid(result, "widthPx", pixelExpectation(), widthValue)
        val heightValue = call.argument<Any?>("heightPx")
        val height = ChannelArgs.pixels(heightValue)
            ?: return invalid(result, "heightPx", pixelExpectation(), heightValue)

        val colorValue = call.argument<Any?>("clearColorArgb")
        val clearColor = if (colorValue == null) {
            DEFAULT_CLEAR_COLOR
        } else {
            ChannelArgs.color(colorValue)
                ?: return invalid(result, "clearColorArgb", "un color ARGB de 32 bits", colorValue)
        }

        val msaaValue = call.argument<Any?>("msaa")
        val msaa = if (msaaValue == null) {
            true
        } else {
            ChannelArgs.flag(msaaValue)
                ?: return invalid(result, "msaa", "true o false", msaaValue)
        }

        val modeValue = call.argument<Any?>("backgroundMode")
        val backgroundMode = if (modeValue == null) {
            ViewerBackground.TRANSPARENT
        } else {
            ChannelArgs.text(modeValue)
                ?: return invalid(result, "backgroundMode", "\"transparent\" o \"solid\"", modeValue)
        }
        if (backgroundMode != ViewerBackground.TRANSPARENT &&
            backgroundMode != ViewerBackground.SOLID
        ) {
            return invalid(result, "backgroundMode", "\"transparent\" o \"solid\"", modeValue)
        }

        val active = session ?: ViewerSession(currentContext, registry).also { session = it }
        active.create(width, height, clearColor, backgroundMode, msaa, result)
    }

    private fun resize(call: MethodCall, result: MethodChannel.Result) {
        val widthValue = call.argument<Any?>("widthPx")
        val width = ChannelArgs.pixels(widthValue)
            ?: return invalid(result, "widthPx", pixelExpectation(), widthValue)
        val heightValue = call.argument<Any?>("heightPx")
        val height = ChannelArgs.pixels(heightValue)
            ?: return invalid(result, "heightPx", pixelExpectation(), heightValue)

        val active = session ?: return notReady(result)
        active.resize(width, height)
        result.success(null)
    }

    private fun loadModelAsset(call: MethodCall, result: MethodChannel.Result) {
        val pathValue = call.argument<Any?>("assetPath")
        val path = ChannelArgs.text(pathValue)
            ?: return invalid(result, "assetPath", "una ruta de asset no vacia", pathValue)

        val active = session ?: return notReady(result)
        active.loadModelAsset(path, result)
    }

    private fun loadModelUri(call: MethodCall, result: MethodChannel.Result) {
        val uriValue = call.argument<Any?>("uri")
        val raw = ChannelArgs.text(uriValue)
            ?: return invalid(result, "uri", "una URI de archivo no vacia", uriValue)
        val uri = try {
            Uri.parse(raw)
        } catch (error: Throwable) {
            return invalid(result, "uri", "una URI de archivo valida", uriValue)
        }
        if (uri.scheme?.lowercase() !in setOf("content", "file")) {
            return invalid(result, "uri", "una URI con esquema content:// o file://", uriValue)
        }
        val nameValue = call.argument<Any?>("name")
        val name = if (nameValue == null) {
            null
        } else {
            ChannelArgs.text(nameValue)
                ?: return invalid(result, "name", "un nombre de archivo no vacio", nameValue)
        }

        val active = session ?: return notReady(result)
        active.loadModelUri(uri, name, result)
    }

    private fun modelInfo(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.modelInfo(result)
    }

    private fun capturePixels(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.capturePixels(result)
    }

    private fun saveScreenshot(call: MethodCall, result: MethodChannel.Result) {
        val nameValue = call.argument<Any?>("fileName")
        val fileName = ChannelArgs.text(nameValue)
            ?: return invalid(result, "fileName", "un nombre PNG no vacio", nameValue)
        val pngValue = call.argument<Any?>("png")
        val png = pngValue as? ByteArray
            ?: return invalid(result, "png", "bytes PNG", pngValue)
        val active = session ?: return notReady(result)
        active.saveScreenshot(fileName, png, result)
    }

    private fun shareScreenshot(call: MethodCall, result: MethodChannel.Result) {
        val tokenValue = call.argument<Any?>("shareToken")
        val token = ChannelArgs.text(tokenValue)
            ?: return invalid(result, "shareToken", "un identificador de captura", tokenValue)
        val currentActivity = activity
            ?: return result.error(
                ViewerErrorCodes.CAPTURE_FAILED,
                "La pantalla no está disponible para compartir.",
                null,
            )
        try {
            ScreenshotFiles.shareScreenshot(currentActivity, token)
            result.success(null)
        } catch (error: Throwable) {
            result.error(
                ViewerErrorCodes.CAPTURE_FAILED,
                "No se pudo compartir la captura: ${describeThrowable(error)}",
                null,
            )
        }
    }

    private fun saveThumbnail(call: MethodCall, result: MethodChannel.Result) {
        val uriValue = call.argument<Any?>("uri")
        val uri = ChannelArgs.text(uriValue)
            ?: return invalid(result, "uri", "una URI de modelo no vacia", uriValue)
        val pngValue = call.argument<Any?>("png")
        val png = pngValue as? ByteArray
            ?: return invalid(result, "png", "bytes PNG", pngValue)
        val active = session ?: return notReady(result)
        active.saveThumbnail(uri, png, result)
    }

    private fun deleteThumbnail(call: MethodCall, result: MethodChannel.Result) {
        val uriValue = call.argument<Any?>("uri")
        val uri = ChannelArgs.text(uriValue)
            ?: return invalid(result, "uri", "una URI de modelo no vacia", uriValue)
        val currentContext = context
            ?: return result.error(
                ViewerErrorCodes.THUMBNAIL_FAILED,
                "El plugin no está adjunto al motor de Flutter.",
                null,
            )
        fileIoExecutor.execute {
            try {
                ScreenshotFiles.deleteThumbnail(currentContext.applicationContext, uri)
                mainHandler.post { result.success(null) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.THUMBNAIL_FAILED,
                        "No se pudo borrar la miniatura: ${describeThrowable(error)}",
                        null,
                    )
                }
            }
        }
    }

    private fun setAutoRotate(call: MethodCall, result: MethodChannel.Result) {
        val enabledValue = call.argument<Any?>("enabled")
        val enabled = ChannelArgs.flag(enabledValue)
            ?: return invalid(result, "enabled", "true o false", enabledValue)

        val active = session ?: return notReady(result)
        active.setAutoRotate(enabled, result)
    }

    private fun setQualityPreset(call: MethodCall, result: MethodChannel.Result) {
        val value = call.argument<Any?>("preset")
        val raw = ChannelArgs.text(value)
            ?: return invalid(result, "preset", "\"auto\", \"high\" o \"saving\"", value)
        val preset = QualityPreset.fromChannelValue(raw)
            ?: return invalid(result, "preset", "\"auto\", \"high\" o \"saving\"", value)
        val active = session ?: return notReady(result)
        active.setQualityPreset(preset, result)
    }

    private fun setMsaaEnabled(call: MethodCall, result: MethodChannel.Result) {
        val enabledValue = call.argument<Any?>("enabled")
        val enabled = ChannelArgs.flag(enabledValue)
            ?: return invalid(result, "enabled", "true o false", enabledValue)
        val active = session ?: return notReady(result)
        active.setMsaaEnabled(enabled, result)
    }

    private fun getAppInfo(result: MethodChannel.Result, currentContext: Context) {
        try {
            val info = currentContext.packageManager.getPackageInfo(
                currentContext.packageName,
                0,
            )
            val buildNumber = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            result.success(
                mapOf(
                    "versionName" to (info.versionName ?: ""),
                    "buildNumber" to buildNumber,
                ),
            )
        } catch (error: Throwable) {
            result.error(
                ViewerErrorCodes.APP_INFO_FAILED,
                "No se pudo leer la versión instalada: ${describeThrowable(error)}",
                null,
            )
        }
    }

    private fun openRepository(result: MethodChannel.Result) {
        val currentActivity = activity
            ?: return result.error(
                ViewerErrorCodes.REPOSITORY_FAILED,
                "No hay una actividad disponible para abrir el repositorio.",
                null,
            )
        try {
            currentActivity.startActivity(
                Intent(Intent.ACTION_VIEW, Uri.parse(REPOSITORY_URL)),
            )
            result.success(null)
        } catch (error: Throwable) {
            result.error(
                ViewerErrorCodes.REPOSITORY_FAILED,
                "No se pudo abrir el repositorio: ${describeThrowable(error)}",
                null,
            )
        }
    }

    private fun getThumbnailStats(
        result: MethodChannel.Result,
        currentContext: Context,
    ) {
        fileIoExecutor.execute {
            try {
                val stats = ScreenshotFiles.thumbnailStats(currentContext)
                mainHandler.post { result.success(stats) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.THUMBNAIL_FAILED,
                        "No se pudo calcular el tamaño de miniaturas: ${describeThrowable(error)}",
                        null,
                    )
                }
            }
        }
    }

    private fun clearThumbnails(
        result: MethodChannel.Result,
        currentContext: Context,
    ) {
        fileIoExecutor.execute {
            try {
                ScreenshotFiles.clearThumbnails(currentContext)
                mainHandler.post { result.success(null) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.THUMBNAIL_FAILED,
                        "No se pudieron borrar las miniaturas: ${describeThrowable(error)}",
                        null,
                    )
                }
            }
        }
    }

    private fun animationInfo(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.animationInfo(result)
    }

    private fun playAnimation(call: MethodCall, result: MethodChannel.Result) {
        val indexValue = call.argument<Any?>("index")
        val index = ChannelArgs.animationIndex(indexValue)
            ?: return invalid(result, "index", "un entero no negativo", indexValue)
        val active = session ?: return notReady(result)
        active.playAnimation(index, result)
    }

    private fun pauseAnimation(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.pauseAnimation(result)
    }

    private fun seekAnimation(call: MethodCall, result: MethodChannel.Result) {
        val timeValue = call.argument<Any?>("time")
        val time = ChannelArgs.decimal(timeValue, 0.0, Float.MAX_VALUE.toDouble())
            ?: return invalid(result, "time", "un Number finito no negativo", timeValue)
        val active = session ?: return notReady(result)
        active.seekAnimation(time, result)
    }

    private fun setAnimationSpeed(call: MethodCall, result: MethodChannel.Result) {
        val speedValue = call.argument<Any?>("speed")
        val speed = ChannelArgs.animationSpeed(speedValue)
            ?: return invalid(result, "speed", "0.5, 1 o 2", speedValue)
        val active = session ?: return notReady(result)
        active.setAnimationSpeed(speed, result)
    }

    private fun setAnimationLoop(call: MethodCall, result: MethodChannel.Result) {
        val enabledValue = call.argument<Any?>("enabled")
        val enabled = ChannelArgs.flag(enabledValue)
            ?: return invalid(result, "enabled", "true o false", enabledValue)
        val active = session ?: return notReady(result)
        active.setAnimationLoop(enabled, result)
    }

    private fun setClearColor(call: MethodCall, result: MethodChannel.Result) {
        val colorValue = call.argument<Any?>("argb")
        val argb = ChannelArgs.color(colorValue)
            ?: return invalid(result, "argb", "un color ARGB de 32 bits", colorValue)

        val active = session ?: return notReady(result)
        active.setClearColor(argb, result)
    }

    private fun setBackgroundMode(call: MethodCall, result: MethodChannel.Result) {
        val modeValue = call.argument<Any?>("mode")
        val mode = ChannelArgs.text(modeValue)
            ?: return invalid(result, "mode", "\"transparent\" o \"solid\"", modeValue)
        if (mode != ViewerBackground.TRANSPARENT && mode != ViewerBackground.SOLID) {
            return invalid(result, "mode", "\"transparent\" o \"solid\"", modeValue)
        }
        val active = session ?: return notReady(result)
        active.setBackgroundMode(mode, result)
    }

    private fun setLighting(call: MethodCall, result: MethodChannel.Result) {
        val presetValue = call.argument<Any?>("preset")
        val presetId = ChannelArgs.text(presetValue)
            ?: return invalid(result, "preset", "studio, soft, contrast o front", presetValue)
        val preset = LightingPreset.fromChannelId(presetId)
            ?: return invalid(result, "preset", "studio, soft, contrast o front", presetValue)

        val multiplierValue = call.argument<Any?>("intensityMultiplier")
        val multiplier = LightingSettings.intensityMultiplier(multiplierValue)
            ?: return invalid(
                result,
                "intensityMultiplier",
                "un Number finito entre 0.2 y 2.0",
                multiplierValue,
            )
        val rotationValue = call.argument<Any?>("environmentRotationDegrees")
        val rotation = LightingSettings.environmentRotation(rotationValue)
            ?: return invalid(
                result,
                "environmentRotationDegrees",
                "un Number finito entre 0 y 360",
                rotationValue,
            )

        val active = session ?: return notReady(result)
        active.setLighting(preset, multiplier, rotation, result)
    }

    private fun setVisualMode(call: MethodCall, result: MethodChannel.Result) {
        val modeValue = call.argument<Any?>("mode")
        val mode = ChannelArgs.text(modeValue)
            ?: return invalid(result, "mode", "\"normal\" o \"clay\"", modeValue)
        if (mode != "normal" && mode != "clay") {
            return invalid(result, "mode", "\"normal\" o \"clay\"", modeValue)
        }
        val active = session ?: return notReady(result)
        active.setVisualMode(mode, result)
    }

    private fun cameraGesture(call: MethodCall, result: MethodChannel.Result) {
        val orbitDx = cameraNumber(call, result, "orbitDx", -16_384.0, 16_384.0) ?: return
        val orbitDy = cameraNumber(call, result, "orbitDy", -16_384.0, 16_384.0) ?: return
        val panDx = cameraNumber(call, result, "panDx", -16_384.0, 16_384.0) ?: return
        val panDy = cameraNumber(call, result, "panDy", -16_384.0, 16_384.0) ?: return
        val zoomFactor = cameraNumber(call, result, "zoomFactor", 0.01, 100.0) ?: return
        val focalXValue = call.argument<Any?>("focalX")
        val focalX = if (focalXValue == null) {
            null
        } else {
            ChannelArgs.decimal(focalXValue, -16_384.0, 16_384.0)
                ?: return invalid(
                    result,
                    "focalX",
                    "un Number finito entre -16384.0 y 16384.0",
                    focalXValue,
                )
        }
        val focalYValue = call.argument<Any?>("focalY")
        val focalY = if (focalYValue == null) {
            null
        } else {
            ChannelArgs.decimal(focalYValue, -16_384.0, 16_384.0)
                ?: return invalid(
                    result,
                    "focalY",
                    "un Number finito entre -16384.0 y 16384.0",
                    focalYValue,
                )
        }
        if ((focalX == null) != (focalY == null)) {
            return invalid(result, "focalX/focalY", "ambas coordenadas o ninguna", null)
        }
        val active = session ?: return notReady(result)
        active.cameraGesture(
            orbitDx,
            orbitDy,
            panDx,
            panDy,
            zoomFactor,
            focalX,
            focalY,
            result,
        )
    }

    private fun cameraFling(call: MethodCall, result: MethodChannel.Result) {
        val vx = cameraNumber(call, result, "vx", -1_000_000.0, 1_000_000.0) ?: return
        val vy = cameraNumber(call, result, "vy", -1_000_000.0, 1_000_000.0) ?: return
        val active = session ?: return notReady(result)
        active.cameraFling(vx, vy, result)
    }

    private fun cameraTouchDown(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.cameraTouchDown(result)
    }

    private fun cameraTouchUp(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.cameraTouchUp(result)
    }

    private fun resetCamera(call: MethodCall, result: MethodChannel.Result) {
        val animatedValue = call.argument<Any?>("animated")
        val animated = ChannelArgs.flag(animatedValue)
            ?: return invalid(result, "animated", "true o false", animatedValue)
        val active = session ?: return notReady(result)
        active.resetCamera(animated, result)
    }

    private fun setBoundsVisible(call: MethodCall, result: MethodChannel.Result) {
        val visibleValue = call.argument<Any?>("visible")
        val visible = ChannelArgs.flag(visibleValue)
            ?: return invalid(result, "visible", "true o false", visibleValue)
        val active = session ?: return notReady(result)
        active.setBoundsVisible(visible, result)
    }

    private fun setViewPreset(call: MethodCall, result: MethodChannel.Result) {
        val presetValue = call.argument<Any?>("preset")
        val presetId = ChannelArgs.text(presetValue)
            ?: return invalid(
                result,
                "preset",
                "front, right, back, left, above, below o isometric",
                presetValue,
            )
        val preset = CameraViewPreset.fromChannelId(presetId)
            ?: return invalid(
                result,
                "preset",
                "front, right, back, left, above, below o isometric",
                presetValue,
            )
        val active = session ?: return notReady(result)
        active.setViewPreset(preset, result)
    }

    private fun listPieces(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.listPieces(result)
    }

    private fun pickPiece(call: MethodCall, result: MethodChannel.Result) {
        val xValue = call.argument<Any?>("x")
        val x = ChannelArgs.pixelCoordinate(xValue)
            ?: return invalid(result, "x", "un entero entre 0 y ${ChannelArgs.MAX_PIXELS - 1}", xValue)
        val yValue = call.argument<Any?>("y")
        val y = ChannelArgs.pixelCoordinate(yValue)
            ?: return invalid(result, "y", "un entero entre 0 y ${ChannelArgs.MAX_PIXELS - 1}", yValue)
        val active = session ?: return notReady(result)
        active.pickPiece(x, y, result)
    }

    private fun selectPiece(call: MethodCall, result: MethodChannel.Result) {
        val idValue = call.argument<Any?>("id")
        val id = if (idValue == null) {
            null
        } else {
            ChannelArgs.text(idValue)
                ?: return invalid(result, "id", "un String no vacío o null", idValue)
        }
        val active = session ?: return notReady(result)
        active.selectPiece(id, result)
    }

    private fun setPieceVisible(call: MethodCall, result: MethodChannel.Result) {
        val idValue = call.argument<Any?>("id")
        val id = ChannelArgs.text(idValue)
            ?: return invalid(result, "id", "un String no vacío", idValue)
        val visibleValue = call.argument<Any?>("visible")
        val visible = ChannelArgs.flag(visibleValue)
            ?: return invalid(result, "visible", "true o false", visibleValue)
        val active = session ?: return notReady(result)
        active.setPieceVisible(id, visible, result)
    }

    private fun isolatePiece(call: MethodCall, result: MethodChannel.Result) {
        val idValue = call.argument<Any?>("id")
        val id = ChannelArgs.text(idValue)
            ?: return invalid(result, "id", "un String no vacío", idValue)
        val active = session ?: return notReady(result)
        active.isolatePiece(id, result)
    }

    private fun clearIsolation(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.clearIsolation(result)
    }

    private fun focusPiece(call: MethodCall, result: MethodChannel.Result) {
        val idValue = call.argument<Any?>("id")
        val id = ChannelArgs.text(idValue)
            ?: return invalid(result, "id", "un String no vacío", idValue)
        val active = session ?: return notReady(result)
        active.focusPiece(id, result)
    }

    private fun restoreCamera(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.restoreCamera(result)
    }

    private fun getPieceInfo(call: MethodCall, result: MethodChannel.Result) {
        val idValue = call.argument<Any?>("id")
        val id = ChannelArgs.text(idValue)
            ?: return invalid(result, "id", "un String no vacío", idValue)
        val active = session ?: return notReady(result)
        active.getPieceInfo(id, result)
    }

    private fun resetPieces(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.resetPieces(result)
    }

    private fun cameraNumber(
        call: MethodCall,
        result: MethodChannel.Result,
        name: String,
        minimum: Double,
        maximum: Double,
    ): Float? {
        val value = call.argument<Any?>(name)
        return ChannelArgs.decimal(value, minimum, maximum)
            ?: run {
                invalid(result, name, "un Number finito entre $minimum y $maximum", value)
                null
            }
    }

    private fun setTextureSource(call: MethodCall, result: MethodChannel.Result) {
        val sourceValue = call.argument<Any?>("source")
        val source = ChannelArgs.text(sourceValue)
            ?: return invalid(result, "source", "\"producer\" o \"surfaceTexture\"", sourceValue)
        if (source != ViewerSession.SOURCE_PRODUCER && source != ViewerSession.SOURCE_SURFACE_TEXTURE) {
            return invalid(result, "source", "\"producer\" o \"surfaceTexture\"", sourceValue)
        }

        val active = session ?: return notReady(result)
        active.setTextureSource(source, result)
    }

    private fun measurePixels(result: MethodChannel.Result) {
        val active = session ?: return notReady(result)
        active.measurePixels(result)
    }

    private fun probeToggle(call: MethodCall, result: MethodChannel.Result) {
        val probeValue = call.argument<Any?>("probe")
        val probe = ChannelArgs.text(probeValue)
            ?: return invalid(result, "probe", "\"culling\", \"sun\" o \"ibl\"", probeValue)
        if (probe !in ViewerSession.PROBES) {
            return invalid(result, "probe", "\"culling\", \"sun\" o \"ibl\"", probeValue)
        }

        val active = session ?: return notReady(result)
        active.probeToggle(probe, result)
    }

    private fun getDiagnostics(result: MethodChannel.Result) {
        val active = session
        if (active == null) {
            result.success(
                mapOf(
                    "viewerCreated" to false,
                    "filamentVersion" to ViewerStats.FILAMENT_VERSION,
                ),
            )
            return
        }
        active.diagnostics(result)
    }

    private fun pixelExpectation(): String =
        "un entero entre ${ChannelArgs.MIN_PIXELS} y ${ChannelArgs.MAX_PIXELS}"

    private fun invalid(
        result: MethodChannel.Result,
        name: String,
        expected: String,
        received: Any?,
    ) {
        result.error(
            ViewerErrorCodes.INVALID_ARGS,
            "Argumento '$name' invalido: se esperaba $expected y se recibio " +
                "${ChannelArgs.describe(received)}.",
            null,
        )
    }

    private fun notReady(result: MethodChannel.Result) {
        result.error(
            ViewerErrorCodes.ENGINE_ERROR,
            "El visor no esta creado; se ignoro la orden.",
            null,
        )
    }

    /** Envoltorio que ignora una segunda respuesta del mismo metodo. */
    private class SafeResult(private val delegate: MethodChannel.Result) : MethodChannel.Result {
        private val replied = AtomicBoolean(false)

        override fun success(result: Any?) {
            if (replied.compareAndSet(false, true)) delegate.success(result)
        }

        override fun error(code: String, message: String?, details: Any?) {
            if (replied.compareAndSet(false, true)) delegate.error(code, message, details)
        }

        override fun notImplemented() {
            if (replied.compareAndSet(false, true)) delegate.notImplemented()
        }
    }
}
