package com.glbvisor.glbvisor.viewer

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.Surface
import com.google.android.filament.Engine
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.util.concurrent.Executors
import kotlin.math.max

/**
 * Une Flutter y Filament:
 * - La textura y su Surface se tocan solo en el hilo principal.
 * - Todas las llamadas a Filament ocurren en "glbvisor-render".
 * - La lectura y validacion del GLB ocurren en un executor de IO.
 *
 * La textura es de tipo "producer" (SurfaceProducer, el camino normal de
 * Flutter) o "surfaceTexture" (SurfaceTexture clasico). La segunda existe como
 * prueba de aislamiento temporal: si el modelo no aparece con una, se puede
 * cambiar a la otra sin salir de la pantalla.
 */
internal class ViewerSession(
    private val context: Context,
    private val textureRegistry: TextureRegistry,
) {
    companion object {
        private const val TAG = "GlbVisor"
        const val SOURCE_PRODUCER = "producer"
        const val SOURCE_SURFACE_TEXTURE = "surfaceTexture"
        private const val ENGINE_BACKGROUND_TIMEOUT_MS = 60_000L

        /** Pruebas de aislamiento aceptadas por el canal. */
        val PROBES = setOf(
            FilamentRenderer.PROBE_CULLING,
            FilamentRenderer.PROBE_SUN,
            FilamentRenderer.PROBE_IBL,
        )
    }

    /** Una textura de Flutter con la Surface que Filament dibuja. */
    private class SurfaceSlot(
        val source: String,
        val textureId: Long,
        val surface: Surface,
        val producer: TextureRegistry.SurfaceProducer?,
        val textureEntry: TextureRegistry.SurfaceTextureEntry?,
        val ownsSurface: Boolean,
    ) {
        fun release() {
            if (producer != null) {
                try {
                    producer.setCallback(null)
                } catch (_: Throwable) {
                    // La surface ya puede estar liberada.
                }
                try {
                    producer.release()
                } catch (_: Throwable) {
                    // Ignorar.
                }
            }
            if (textureEntry != null) {
                try {
                    textureEntry.release()
                } catch (_: Throwable) {
                    // Ignorar.
                }
            }
            if (ownsSurface) {
                try {
                    surface.release()
                } catch (_: Throwable) {
                    // Ignorar.
                }
            }
        }
    }

    /** Resuelve las rutas reales de los assets de Flutter (flutter_assets/...). */
    private val flutterAssets = FlutterAssets(context.applicationContext)

    private val mainHandler = Handler(Looper.getMainLooper())
    private val renderThread = HandlerThread("glbvisor-render").apply { start() }
    private val renderHandler = Handler(renderThread.looper)
    private val ioExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "glbvisor-io")
    }

    private var slot: SurfaceSlot? = null
    private var widthPx = 1
    private var heightPx = 1

    @Volatile
    private var renderer: FilamentRenderer? = null
    @Volatile
    private var engine: Engine? = null
    private var textureId: Long = -1L
    @Volatile
    private var disposed = false
    @Volatile
    private var appForeground = true
    private val engineLifetime = EngineLifetimeStateMachine()
    private var engineExpiry: Runnable? = null
    @Volatile
    private var qualityPreset = QualityPreset.AUTO
    private var clearColorArgb = 0xFF000000.toInt()
    private var backgroundMode = ViewerBackground.TRANSPARENT
    private var msaaEnabled = true
    @Volatile
    private var lifecycleError: String? = null

    private var pendingCreate: MethodChannel.Result? = null
    private var pendingLoad: MethodChannel.Result? = null
    private var currentModelSource: ModelSource? = null
    private val modelInfoCache = mutableMapOf<String, GlbModelInfo>()
    private val pendingModelInfo = mutableMapOf<String, MutableList<MethodChannel.Result>>()

    @Volatile
    private var loadToken: Any? = null

    private val surfaceCallback = object : TextureRegistry.SurfaceProducer.Callback {
        override fun onSurfaceAvailable() {
            if (disposed) return
            val producer = slot?.producer ?: return
            val surface = try {
                producer.getSurface()
            } catch (error: Throwable) {
                Log.e(TAG, "No se pudo obtener la surface", error)
                return
            }
            val width = producer.width
            val height = producer.height
            renderHandler.post {
                val active = renderer
                if (active != null) {
                    active.onSurfaceAvailable(surface, width, height)
                } else {
                    slot?.let { startRenderer(it, null) }
                }
            }
        }

        override fun onSurfaceCleanup() {
            if (disposed) return
            Log.w(TAG, "Flutter libero la surface de la textura")
            renderHandler.post { renderer?.onSurfaceDestroyed() }
        }
    }

    /** Crea una textura y su Surface. Se llama en el hilo principal. */
    private fun createSlot(source: String, width: Int, height: Int): SurfaceSlot {
        if (source == SOURCE_SURFACE_TEXTURE) {
            val entry = textureRegistry.createSurfaceTexture()
            try {
                val texture = entry.surfaceTexture()
                texture.setDefaultBufferSize(width, height)
                return SurfaceSlot(
                    source = SOURCE_SURFACE_TEXTURE,
                    textureId = entry.id(),
                    surface = Surface(texture),
                    producer = null,
                    textureEntry = entry,
                    ownsSurface = true,
                )
            } catch (error: Throwable) {
                entry.release()
                throw error
            }
        }

        val producer = textureRegistry.createSurfaceProducer()
        producer.setSize(width, height)
        producer.setCallback(surfaceCallback)
        val surface = producer.getSurface()
            ?: throw IllegalStateException("La textura no entrego una Surface.")
        return SurfaceSlot(
            source = SOURCE_PRODUCER,
            textureId = producer.id(),
            surface = surface,
            producer = producer,
            textureEntry = null,
            ownsSurface = false,
        )
    }

    fun create(
        widthPx: Int,
        heightPx: Int,
        clearColorArgb: Int,
        backgroundMode: String,
        msaaEnabled: Boolean,
        result: MethodChannel.Result,
    ) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
            return
        }
        if (slot != null) {
            if (renderer == null && pendingCreate == null) {
                this.widthPx = max(1, widthPx)
                this.heightPx = max(1, heightPx)
                this.clearColorArgb = clearColorArgb
                this.backgroundMode = backgroundMode
                this.msaaEnabled = msaaEnabled
                pendingCreate = result
                startRenderer(slot!!, result)
            } else {
                result.success(textureId)
            }
            return
        }
        if (pendingCreate != null) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor se esta creando.", null)
            return
        }

        this.widthPx = max(1, widthPx)
        this.heightPx = max(1, heightPx)
        this.clearColorArgb = clearColorArgb
        this.backgroundMode = backgroundMode
        this.msaaEnabled = msaaEnabled
        val created = try {
            createSlot(SOURCE_PRODUCER, this.widthPx, this.heightPx)
        } catch (error: Throwable) {
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "No se pudo crear la textura: ${error.javaClass.simpleName}: " +
                    (error.message ?: "sin mensaje"),
                null,
            )
            return
        }
        slot = created
        textureId = created.textureId
        pendingCreate = result
        startRenderer(created, result)
    }

    private fun startRenderer(created: SurfaceSlot, result: MethodChannel.Result?) {
        renderHandler.post {
            try {
                val activeEngine = engine ?: Engine.create().also {
                    engine = it
                    engineLifetime.onEngineCreated()
                }
                val rendererInstance = FilamentRenderer(
                    context = context.applicationContext,
                    engine = activeEngine,
                    flutterAssets = flutterAssets,
                    widthPx = widthPx,
                    heightPx = heightPx,
                    clearColorArgb = clearColorArgb,
                    backgroundMode = backgroundMode,
                    msaaRequested = msaaEnabled,
                    qualityPreset = qualityPreset,
                )
                renderer = rendererInstance
                if (!appForeground) rendererInstance.setRenderingEnabled(false)
                lifecycleError = null
                rendererInstance.onSurfaceAvailable(created.surface, widthPx, heightPx)
                if (result == null) {
                    currentModelSource?.let(::reloadRetainedModel)
                }
                mainHandler.post {
                    val callback = pendingCreate
                    pendingCreate = null
                    callback?.success(textureId)
                }
            } catch (error: Throwable) {
                Log.e(TAG, "No se pudo crear Filament", error)
                val message = "${error.javaClass.name}: ${error.message ?: "sin mensaje"}"
                destroyEngineResources()
                lifecycleError = message
                mainHandler.post {
                    val callback = pendingCreate
                    pendingCreate = null
                    if (slot === created && result != null) {
                        slot = null
                        created.release()
                    }
                    callback?.error(ViewerErrorCodes.ENGINE_ERROR, message, null)
                }
            }
        }
    }

    /**
     * Cambia el origen de la superficie sin recrear el motor. Devuelve el nuevo
     * textureId a Dart. Si algo falla, la textura anterior sigue funcionando.
     */
    fun setTextureSource(source: String, result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
            return
        }
        val current = slot
        if (current == null) {
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "El visor no esta inicializado; no se puede cambiar la textura.",
                null,
            )
            return
        }
        if (current.source == source) {
            result.success(current.textureId)
            return
        }

        val created = try {
            createSlot(source, widthPx, heightPx)
        } catch (error: Throwable) {
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "No se pudo crear la textura $source: ${error.javaClass.simpleName}: " +
                    (error.message ?: "sin mensaje"),
                null,
            )
            return
        }

        renderHandler.post {
            val active = renderer
            if (active == null) {
                mainHandler.post {
                    created.release()
                    result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
                }
                return@post
            }
            active.onSurfaceAvailable(created.surface, widthPx, heightPx)
            mainHandler.post {
                slot = created
                textureId = created.textureId
                current.release()
                result.success(textureId)
            }
        }
    }

    fun resize(widthPx: Int, heightPx: Int) {
        if (disposed) return
        val current = slot ?: return
        val width = max(1, widthPx)
        val height = max(1, heightPx)
        if (this.widthPx == width && this.heightPx == height) return
        this.widthPx = width
        this.heightPx = height

        val surface = try {
            current.producer?.setSize(width, height)
            current.textureEntry?.surfaceTexture()?.setDefaultBufferSize(width, height)
            current.producer?.getSurface() ?: current.surface
        } catch (error: Throwable) {
            Log.w(TAG, "No se pudo cambiar el tamano de la textura", error)
            return
        }
        renderHandler.post { renderer?.resize(surface, width, height) }
    }

    /** Modelo de prueba empaquetado en la app. */
    fun loadModelAsset(assetPath: String, result: MethodChannel.Result) {
        if (!assetPath.lowercase().endsWith(".glb")) {
            result.error(
                ViewerErrorCodes.UNSUPPORTED_EXTENSION,
                "Solo se admiten archivos .glb (recibido: $assetPath).",
                null,
            )
            return
        }
        loadModel(ModelSource.Asset(assetPath), result)
    }

    /** Modelo elegido en el telefono (content:// o file://). */
    fun loadModelUri(uri: Uri, displayName: String?, result: MethodChannel.Result) {
        loadModel(ModelSource.Content(uri, displayName), result)
    }

    /**
     * Un solo camino de carga: leer y validar en IO, crear el asset en el hilo
     * de render. Si llega otra carga, la anterior se cancela y su respuesta se
     * ignora.
     */
    private fun loadModel(source: ModelSource, result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
            return
        }
        if (renderer == null) {
            result.error(
                ViewerErrorCodes.ENGINE_ERROR,
                "El visor no esta inicializado; no se puede cargar el modelo.",
                null,
            )
            return
        }

        val token = Any()
        loadToken = token
        currentModelSource = source
        pendingLoad?.error(ViewerErrorCodes.LOAD_CANCELLED, "Carga reemplazada por otra.", null)
        pendingLoad = result

        ioExecutor.execute {
            if (loadToken !== token || disposed) return@execute
            val buffer = try {
                source.prepare(context.applicationContext, flutterAssets)
            } catch (error: ModelLoadException) {
                mainHandler.post { finishLoad(token, error.code, error.message) }
                return@execute
            } catch (error: OutOfMemoryError) {
                mainHandler.post {
                    finishLoad(
                        token,
                        ViewerErrorCodes.OUT_OF_MEMORY,
                        "No hay memoria suficiente para abrir el modelo.",
                    )
                }
                return@execute
            } catch (error: Throwable) {
                val message = "No se pudo leer '${source.label}': " +
                    "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
                mainHandler.post { finishLoad(token, ViewerErrorCodes.READ_FAILED, message) }
                return@execute
            }

            val fileSizeBytes = buffer.remaining().toLong()
            val modelInfo = try {
                GlbModelInfoParser.parse(
                    buffer = buffer.duplicate(),
                    name = source.label.substringAfterLast('/'),
                    fileSizeBytes = fileSizeBytes,
                )
            } catch (error: OutOfMemoryError) {
                Log.w(TAG, "No se pudo estimar el modelo antes de cargar por falta de memoria", error)
                null
            } catch (error: Throwable) {
                Log.w(TAG, "No se pudo estimar el modelo antes de cargar", error)
                null
            }
            if (loadToken !== token || disposed) return@execute
            renderHandler.post {
                if (loadToken !== token || disposed) return@post
                val active = renderer
                if (active == null) {
                    mainHandler.post {
                        finishLoad(token, ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.")
                    }
                    return@post
                }
                active.startLoad(buffer, object : LoadListener {
                    override fun onReady() {
                        val heavy = HeavyModelThresholds.isHeavy(
                            fileSizeBytes,
                            modelInfo?.triangles ?: 0L,
                        )
                        val warning = if (heavy) {
                            "Este modelo es pesado; se abrió inicialmente en calidad Ahorro."
                        } else {
                            null
                        }
                        val summary = mapOf(
                            "heavyModel" to heavy,
                            "warning" to warning,
                            "fileSizeBytes" to fileSizeBytes,
                            "triangles" to (modelInfo?.triangles ?: 0L),
                        )
                        mainHandler.post {
                            if (modelInfo != null && loadToken === token) {
                                modelInfoCache[source.cacheKey] = modelInfo
                            }
                            finishLoad(token, null, null, summary)
                        }
                    }

                    override fun onError(code: String, message: String) {
                        mainHandler.post { finishLoad(token, code, message) }
                    }
                }, fileSizeBytes, modelInfo?.triangles ?: 0L)
            }
        }
    }

    /** Extrae estadísticas del JSON del GLB fuera de los hilos de UI y render. */
    fun modelInfo(result: MethodChannel.Result) {
        val source = currentModelSource
        if (disposed || source == null) {
            result.error(
                ViewerErrorCodes.MODEL_INFO_FAILED,
                "No hay un modelo cargado del que obtener información.",
                null,
            )
            return
        }
        val key = source.cacheKey
        modelInfoCache[key]?.let {
            result.success(it.toMap())
            return
        }
        val waiting = pendingModelInfo[key]
        if (waiting != null) {
            waiting.add(result)
            return
        }
        pendingModelInfo[key] = mutableListOf(result)
        ioExecutor.execute {
            val info = try {
                val buffer = source.prepare(context.applicationContext, flutterAssets)
                GlbModelInfoParser.parse(
                    buffer = buffer,
                    name = source.label.substringAfterLast('/'),
                    fileSizeBytes = buffer.remaining().toLong(),
                )
            } catch (error: OutOfMemoryError) {
                mainHandler.post {
                    finishModelInfo(
                        key,
                        null,
                        ViewerErrorCodes.OUT_OF_MEMORY,
                        "No hay memoria suficiente para leer la información del modelo.",
                    )
                }
                return@execute
            } catch (error: Throwable) {
                mainHandler.post {
                    finishModelInfo(
                        key,
                        null,
                        ViewerErrorCodes.MODEL_INFO_FAILED,
                        "No se pudo analizar la información del GLB: " +
                            "${error.javaClass.simpleName}: ${error.message ?: "sin detalle"}",
                    )
                }
                return@execute
            }
            mainHandler.post { finishModelInfo(key, info, null, null) }
        }
    }

    private fun finishModelInfo(
        key: String,
        info: GlbModelInfo?,
        errorCode: String?,
        errorMessage: String?,
    ) {
        val waiting = pendingModelInfo.remove(key) ?: return
        if (info != null) modelInfoCache[key] = info
        waiting.forEach { result ->
            if (info != null) {
                result.success(info.toMap())
            } else {
                result.error(
                    errorCode ?: ViewerErrorCodes.MODEL_INFO_FAILED,
                    errorMessage ?: "No se pudo analizar el modelo.",
                    null,
                )
            }
        }
    }

    fun setAutoRotate(enabled: Boolean, result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
            return
        }
        renderHandler.post { renderer?.setAutoRotate(enabled) }
        result.success(null)
    }

    fun setQualityPreset(preset: QualityPreset, result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerró.", null)
            return
        }
        qualityPreset = preset
        renderHandler.post {
            try {
                renderer?.setQualityPreset(preset)
                mainHandler.post { result.success(null) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.ENGINE_ERROR,
                        "No se pudo cambiar la calidad: ${error.javaClass.simpleName}: " +
                            (error.message ?: "sin detalle"),
                        null,
                    )
                }
            }
        }
    }

    fun setMsaaEnabled(enabled: Boolean, result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerró.", null)
            return
        }
        msaaEnabled = enabled
        renderHandler.post {
            try {
                renderer?.setMsaaEnabled(enabled)
                mainHandler.post { result.success(null) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.ENGINE_ERROR,
                        "No se pudo cambiar el suavizado: ${error.javaClass.simpleName}: " +
                            (error.message ?: "sin detalle"),
                        null,
                    )
                }
            }
        }
    }

    fun playAnimation(index: Int, result: MethodChannel.Result) {
        dispatchRendererCommand(result, invalidArguments = true) {
            it.playAnimation(index)
        }
    }

    fun pauseAnimation(result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.pauseAnimation() }
    }

    fun seekAnimation(timeSeconds: Float, result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.seekAnimation(timeSeconds) }
    }

    fun setAnimationSpeed(speed: Float, result: MethodChannel.Result) {
        dispatchRendererCommand(result, invalidArguments = true) {
            it.setAnimationSpeed(speed)
        }
    }

    fun setAnimationLoop(enabled: Boolean, result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.setAnimationLoop(enabled) }
    }

    fun animationInfo(result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
            return
        }
        val active = renderer
        if (active == null) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor no esta creado.", null)
            return
        }
        renderHandler.post {
            try {
                val info = active.animationInfo()
                mainHandler.post { result.success(info) }
            } catch (error: Throwable) {
                val message = "${error.javaClass.name}: ${error.message ?: "sin mensaje"}"
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.ENGINE_ERROR,
                        "No se pudo consultar la animación: $message",
                        null,
                    )
                }
            }
        }
    }

    fun setClearColor(argb: Int, result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
            return
        }
        renderHandler.post { renderer?.setClearColor(argb) }
        result.success(null)
    }

    fun setBackgroundMode(mode: String, result: MethodChannel.Result) {
        dispatchRendererCommand(result) { active ->
            check(active.setBackgroundMode(mode)) { "Modo de fondo desconocido: $mode" }
        }
    }

    fun setLighting(
        preset: LightingPreset,
        intensityMultiplier: Float,
        environmentRotationDegrees: Float,
        result: MethodChannel.Result,
    ) {
        dispatchRendererCommand(result) {
            it.setLighting(preset, intensityMultiplier, environmentRotationDegrees)
        }
    }

    fun setVisualMode(mode: String, result: MethodChannel.Result) {
        dispatchRendererCommand(result) {
            check(it.setVisualMode(mode)) { "Modo de visualización desconocido: $mode" }
        }
    }

    fun cameraTouchDown(result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.cameraTouchDown() }
    }

    fun cameraTouchUp(result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.cameraTouchUp() }
    }

    fun cameraGesture(
        orbitDx: Float,
        orbitDy: Float,
        panDx: Float,
        panDy: Float,
        zoomFactor: Float,
        focalX: Float?,
        focalY: Float?,
        result: MethodChannel.Result,
    ) {
        dispatchRendererCommand(result) {
            it.cameraGesture(orbitDx, orbitDy, panDx, panDy, zoomFactor, focalX, focalY)
        }
    }

    fun cameraFling(vx: Float, vy: Float, result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.cameraFling(vx, vy) }
    }

    fun resetCamera(animated: Boolean, result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.resetCamera(animated) }
    }

    fun setBoundsVisible(visible: Boolean, result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.setBoundsVisible(visible) }
    }

    fun setViewPreset(preset: CameraViewPreset, result: MethodChannel.Result) {
        dispatchRendererCommand(result) { it.setViewPreset(preset) }
    }

    fun listPieces(result: MethodChannel.Result) {
        dispatchPieceAction(result) { it.listPieces() }
    }

    fun pickPiece(x: Int, y: Int, result: MethodChannel.Result) {
        val active = renderer
        if (disposed || active == null) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor no esta creado.", null)
            return
        }
        renderHandler.post {
            try {
                active.pickPiece(x, y) { id ->
                    mainHandler.post { result.success(id) }
                }
            } catch (error: Throwable) {
                val message = "${error.javaClass.name}: ${error.message ?: "sin mensaje"}"
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.PIECE_FAILED,
                        "No se pudo seleccionar la pieza: $message",
                        null,
                    )
                }
            }
        }
    }

    fun selectPiece(id: String?, result: MethodChannel.Result) {
        dispatchPieceAction(result, invalidArguments = true) { active ->
            active.selectPiece(id)
            active.listPieces()
        }
    }

    fun setPieceVisible(id: String, visible: Boolean, result: MethodChannel.Result) {
        dispatchPieceAction(result, invalidArguments = true) {
            it.setPieceVisible(id, visible)
        }
    }

    fun isolatePiece(id: String, result: MethodChannel.Result) {
        dispatchPieceAction(result, invalidArguments = true) { it.isolatePiece(id) }
    }

    fun clearIsolation(result: MethodChannel.Result) {
        dispatchPieceAction(result) { it.clearIsolation() }
    }

    fun focusPiece(id: String, result: MethodChannel.Result) {
        dispatchPieceAction(result, invalidArguments = true) { it.focusPiece(id) }
    }

    fun restoreCamera(result: MethodChannel.Result) {
        dispatchPieceAction(result) { active ->
            active.restoreCamera()
            active.listPieces()
        }
    }

    fun getPieceInfo(id: String, result: MethodChannel.Result) {
        dispatchPieceAction(result, invalidArguments = true) { it.getPieceInfo(id) }
    }

    fun resetPieces(result: MethodChannel.Result) {
        dispatchPieceAction(result) { it.resetPieces() }
    }

    private fun dispatchPieceAction(
        result: MethodChannel.Result,
        invalidArguments: Boolean = false,
        action: (FilamentRenderer) -> Any?,
    ) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
            return
        }
        val active = renderer
        if (active == null) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor no esta creado.", null)
            return
        }
        renderHandler.post {
            try {
                val value = action(active)
                mainHandler.post { result.success(value) }
            } catch (error: Throwable) {
                val message = "${error.javaClass.name}: ${error.message ?: "sin mensaje"}"
                val code = if (invalidArguments && error is IllegalArgumentException) {
                    ViewerErrorCodes.INVALID_ARGS
                } else {
                    ViewerErrorCodes.PIECE_FAILED
                }
                mainHandler.post {
                    result.error(code, "No se pudo aplicar la acción de piezas: $message", null)
                }
            }
        }
    }

    private fun dispatchRendererCommand(
        result: MethodChannel.Result,
        invalidArguments: Boolean = false,
        action: (FilamentRenderer) -> Unit,
    ) {
        if (disposed) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor ya se cerro.", null)
            return
        }
        val active = renderer
        if (active == null) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor no esta creado.", null)
            return
        }
        renderHandler.post {
            try {
                action(active)
                mainHandler.post { result.success(null) }
            } catch (error: Throwable) {
                val message = "${error.javaClass.name}: ${error.message ?: "sin mensaje"}"
                val code = if (invalidArguments && error is IllegalArgumentException) {
                    ViewerErrorCodes.INVALID_ARGS
                } else {
                    ViewerErrorCodes.ENGINE_ERROR
                }
                val description = if (code == ViewerErrorCodes.INVALID_ARGS) {
                    "Argumento de animación inválido: $message"
                } else {
                    "Error al controlar el visor: $message"
                }
                mainHandler.post {
                    result.error(code, description, null)
                }
            }
        }
    }

    /** Pide la medicion de pixeles del proximo frame. */
    fun measurePixels(result: MethodChannel.Result) {
        val active = renderer
        if (disposed || active == null) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor no esta creado.", null)
            return
        }
        renderHandler.post { active.measurePixels() }
        result.success(null)
    }

    fun capturePixels(result: MethodChannel.Result) {
        val active = renderer
        if (disposed || active == null) {
            result.error(ViewerErrorCodes.CAPTURE_FAILED, "El visor no está listo para capturar.", null)
            return
        }
        renderHandler.post {
            try {
                active.capturePixels { captured, error ->
                    mainHandler.post {
                        if (captured == null) {
                            result.error(
                                ViewerErrorCodes.CAPTURE_FAILED,
                                "No se pudieron leer los píxeles del visor: " +
                                    "${error?.javaClass?.simpleName}: ${error?.message ?: "sin detalle"}",
                                null,
                            )
                        } else {
                            result.success(
                                mapOf(
                                    "width" to captured.width,
                                    "height" to captured.height,
                                    "rgba" to captured.rgba,
                                    "modelPixelCount" to captured.modelPixelCount,
                                    "capturedFromSurface" to captured.capturedFromSurface,
                                ),
                            )
                        }
                    }
                }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.CAPTURE_FAILED,
                        "No se pudo capturar el visor: ${error.javaClass.simpleName}: " +
                            (error.message ?: "sin detalle"),
                        null,
                    )
                }
            }
        }
    }

    fun saveScreenshot(fileName: String, png: ByteArray, result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.CAPTURE_FAILED, "El visor ya se cerró.", null)
            return
        }
        ioExecutor.execute {
            try {
                val receipt = ScreenshotFiles.saveScreenshot(context.applicationContext, fileName, png)
                mainHandler.post { result.success(receipt) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.CAPTURE_FAILED,
                        "No se pudo guardar la captura: ${error.javaClass.simpleName}: " +
                            (error.message ?: "sin detalle"),
                        null,
                    )
                }
            }
        }
    }

    fun saveThumbnail(uri: String, png: ByteArray, result: MethodChannel.Result) {
        if (disposed) {
            result.error(ViewerErrorCodes.THUMBNAIL_FAILED, "El visor ya se cerró.", null)
            return
        }
        ioExecutor.execute {
            try {
                val path = ScreenshotFiles.saveThumbnail(context.applicationContext, uri, png)
                mainHandler.post { result.success(path) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.THUMBNAIL_FAILED,
                        "No se pudo guardar la miniatura: ${error.javaClass.simpleName}: " +
                            (error.message ?: "sin detalle"),
                        null,
                    )
                }
            }
        }
    }

    /** Aplica una prueba de aislamiento y vuelve a medir pixeles. */
    fun probeToggle(probe: String, result: MethodChannel.Result) {
        val active = renderer
        if (disposed || active == null) {
            result.error(ViewerErrorCodes.ENGINE_ERROR, "El visor no esta creado.", null)
            return
        }
        renderHandler.post {
            if (!active.probeToggle(probe)) {
                mainHandler.post {
                    result.error(
                        ViewerErrorCodes.INVALID_ARGS,
                        "Prueba desconocida: '$probe'.",
                        null,
                    )
                }
                return@post
            }
            mainHandler.post { result.success(null) }
        }
    }

    /** Devuelve una foto del estado del renderer para el panel de diagnostico. */
    fun diagnostics(result: MethodChannel.Result) {
        if (disposed) {
            result.success(mapOf("viewerCreated" to false, "lastError" to "El visor ya se cerro."))
            return
        }
        val source = slot?.source ?: "ninguno"
        renderHandler.post {
            val snapshot = try {
                renderer?.stats()
            } catch (error: Throwable) {
                Log.w(TAG, "No se pudo leer el estado del visor", error)
                null
            }
            val map = if (snapshot == null) {
                mapOf(
                    "viewerCreated" to false,
                    "filamentVersion" to ViewerStats.FILAMENT_VERSION,
                    "surfaceSource" to source,
                    "lastError" to lifecycleError,
                )
            } else {
                snapshot.toMap(source)
            }
            mainHandler.post { result.success(map) }
        }
    }

    fun dispose(result: MethodChannel.Result?) {
        releaseViewer(result)
    }

    fun releaseViewer(result: MethodChannel.Result?) {
        if (disposed) {
            result?.success(null)
            return
        }
        loadToken = null
        pendingLoad?.error(ViewerErrorCodes.LOAD_CANCELLED, "El visor se cerró.", null)
        pendingLoad = null
        pendingModelInfo.values.flatten().forEach {
            it.error(ViewerErrorCodes.MODEL_INFO_FAILED, "El visor se cerró.", null)
        }
        pendingModelInfo.clear()
        pendingCreate?.error(ViewerErrorCodes.ENGINE_ERROR, "El visor se cerró.", null)
        pendingCreate = null
        currentModelSource = null
        modelInfoCache.clear()

        val current = slot
        slot = null
        try {
            current?.producer?.setCallback(null)
        } catch (_: Throwable) {
            // Ignorar: la surface ya puede estar liberada.
        }

        renderHandler.post {
            var teardownError: Throwable? = null
            try {
                renderer?.destroy()
            } catch (error: Throwable) {
                teardownError = error
                Log.e(TAG, "No se pudo cerrar el renderer", error)
            }
            renderer = null
            if (teardownError != null) {
                destroyEngineResources()
            }
            mainHandler.post {
                current?.release()
                val error = teardownError
                if (error == null) {
                    result?.success(null)
                } else {
                    result?.error(
                        ViewerErrorCodes.ENGINE_ERROR,
                        "No se pudo liberar el visor: ${error.javaClass.simpleName}: " +
                            (error.message ?: "sin detalle"),
                        null,
                    )
                }
            }
        }
    }

    fun onAppBackground() {
        if (disposed) return
        appForeground = false
        engineExpiry?.let(mainHandler::removeCallbacks)
        engineLifetime.onBackground()
        renderHandler.post { renderer?.setRenderingEnabled(false) }
        val expiry = Runnable {
            engineExpiry = null
            if (engineLifetime.onTimeout()) {
                cancelPendingLoadForEngineRelease()
                renderHandler.post { destroyEngineResources() }
            }
        }
        engineExpiry = expiry
        mainHandler.postDelayed(expiry, ENGINE_BACKGROUND_TIMEOUT_MS)
    }

    fun onAppForeground() {
        if (disposed) return
        appForeground = true
        engineExpiry?.let(mainHandler::removeCallbacks)
        engineExpiry = null
        engineLifetime.onForeground()
        renderHandler.post {
            val current = slot
            val active = renderer
            if (active == null && current != null) {
                startRenderer(current, null)
            } else {
                active?.setRenderingEnabled(true)
            }
        }
    }

    fun onTrimMemory(uiHiddenOrWorse: Boolean) {
        if (!engineLifetime.onTrimMemory(uiHiddenOrWorse)) return
        engineExpiry?.let(mainHandler::removeCallbacks)
        engineExpiry = null
        cancelPendingLoadForEngineRelease()
        renderHandler.post { destroyEngineResources() }
    }

    private fun cancelPendingLoadForEngineRelease() {
        val callback = pendingLoad ?: return
        loadToken = null
        pendingLoad = null
        currentModelSource = null
        callback.error(
            ViewerErrorCodes.LOAD_CANCELLED,
            "La carga se canceló al liberar el motor por presión de memoria.",
            null,
        )
    }

    fun shutdown() {
        if (disposed) return
        disposed = true
        engineExpiry?.let(mainHandler::removeCallbacks)
        engineExpiry = null
        loadToken = null
        pendingLoad?.error(ViewerErrorCodes.LOAD_CANCELLED, "El visor se cerró.", null)
        pendingLoad = null
        pendingModelInfo.values.flatten().forEach {
            it.error(ViewerErrorCodes.MODEL_INFO_FAILED, "El visor se cerró.", null)
        }
        pendingModelInfo.clear()
        pendingCreate?.error(ViewerErrorCodes.ENGINE_ERROR, "El visor se cerró.", null)
        pendingCreate = null
        currentModelSource = null
        modelInfoCache.clear()
        val current = slot
        slot = null
        renderHandler.post {
            destroyEngineResources()
            renderThread.quitSafely()
            mainHandler.post {
                current?.release()
                ioExecutor.shutdownNow()
            }
        }
    }

    private fun destroyEngineResources() {
        var teardownError: Throwable? = null
        try {
            renderer?.destroy()
        } catch (error: Throwable) {
            teardownError = error
            Log.e(TAG, "No se pudo cerrar el renderer antes del Engine", error)
        }
        renderer = null
        try {
            engine?.destroy()
        } catch (error: Throwable) {
            if (teardownError == null) teardownError = error
            Log.e(TAG, "No se pudo destruir el Engine", error)
        }
        engine = null
        engineLifetime.onEngineDestroyed()
        lifecycleError = teardownError?.let {
            "${ViewerErrorCodes.ENGINE_ERROR}: No se pudo liberar Filament: " +
                "${it.javaClass.simpleName}: ${it.message ?: "sin detalle"}"
        }
    }

    private fun reloadRetainedModel(source: ModelSource) {
        val token = Any()
        loadToken = token
        ioExecutor.execute {
            val buffer = try {
                source.prepare(context.applicationContext, flutterAssets)
            } catch (error: Throwable) {
                lifecycleError = "${ViewerErrorCodes.READ_FAILED}: " +
                    "${error.javaClass.simpleName}: ${error.message ?: "sin detalle"}"
                Log.e(TAG, "No se pudo restaurar el modelo tras liberar el Engine", error)
                return@execute
            }
            val sizeBytes = buffer.remaining().toLong()
            val info = try {
                GlbModelInfoParser.parse(
                    buffer.duplicate(),
                    source.label.substringAfterLast('/'),
                    sizeBytes,
                )
            } catch (error: Throwable) {
                Log.w(TAG, "No se pudieron recuperar las métricas del modelo", error)
                null
            }
            renderHandler.post {
                if (disposed || loadToken !== token) return@post
                val active = renderer ?: return@post
                active.startLoad(
                    buffer,
                    object : LoadListener {
                        override fun onReady() {
                            lifecycleError = null
                            if (info != null) modelInfoCache[source.cacheKey] = info
                            loadToken = null
                        }

                        override fun onError(code: String, message: String) {
                            lifecycleError = "$code: $message"
                            loadToken = null
                        }
                    },
                    sizeBytes,
                    info?.triangles ?: 0L,
                )
            }
        }
    }

    private fun finishLoad(
        token: Any,
        error: String?,
        message: String?,
        successValue: Any? = null,
    ) {
        if (loadToken !== token) return
        loadToken = null
        val callback = pendingLoad ?: return
        pendingLoad = null
        if (error == null) {
            callback.success(successValue)
        } else {
            callback.error(error, message ?: "Error desconocido.", null)
        }
    }
}
