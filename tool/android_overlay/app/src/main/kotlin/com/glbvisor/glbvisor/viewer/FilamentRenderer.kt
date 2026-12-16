package com.glbvisor.glbvisor.viewer

import android.content.Context
import android.graphics.Bitmap
import android.os.Debug
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Log
import android.view.Choreographer
import android.view.PixelCopy
import android.view.Surface
import com.google.android.filament.IndirectLight
import com.google.android.filament.Engine
import com.google.android.filament.LightManager
import com.google.android.filament.PixelBufferDescriptor
import com.google.android.filament.Renderer
import com.google.android.filament.Scene
import com.google.android.filament.SwapChain
import com.google.android.filament.Texture
import com.google.android.filament.View
import com.google.android.filament.Viewport
import com.google.android.filament.gltfio.Animator
import com.google.android.filament.utils.KTX1Loader
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.ArrayDeque
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.cos
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin

/** Resultado de una carga asincrona, siempre reenviado al hilo principal. */
internal interface LoadListener {
    fun onReady()
    fun onError(code: String, message: String)
}

internal data class CapturedPixels(
    val width: Int,
    val height: Int,
    val rgba: ByteArray,
    val modelPixelCount: Int,
    val capturedFromSurface: Boolean = false,
)

private data class SurfaceCaptureSnapshot(
    val surface: Surface?,
    val widthPx: Int,
    val heightPx: Int,
    val backgroundRgb: IntArray,
)

private data class DeferredSurfaceFallback(
    val callback: (CapturedPixels?, Throwable?) -> Unit,
    val error: Throwable,
    val snapshot: SurfaceCaptureSnapshot,
)

/**
 * Duenio de todos los objetos de Filament. Se construye y se usa UNICAMENTE en
 * el hilo "glbvisor-render".
 *
 * Render bajo demanda: Choreographer solo programa un frame si hay algo nuevo
 * (dirty), si el modelo sigue cargando o si una animacion/auto-giro esta activo.
 */
internal class FilamentRenderer(
    context: Context,
    private val engine: Engine,
    flutterAssets: FlutterAssets,
    widthPx: Int,
    heightPx: Int,
    clearColorArgb: Int,
    backgroundMode: String,
    msaaRequested: Boolean,
    qualityPreset: QualityPreset,
) {
    companion object {
        private const val TAG = "GlbVisor"
        private const val IBL_ASSET = "assets/ibl/studio_ibl.ktx"
        private const val FOV_DEGREES = 45.0
        private const val VIEW_ANIMATION_DURATION_NANOS = 300_000_000L
        private const val MODEL_RADIUS = 1f
        private const val AUTO_ROTATE_RAD_PER_SECOND = 0.18f
        private const val AUTO_ROTATE_DEGREES_PER_SECOND = 10.31324f
        private const val IBL_INTENSITY = 22000f
        private const val SUN_INTENSITY = 40000f
        private const val AUTO_ROTATE_RESUME_DELAY_NANOS = 200_000_000L
        private const val DIAGNOSTIC_WINDOW_NANOS = 1_000_000_000L
        private const val TRANSPARENT_ALPHA_THRESHOLD = 8
        private const val MAX_CAPTURE_BYTES = 64L * 1024 * 1024
        private const val PIECE_FOCUS_DURATION_NANOS = 300_000_000L
        private val PIECE_ACCENT = floatArrayOf(0.91f, 0.33f, 0.13f)

        /** Nombres de las pruebas de aislamiento que llegan desde Dart. */
        const val PROBE_CULLING = "culling"
        const val PROBE_SUN = "sun"
        const val PROBE_IBL = "ibl"

        /**
         * Irradiancia del mismo entorno expresada con armonicos esfericos
         * (salida "irradiance, pre-scaled base" de cmgen). Es el respaldo cuando
         * el KTX no se puede cargar: el visor nunca queda sin luz ambiental.
         */
        private val SH_IRRADIANCE = floatArrayOf(
            0.7855355f, 0.7855355f, 0.7855365f,
            0.4003300f, 0.4003300f, 0.4003293f,
            -0.4537342f, -0.4537342f, -0.4537209f,
            -0.0838139f, -0.0838139f, -0.0837730f,
            -0.0579425f, -0.0579425f, -0.0579056f,
            -0.1977601f, -0.1977601f, -0.1977499f,
            0.0911464f, 0.0911464f, 0.0911357f,
            -0.0946728f, -0.0946728f, -0.0946607f,
            -0.0039464f, -0.0039464f, -0.0039446f,
        )
    }

    private val assets = flutterAssets
    /** Backend real del engine (OpenGL o Vulkan); se lee una vez, al crear. */
    private val backendName: String = try {
        engine.backend.name
    } catch (error: Throwable) {
        Log.w(TAG, "No se pudo leer el backend de Filament", error)
        "desconocido"
    }

    private val renderer = engine.createRenderer()
    private val scene = engine.createScene()
    private val view = engine.createView()
    private val cameraEntity = engine.entityManager.create()
    private val camera = engine.createCamera(cameraEntity)
    private val lightEntity = engine.entityManager.create()
    private val lightManager = engine.lightManager
    private val modelLoader = ModelLoader(engine, scene)
    private val boundsOverlayLazy = lazy(LazyThreadSafetyMode.NONE) {
        BoundsOverlay(engine, scene, assets)
    }
    private val boundsOverlay by boundsOverlayLazy
    private val pieceBoundsOverlayLazy = lazy(LazyThreadSafetyMode.NONE) {
        BoundsOverlay(engine, scene, assets, PIECE_ACCENT)
    }
    private val pieceBoundsOverlay by pieceBoundsOverlayLazy
    private val piecePickHandler = Handler(
        Looper.myLooper() ?: error("FilamentRenderer requiere un Looper de render."),
    )

    private val choreographer = Choreographer.getInstance()
    private val frameCallback = Choreographer.FrameCallback { frameTimeNanos -> onFrame(frameTimeNanos) }
    private val captureThread = lazy(LazyThreadSafetyMode.NONE) {
        HandlerThread("glbvisor-capture").apply { start() }
    }
    private val captureHandler by lazy(LazyThreadSafetyMode.NONE) {
        Handler(captureThread.value.looper)
    }

    private var swapChain: SwapChain? = null
    private var indirectLight: IndirectLight? = null
    private var iblTexture: com.google.android.filament.Texture? = null

    private var width = max(1, widthPx)
    private var height = max(1, heightPx)
    private var clearColor = clearColorArgb
    private val clearRgb = IntArray(3)
    private var requestedBackgroundMode = backgroundMode
    private var activeBackgroundMode = backgroundMode
    private var backgroundFallbackReason: String? = null
    private var backgroundReadHex = "—"
    private var backgroundReadAlpha = -1
    private var backgroundCheckPending = backgroundMode == ViewerBackground.TRANSPARENT
    private var transparentBeginFrameFailures = 0
    private var destroyed = false
    private var renderingEnabled = true

    private var frameScheduled = false
    private var dirty = true
    private var autoRotate = false
    private var autoRotateWasRunning = false
    private var lastFrameNanos = 0L
    private var autoRotatePausedUntilNanos = 0L
    private val animationTimeline = AnimationTimeline()
    private var selectedAnimationIndex = -1
    private var cameraGestureActive = false
    private var activeSurface: Surface? = null
    private var loadListener: LoadListener? = null
    private val cameraInputTimes = ArrayDeque<Long>()
    private val gestureFrameTimes = ArrayDeque<Long>()
    private val renderedFrameTimesMs = ArrayDeque<Double>()
    private val qualityPolicy = AdaptiveQualityPolicy()
    private var lastPerformanceFrameNanos = 0L
    private var idleFrameCallbacks = 0L
    private var modelLoadStartedNanos = 0L
    private var modelLoadTimeMs = 0L
    private var modelFileSizeBytes = 0L
    private var modelTriangles = 0L
    private var heavyModel = false
    private var qualityMotionActive = false
    private var supportedMsaa = false
    private var userMsaaEnabled = msaaRequested
    private var appliedQualityLevel: QualityLevel? = null
    private var captureFullQuality = false

    private var frames = 0L
    private var beginFrameTrue = 0L
    private var beginFrameFalse = 0L
    private var modelLoaded = false
    private var selectedPieceId: String? = null
    private val pieceCameraState = PieceCameraState()
    private val appliedPieceVisibility = mutableMapOf<Int, Boolean>()
    private var boundsRequested = false
    private var boundsError: String? = null
    private var iblLoaded = false
    private var iblEnabled = true
    private var msaaActive = false
    private var lastError: String? = null

    private var iblMode = "ninguno"
    private var iblError: String? = null
    private var iblIntensity = 0f

    private var sunIntensity = SUN_INTENSITY
    private var cullingDisabled = false
    private var lightingPreset = LightingPreset.STUDIO
    private var clayMode = false

    private var cameraDistance = 0f
    private var nearPlane = 0f
    private var farPlane = 0f
    private var aspect = 1.0
    private val eye = FloatArray(3)
    private val target = FloatArray(3)
    private val cameraController = CameraController(
        framingDistance = ViewerFraming.cameraDistance(
            MODEL_RADIUS,
            FOV_DEGREES,
            width.toDouble() / height,
        ),
        viewportHeight = height,
        fovDegrees = FOV_DEGREES,
        modelRadius = MODEL_RADIUS,
    )

    /** Medicion de pixeles: pedida por boton, se ejecuta una sola vez. */
    private var measurePending = false
    private var capturePending: ((CapturedPixels?, Throwable?) -> Unit)? = null
    private val captureCompletion =
        AtomicReference<((CapturedPixels?, Throwable?) -> Unit)?>(null)
    private var pixelResult: PixelProbe.Result? = null
    private var pixelReadBuffer: ByteBuffer? = null

    /** Se lee una vez: crear un contexto EGL extra en cada consulta es lento. */
    private val gpuName: String by lazy { GpuInfo.describe() }

    init {
        qualityPolicy.setPreset(qualityPreset)
        updateClearRgb(clearColorArgb)
        configureView(msaaRequested)
        configureBackground(activeBackgroundMode)
        configureLight()
        loadEnvironment()
        updateProjection()
        applyCameraPose()
    }

    /** Crea el primer SwapChain; el constructor no lo hace para fallar antes si el engine no arranca. */
    fun attachSurface(surface: Surface) {
        activeSurface = surface
        swapChain?.let { engine.destroySwapChain(it) }
        swapChain = try {
            createSwapChain(surface)
        } catch (error: Throwable) {
            lastError = "SwapChain: ${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            Log.e(TAG, "No se pudo crear el SwapChain", error)
            null
        }
        requestRender()
    }

    fun setBoundsVisible(visible: Boolean) {
        if (visible && !modelLoaded) {
            throw IllegalStateException("No hay un modelo listo para medir.")
        }
        boundsRequested = visible
        boundsError = null
        if (visible) {
            updateBoundsOverlay(throwOnError = true)
        } else if (boundsOverlayLazy.isInitialized()) {
            boundsOverlay.hide()
        }
        requestRender()
    }

    fun setViewPreset(preset: CameraViewPreset) {
        cameraGestureActive = false
        pauseAutoRotate()
        cameraController.animateTo(preset, VIEW_ANIMATION_DURATION_NANOS)
        applyCameraPose()
    }

    fun listPieces(): Map<String, Any?> {
        val pieces = modelLoader.pieceModel ?: throw IllegalStateException(
            "No hay piezas disponibles hasta que el modelo termine de cargar.",
        )
        return pieceSnapshot(pieces)
    }

    fun pickPiece(x: Int, y: Int, callback: (String?) -> Unit) {
        require(x in 0 until width && y in 0 until height) {
            "Las coordenadas de selección están fuera del visor."
        }
        if (!modelLoaded) {
            callback(null)
            return
        }
        view.pick(x, height - 1 - y, piecePickHandler) { result ->
            callback(modelLoader.pieceModel?.pieceIdForEntity(result.renderable))
        }
        requestRender()
    }

    fun selectPiece(id: String?) {
        val pieces = modelLoader.pieceModel
        if (id != null) {
            require(pieces?.findPiece(id) != null) { "La pieza seleccionada ya no existe." }
        }
        selectedPieceId = id
        updatePieceBoundsOverlay()
        requestRender()
    }

    fun setPieceVisible(id: String, visible: Boolean): Map<String, Any?> {
        val pieces = requirePieces()
        require(pieces.setVisible(id, visible)) { "La pieza no existe o no tiene geometría." }
        applyPieceVisibility(pieces)
        return pieceSnapshot(pieces)
    }

    fun isolatePiece(id: String): Map<String, Any?> {
        val pieces = requirePieces()
        require(pieces.isolate(id)) { "La pieza no existe o no tiene geometría." }
        applyPieceVisibility(pieces)
        return pieceSnapshot(pieces)
    }

    fun clearIsolation(): Map<String, Any?> {
        val pieces = requirePieces()
        pieces.clearIsolation()
        applyPieceVisibility(pieces)
        return pieceSnapshot(pieces)
    }

    fun focusPiece(id: String): Map<String, Any?> {
        val pieces = requirePieces()
        val bounds = livePieceBounds(pieces, id)
            ?: throw IllegalArgumentException("La pieza no tiene una caja medible.")
        pieceCameraState.focusFrom(cameraController.pose)
        val center = bounds.center
        val radius = ViewerFraming.radius(bounds.halfExtent).coerceAtLeast(0.01f)
        val distance = ViewerFraming.cameraDistance(radius, FOV_DEGREES, aspect)
        val current = cameraController.pose
        cameraGestureActive = false
        pauseAutoRotate()
        cameraController.animateTo(
            current.copy(
                targetX = center.x,
                targetY = center.y,
                targetZ = center.z,
                distance = distance,
            ),
            PIECE_FOCUS_DURATION_NANOS,
        )
        applyCameraPose()
        return pieceSnapshot(pieces)
    }

    fun restoreCamera(): Boolean {
        val original = pieceCameraState.takeRestorePose() ?: return false
        cameraGestureActive = false
        pauseAutoRotate()
        cameraController.animateTo(original, PIECE_FOCUS_DURATION_NANOS)
        applyCameraPose()
        return true
    }

    fun getPieceInfo(id: String): Map<String, Any?> {
        val pieces = requirePieces()
        val piece = pieces.findPiece(id)
            ?: throw IllegalArgumentException("La pieza solicitada no existe.")
        val bounds = pieces.boundsFor(id)
        return mapOf(
            "id" to piece.id,
            "name" to piece.name,
            "parentId" to piece.parentId,
            "depth" to piece.depth,
            "hasGeometry" to piece.hasGeometry,
            "visible" to piece.visible,
            "width" to bounds?.width,
            "height" to bounds?.height,
            "depthMeters" to bounds?.depth,
        )
    }

    fun resetPieces(): Map<String, Any?> {
        val pieces = requirePieces()
        pieces.reset()
        applyPieceVisibility(pieces)
        restoreCamera()
        return pieceSnapshot(pieces)
    }

    fun onSurfaceDestroyed() {
        choreographer.removeFrameCallback(frameCallback)
        frameScheduled = false
        capturePending?.invoke(null, IllegalStateException("La superficie del visor dejó de estar disponible."))
        capturePending = null
        captureCompletion.getAndSet(null)
            ?.invoke(null, IllegalStateException("La superficie del visor dejó de estar disponible."))
        captureFullQuality = false
        lastFrameNanos = 0L
        lastPerformanceFrameNanos = 0L
        cameraGestureActive = false
        qualityPolicy.onInteractionEnd(
            System.nanoTime(),
            AUTO_ROTATE_RESUME_DELAY_NANOS,
        )
        activeSurface = null
        swapChain?.let { engine.destroySwapChain(it) }
        swapChain = null
    }

    fun setRenderingEnabled(enabled: Boolean) {
        if (renderingEnabled == enabled) return
        renderingEnabled = enabled
        lastFrameNanos = 0L
        lastPerformanceFrameNanos = 0L
        autoRotateWasRunning = false
        if (!enabled) {
            choreographer.removeFrameCallback(frameCallback)
            frameScheduled = false
            cameraGestureActive = false
            qualityPolicy.onInteractionEnd(
                System.nanoTime(),
                AUTO_ROTATE_RESUME_DELAY_NANOS,
            )
            qualityMotionActive = false
            applyQuality(System.nanoTime())
            return
        }
        requestRender()
    }

    fun onSurfaceAvailable(surface: Surface, widthPx: Int, heightPx: Int) {
        width = max(1, widthPx)
        height = max(1, heightPx)
        updateProjection()
        attachSurface(surface)
    }

    fun resize(surface: Surface, widthPx: Int, heightPx: Int) {
        width = max(1, widthPx)
        height = max(1, heightPx)
        updateProjection()
        attachSurface(surface)
    }

    fun setClearColor(argb: Int) {
        clearColor = argb
        updateClearRgb(argb)
        configureBackground(activeBackgroundMode)
        backgroundCheckPending = true
        requestRender()
    }

    fun setBackgroundMode(mode: String): Boolean {
        if (mode != ViewerBackground.TRANSPARENT && mode != ViewerBackground.SOLID) return false
        requestedBackgroundMode = mode
        activeBackgroundMode = mode
        backgroundFallbackReason = null
        backgroundCheckPending = mode == ViewerBackground.TRANSPARENT
        configureBackground(activeBackgroundMode)
        activeSurface?.let(::attachSurface) ?: requestRender()
        return true
    }

    fun setAutoRotate(enabled: Boolean) {
        if (autoRotate == enabled) return
        autoRotate = enabled
        autoRotateWasRunning = false
        lastFrameNanos = 0L
        requestRender()
    }

    fun setQualityPreset(preset: QualityPreset) {
        qualityPolicy.setPreset(preset)
        applyQuality(System.nanoTime())
        requestRender()
    }

    fun setMsaaEnabled(enabled: Boolean) {
        if (userMsaaEnabled == enabled) return
        userMsaaEnabled = enabled
        applyQuality(System.nanoTime())
        requestRender()
    }

    fun animationInfo(): Map<String, Any?> {
        val animations = modelLoader.modelAnimations
        return mapOf(
            "count" to animations.size,
            "animations" to animations.map { animation ->
                mapOf(
                    "index" to animation.index,
                    "name" to animation.name,
                    "duration" to animation.durationSeconds.toDouble(),
                )
            },
            "selectedIndex" to selectedAnimationIndex.takeIf { it >= 0 },
            "currentTime" to animationTimeline.timeSeconds.toDouble(),
            "playing" to animationTimeline.isPlaying,
            "speed" to animationTimeline.speed.toDouble(),
            "loop" to animationTimeline.loop,
        )
    }

    fun playAnimation(index: Int) {
        val animation = modelLoader.modelAnimations.getOrNull(index)
            ?: throw IllegalArgumentException("No existe la animación $index.")
        if (selectedAnimationIndex != index) {
            selectedAnimationIndex = index
            animationTimeline.selectDuration(animation.durationSeconds)
        }
        lastFrameNanos = 0L
        animationTimeline.play()
        applyAnimationPose()
        requestRender()
    }

    fun pauseAnimation() {
        requireAnimationSelected()
        animationTimeline.pause()
    }

    fun seekAnimation(timeSeconds: Float) {
        requireAnimationSelected()
        animationTimeline.seek(timeSeconds)
        applyAnimationPose()
        requestRender()
    }

    fun setAnimationSpeed(speed: Float) {
        requireAnimationSelected()
        animationTimeline.setSpeed(speed)
    }

    fun setAnimationLoop(enabled: Boolean) {
        requireAnimationSelected()
        animationTimeline.setLoop(enabled)
    }

    fun setLighting(
        preset: LightingPreset,
        intensityMultiplier: Float,
        environmentRotationDegrees: Float,
    ) {
        lightingPreset = preset
        val parameters = LightingSettings.parametersFor(preset)
        sunIntensity = parameters.sunIntensity * intensityMultiplier
        val sunInstance = lightManager.getInstance(lightEntity)
        lightManager.setIntensity(sunInstance, sunIntensity)
        if (!parameters.followsCamera) {
            lightManager.setDirection(
                sunInstance,
                parameters.sunDirectionX,
                parameters.sunDirectionY,
                parameters.sunDirectionZ,
            )
        }
        iblIntensity = parameters.iblIntensity * intensityMultiplier
        indirectLight?.let { light ->
            light.intensity = iblIntensity
            light.setRotation(environmentRotationMatrix(environmentRotationDegrees))
        }
        if (parameters.followsCamera) updateFrontLightDirection()
        requestRender()
    }

    fun setVisualMode(mode: String): Boolean {
        when (mode) {
            "normal" -> {
                if (!clayMode) return true
                modelLoader.setClayMode(false)
                clayMode = false
            }

            "clay" -> {
                if (clayMode) return true
                modelLoader.setClayMode(true)
                clayMode = true
            }

            else -> return false
        }
        requestRender()
        return true
    }

    fun cameraTouchDown() {
        recordCameraInput()
        cameraGestureActive = true
        lastPerformanceFrameNanos = 0L
        qualityPolicy.onInteractionStart()
        applyQuality(System.nanoTime())
        cameraController.cancelMotion()
        pauseAutoRotate()
        applyCameraPose()
        requestRender()
    }

    fun cameraTouchUp() {
        recordCameraInput()
        cameraGestureActive = false
        qualityPolicy.onInteractionEnd(System.nanoTime(), AUTO_ROTATE_RESUME_DELAY_NANOS)
        if (autoRotate) cameraController.reset(animated = true)
        applyCameraPose()
        applyQuality(System.nanoTime())
        pauseAutoRotate()
        requestRender()
    }

    fun cameraGesture(
        orbitDx: Float,
        orbitDy: Float,
        panDx: Float,
        panDy: Float,
        zoomFactor: Float,
        focalX: Float?,
        focalY: Float?,
    ) {
        recordCameraInput()
        qualityPolicy.onInteractionStart()
        applyQuality(System.nanoTime())
        pauseAutoRotate()
        if (orbitDx != 0f || orbitDy != 0f) cameraController.onOrbit(orbitDx, orbitDy)
        if (panDx != 0f || panDy != 0f) cameraController.onPan(panDx, panDy)
        if (zoomFactor != 1f) {
            cameraController.onZoom(zoomFactor, focalX, focalY, width, height)
        }
        applyCameraPose()
        requestRender()
    }

    fun cameraFling(vx: Float, vy: Float) {
        recordCameraInput()
        cameraGestureActive = false
        qualityPolicy.onInteractionEnd(System.nanoTime(), AUTO_ROTATE_RESUME_DELAY_NANOS)
        pauseAutoRotate()
        if (autoRotate) {
            if (!cameraController.isAnimating) cameraController.reset(animated = true)
        } else {
            cameraController.fling(vx, vy)
        }
        applyQuality(System.nanoTime())
        requestRender()
    }

    fun resetCamera(animated: Boolean) {
        recordCameraInput()
        cameraGestureActive = false
        pauseAutoRotate()
        cameraController.reset(animated)
        applyCameraPose()
        requestRender()
    }

    /** Pide una lectura del frame completo; se hace en el proximo dibujo. */
    fun measurePixels() {
        measurePending = true
        requestRender()
    }

    /** Captura el siguiente frame dentro del ciclo beginFrame/endFrame. */
    fun capturePixels(callback: (CapturedPixels?, Throwable?) -> Unit) {
        if (destroyed || !renderingEnabled) {
            callback(null, IllegalStateException("El visor está oculto o cerrado."))
            return
        }
        val sc = swapChain
        if (sc == null || activeSurface == null) {
            callback(null, IllegalStateException("La superficie del visor no está lista."))
            return
        }
        if (width <= 0 || height <= 0) {
            callback(null, IllegalStateException("La superficie del visor tiene tamaño cero."))
            return
        }
        if (capturePending != null || captureCompletion.get() != null) {
            callback(null, IllegalStateException("Ya hay una captura en curso."))
            return
        }
        capturePending = callback
        captureFullQuality = true
        applyQuality(System.nanoTime())
        requestRender()
    }

    /**
     * Pruebas de aislamiento. Cada una cambia una cosa y vuelve a medir los
     * pixeles, para comparar el numero antes y despues.
     */
    fun probeToggle(probe: String): Boolean {
        when (probe) {
            PROBE_CULLING -> {
                cullingDisabled = !cullingDisabled
                modelLoader.setCullingEnabled(!cullingDisabled)
            }

            PROBE_SUN -> {
                sunIntensity = if (sunIntensity > SUN_INTENSITY * 2f) {
                    SUN_INTENSITY
                } else {
                    SUN_INTENSITY * 4f
                }
                lightManager.setIntensity(lightManager.getInstance(lightEntity), sunIntensity)
            }

            PROBE_IBL -> {
                iblEnabled = !iblEnabled
                scene.indirectLight = if (iblEnabled) indirectLight else null
            }

            else -> return false
        }
        measurePending = true
        requestRender()
        return true
    }

    fun startLoad(
        buffer: ByteBuffer,
        listener: LoadListener,
        fileSizeBytes: Long,
        triangles: Long,
    ) {
        loadListener = listener
        modelLoaded = false
        renderedFrameTimesMs.clear()
        lastPerformanceFrameNanos = 0L
        qualityPolicy.resetMeasurements()
        modelFileSizeBytes = fileSizeBytes
        modelTriangles = triangles
        heavyModel = HeavyModelThresholds.isHeavy(fileSizeBytes, triangles)
        qualityPolicy.setHeavyModel(heavyModel)
        modelLoadStartedNanos = android.os.SystemClock.elapsedRealtimeNanos()
        modelLoadTimeMs = 0L
        applyQuality(System.nanoTime())
        selectedPieceId = null
        appliedPieceVisibility.clear()
        if (pieceBoundsOverlayLazy.isInitialized()) pieceBoundsOverlay.hide()
        pieceCameraState.takeRestorePose()
        animationTimeline.reset()
        selectedAnimationIndex = -1
        boundsError = null
        if (boundsOverlayLazy.isInitialized()) boundsOverlay.hide()
        lastError = null
        try {
            modelLoader.beginLoad(buffer)
        } catch (error: ModelLoadException) {
            releaseFailedModelLoad(error)
            loadListener = null
            lastError = "${error.code}: ${error.message}"
            listener.onError(error.code, error.message)
            requestRender()
            return
        } catch (error: OutOfMemoryError) {
            releaseFailedModelLoad(error)
            loadListener = null
            lastError = "${ViewerErrorCodes.OUT_OF_MEMORY}: memoria agotada"
            listener.onError(
                ViewerErrorCodes.OUT_OF_MEMORY,
                "No hay memoria suficiente para cargar el modelo.",
            )
            requestRender()
            return
        } catch (error: Throwable) {
            releaseFailedModelLoad(error)
            loadListener = null
            val message = "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            lastError = "${ViewerErrorCodes.LOAD_FAILED}: $message"
            listener.onError(ViewerErrorCodes.LOAD_FAILED, message)
            requestRender()
            return
        }
        dirty = true
        requestRender()
    }

    fun requestRender() {
        dirty = true
        scheduleFrame()
    }

    /** Foto del estado para el panel de diagnostico; se llama en el hilo de render. */
    fun stats(): ViewerStats {
        val model = modelLoader.modelStats
        val viewport = try {
            view.viewport
        } catch (_: Throwable) {
            null
        }
        return ViewerStats(
            backend = backendName,
            gpu = gpuName,
            widthPx = width,
            heightPx = height,
            viewport = if (viewport == null) {
                "sin viewport"
            } else {
                "${viewport.left},${viewport.bottom} ${viewport.width}×${viewport.height}"
            },
            frames = frames,
            beginFrameTrue = beginFrameTrue,
            beginFrameFalse = beginFrameFalse,
            modelLoaded = modelLoaded,
            iblLoaded = iblLoaded,
            iblEnabled = iblEnabled,
            msaa = msaaActive,
            autoRotate = autoRotate,
            clearColorArgb = clearColor,
            lastError = lastError,
            entities = model.entities,
            renderables = model.renderables,
            sceneEntities = model.sceneEntities,
            renderableDetail = model.renderableDetail,
            materialCount = model.materialCount,
            boxBefore = model.boxBefore,
            boxAfter = model.boxAfter,
            transformApplied = model.transformApplied,
            boundsVisible = boundsOverlayLazy.isInitialized() && boundsOverlay.isVisible,
            boundsError = boundsError,
            dimensionX = model.bounds?.width,
            dimensionY = model.bounds?.height,
            dimensionZ = model.bounds?.depth,
            loadProgress = model.loadProgress,
            camera = "eye ${formatVec(eye)} hacia ${formatVec(target)}",
            cameraDistance = cameraDistance,
            nearPlane = nearPlane,
            farPlane = farPlane,
            fovDegrees = FOV_DEGREES,
            aspect = aspect,
            lightCount = 2,
            sunIntensity = sunIntensity,
            cullingDisabled = cullingDisabled,
            iblMode = iblMode,
            iblIntensity = iblIntensity,
            iblError = iblError,
            pixels = pixelResult,
            backgroundMode = activeBackgroundMode,
            backgroundRequestedMode = requestedBackgroundMode,
            backgroundFallbackReason = backgroundFallbackReason,
            backgroundReadHex = backgroundReadHex,
            backgroundReadAlpha = backgroundReadAlpha,
            cameraInputEventsPerSecond = eventsPerSecond(cameraInputTimes),
            gestureFramesPerSecond = eventsPerSecond(gestureFrameTimes),
            frameTimeAverageMs = renderedFrameTimesMs.averageOrZero(),
            frameTimeP95Ms = renderedFrameTimesMs.percentile95OrZero(),
            idleFrameCallbacks = idleFrameCallbacks,
            modelLoadTimeMs = modelLoadTimeMs,
            nativeHeapAllocatedBytes = Debug.getNativeHeapAllocatedSize(),
            qualityPreset = qualityPolicy.preset.channelValue,
            qualityScale = qualityPolicy.currentScale(System.nanoTime()),
            heavyModel = heavyModel,
            modelFileSizeBytes = modelFileSizeBytes,
            modelTriangles = modelTriangles,
        )
    }

    private fun scheduleFrame() {
        if (destroyed || !renderingEnabled || frameScheduled) return
        frameScheduled = true
        choreographer.postFrameCallback(frameCallback)
    }

    private fun onFrame(frameTimeNanos: Long) {
        frameScheduled = false
        if (destroyed || !renderingEnabled) return

        tickModelLoad()

        val deltaNanos = if (lastFrameNanos == 0L || frameTimeNanos <= lastFrameNanos) {
            0L
        } else {
            frameTimeNanos - lastFrameNanos
        }
        lastFrameNanos = frameTimeNanos
        val animationFrame = animationTimeline.isPlaying
        if (animationFrame) {
            animationTimeline.advance(deltaNanos / 1_000_000_000f)
            applyAnimationPose()
        }
        val rotateNow = autoRotate && !cameraGestureActive &&
            !cameraController.isAnimating && frameTimeNanos >= autoRotatePausedUntilNanos
        val rotationDeltaNanos = if (rotateNow && autoRotateWasRunning) deltaNanos else 0L
        autoRotateWasRunning = rotateNow
        if (rotationDeltaNanos > 0L) {
            cameraController.rotateBy(
                AUTO_ROTATE_DEGREES_PER_SECOND *
                    rotationDeltaNanos / 1_000_000_000f,
            )
        }
        val cameraWasAnimating = cameraController.isAnimating
        val cameraAnimating = cameraController.update(deltaNanos)
        if (cameraWasAnimating || cameraAnimating) {
            pauseAutoRotate(frameTimeNanos)
        }
        val cameraChanged = rotationDeltaNanos > 0L || cameraWasAnimating
        if (cameraChanged) applyCameraPose()

        val sc = swapChain
        val hasRenderWork = dirty || cameraChanged || cameraAnimating ||
            cameraGestureActive || modelLoader.isLoading || animationFrame
        val animationActive = cameraGestureActive || cameraAnimating ||
            animationTimeline.isPlaying || rotateNow
        if (animationActive != qualityMotionActive) {
            qualityMotionActive = animationActive
            if (animationActive) {
                qualityPolicy.onInteractionStart()
            } else {
                qualityPolicy.onInteractionEnd(
                    frameTimeNanos,
                    AUTO_ROTATE_RESUME_DELAY_NANOS,
                )
            }
            applyQuality(frameTimeNanos)
        }
        if (sc != null && hasRenderWork) {
            val isGestureFrame = cameraGestureActive
            dirty = false
            if (draw(sc, frameTimeNanos)) {
                if (isGestureFrame) addTimestamp(gestureFrameTimes, frameTimeNanos)
                if (lastPerformanceFrameNanos > 0L &&
                    frameTimeNanos > lastPerformanceFrameNanos
                ) {
                    val frameTimeMs =
                        (frameTimeNanos - lastPerformanceFrameNanos) / 1_000_000.0
                    renderedFrameTimesMs.addLast(frameTimeMs)
                    while (renderedFrameTimesMs.size > 120) {
                        renderedFrameTimesMs.removeFirst()
                    }
                    qualityPolicy.addFrameTime(frameTimeMs)
                    applyQuality(frameTimeNanos)
                }
                lastPerformanceFrameNanos =
                    if (animationActive) frameTimeNanos else 0L
            }
        } else {
            idleFrameCallbacks++
            lastPerformanceFrameNanos = 0L
        }

        if (cameraGestureActive || cameraController.isAnimating ||
            modelLoader.isLoading || rotateNow || animationTimeline.isPlaying
        ) {
            scheduleFrame()
        } else if (autoRotate && frameTimeNanos < autoRotatePausedUntilNanos) {
            scheduleFrameDelayed(autoRotatePausedUntilNanos - frameTimeNanos)
        }
    }

    private fun tickModelLoad() {
        if (!modelLoader.isLoading) return
        try {
            if (modelLoader.updateLoad()) {
                if (clayMode) modelLoader.setClayMode(true)
                val listener = loadListener
                loadListener = null
                modelLoaded = true
                modelLoadTimeMs = (
                    (android.os.SystemClock.elapsedRealtimeNanos() - modelLoadStartedNanos) /
                        1_000_000L
                    ).coerceAtLeast(0L)
                lastError = null
                lastFrameNanos = 0L
                val firstAnimation = modelLoader.modelAnimations.firstOrNull()
                selectedAnimationIndex = firstAnimation?.index ?: -1
                if (firstAnimation != null) {
                    animationTimeline.selectDuration(firstAnimation.durationSeconds)
                    applyAnimationPose()
                }
                if (boundsRequested) updateBoundsOverlay()
                appliedPieceVisibility.clear()
                modelLoader.pieceModel?.visibilityByEntity()?.let(appliedPieceVisibility::putAll)
                applyCameraPose()
                // El modelo ya esta en la escena: fuerza un frame nuevo.
                requestRender()
                listener?.onReady()
            }
        } catch (error: ModelLoadException) {
            releaseFailedModelLoad(error)
            val listener = loadListener
            loadListener = null
            modelLoaded = false
            lastError = "${error.code}: ${error.message}"
            requestRender()
            listener?.onError(error.code, error.message)
        } catch (error: OutOfMemoryError) {
            releaseFailedModelLoad(error)
            val listener = loadListener
            loadListener = null
            modelLoaded = false
            lastError = "${ViewerErrorCodes.OUT_OF_MEMORY}: memoria agotada"
            requestRender()
            listener?.onError(
                ViewerErrorCodes.OUT_OF_MEMORY,
                "No hay memoria suficiente para cargar el modelo.",
            )
        } catch (error: Throwable) {
            releaseFailedModelLoad(error)
            val listener = loadListener
            loadListener = null
            modelLoaded = false
            val message = "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            lastError = "${ViewerErrorCodes.LOAD_FAILED}: $message"
            requestRender()
            listener?.onError(ViewerErrorCodes.LOAD_FAILED, message)
        }
    }

    private fun releaseFailedModelLoad(error: Throwable) {
        try {
            modelLoader.destroyCurrent()
        } catch (cleanupError: Throwable) {
            Log.e(TAG, "No se pudo liberar un modelo con carga fallida", cleanupError)
            error.addSuppressed(cleanupError)
        }
    }

    private fun draw(swapChain: SwapChain, frameTimeNanos: Long): Boolean {
        val fullQualityCaptureFrame = captureFullQuality
        val started = try {
            renderer.beginFrame(swapChain, frameTimeNanos)
        } catch (error: Throwable) {
            // Una surface destruida puede llegar antes que su callback.
            lastError = "beginFrame: ${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            Log.w(TAG, "beginFrame fallo", error)
            false
        }
        if (!started) {
            beginFrameFalse++
            capturePending?.let { callback ->
                capturePending = null
                captureFullQuality = false
                applyQuality(System.nanoTime())
                callback(null, IllegalStateException("Filament no pudo iniciar el frame de captura."))
            }
            if (activeBackgroundMode == ViewerBackground.TRANSPARENT) {
                transparentBeginFrameFailures++
                if (transparentBeginFrameFailures >= 3) {
                    fallbackToSolid(
                        "beginFrame fallo $transparentBeginFrameFailures veces con alfa.",
                        recreateSwapChain = true,
                    )
                }
            }
            return false
        }
        transparentBeginFrameFailures = 0
        beginFrameTrue++
        var deferredSurfaceFallback: DeferredSurfaceFallback? = null
        try {
            renderer.render(view)
            if (backgroundCheckPending) {
                backgroundCheckPending = false
                verifyBackgroundPixel()
            }
            // La lectura solo es valida entre beginFrame y endFrame.
            if (measurePending) {
                measurePending = false
                measureCurrentFrame()
            }
            capturePending?.let { callback ->
                capturePending = null
                val completed = AtomicBoolean(false)
                val completeOnce: (CapturedPixels?, Throwable?) -> Unit = { pixels, error ->
                    if (completed.compareAndSet(false, true)) callback(pixels, error)
                }
                val viewport = view.viewport
                val surfaceSnapshot = SurfaceCaptureSnapshot(
                    surface = activeSurface,
                    widthPx = viewport.width.takeIf { it > 0 } ?: width,
                    heightPx = viewport.height.takeIf { it > 0 } ?: height,
                    backgroundRgb = clearRgb.copyOf(),
                )
                try {
                    readCurrentPixels { pixels, error ->
                        if (pixels != null) {
                            completeOnce(pixels, null)
                        } else {
                            captureSurfacePixels(completeOnce, error, surfaceSnapshot)
                        }
                    }
                } catch (error: Throwable) {
                    deferredSurfaceFallback = DeferredSurfaceFallback(
                        callback = completeOnce,
                        error = error,
                        snapshot = surfaceSnapshot,
                    )
                }
            }
        } catch (error: Throwable) {
            capturePending?.let { callback ->
                capturePending = null
                callback(null, error)
            }
            lastError = "Captura: ${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            Log.w(TAG, "render fallo", error)
        } finally {
            try {
                renderer.endFrame()
                frames++
            } catch (error: Throwable) {
                Log.w(TAG, "endFrame fallo", error)
            }
            if (fullQualityCaptureFrame) {
                captureFullQuality = false
                applyQuality(System.nanoTime())
            }
        }
        deferredSurfaceFallback?.let { fallback ->
            captureSurfacePixels(fallback.callback, fallback.error, fallback.snapshot)
        }
        return true
    }

    /**
     * Lee el frame recien dibujado y cuenta cuantos pixeles no son del fondo.
     * Asi se sabe si Filament dibuja algo, sin mirar la pantalla.
     */
    private fun measureCurrentFrame() {
        val viewport = try {
            view.viewport
        } catch (_: Throwable) {
            null
        }
        val probeWidth = viewport?.width?.takeIf { it > 0 } ?: width
        val probeHeight = viewport?.height?.takeIf { it > 0 } ?: height
        val size = probeWidth * probeHeight * 4
        val buffer = pixelReadBuffer?.takeIf { it.capacity() >= size }
            ?: ByteBuffer.allocateDirect(size).order(ByteOrder.nativeOrder()).also {
                pixelReadBuffer = it
            }
        buffer.clear()
        try {
            val descriptor = PixelBufferDescriptor(
                buffer,
                Texture.Format.RGBA,
                Texture.Type.UBYTE,
            )
            descriptor.alignment = 1
            renderer.readPixels(0, 0, probeWidth, probeHeight, descriptor)
            buffer.rewind()
            val bytes = ByteArray(size)
            buffer.get(bytes)
            updateBackgroundRead(bytes, probeWidth, probeHeight)
            pixelResult = PixelProbe.analyze(bytes, probeWidth, probeHeight, clearRgb)
        } catch (error: Throwable) {
            pixelResult = PixelProbe.Result(
                total = 0,
                different = 0,
                centerHex = "—",
                averageHex = "—",
                backgroundHex = backgroundReadHex,
                error = "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}",
            )
            Log.w(TAG, "readPixels fallo", error)
        }
    }

    private fun readCurrentPixels(callback: (CapturedPixels?, Throwable?) -> Unit) {
        val viewport = view.viewport
        val pixelWidth = viewport.width.takeIf { it > 0 } ?: width
        val pixelHeight = viewport.height.takeIf { it > 0 } ?: height
        val byteCount = pixelWidth.toLong() * pixelHeight.toLong() * 4L
        check(pixelWidth > 0 && pixelHeight > 0 && byteCount <= MAX_CAPTURE_BYTES) {
            "La resolución del visor supera el límite de captura."
        }
        val buffer = ByteBuffer.allocateDirect(byteCount.toInt()).order(ByteOrder.nativeOrder())
        val background = clearRgb.copyOf()
        val descriptor = PixelBufferDescriptor(
            buffer,
            Texture.Format.RGBA,
            Texture.Type.UBYTE,
            1,
            0,
            0,
            0,
            captureHandler,
            Runnable {
                val completion = captureCompletion.getAndSet(null) ?: return@Runnable
                try {
                    buffer.rewind()
                    val bytes = ByteArray(byteCount.toInt())
                    buffer.get(bytes)
                    completion(
                        CapturedPixels(
                            width = pixelWidth,
                            height = pixelHeight,
                            rgba = bytes,
                            modelPixelCount = PixelProbe.countDifferentPixelsSampled(
                                bytes,
                                pixelWidth,
                                pixelHeight,
                                background,
                            ),
                        ),
                        null,
                    )
                } catch (error: Throwable) {
                    completion(null, error)
                }
            },
        )
        check(captureCompletion.compareAndSet(null, callback)) {
            "Ya hay una captura de píxeles pendiente."
        }
        try {
            renderer.readPixels(0, 0, pixelWidth, pixelHeight, descriptor)
        } catch (error: Throwable) {
            captureCompletion.compareAndSet(callback, null)
            throw error
        }
    }

    private fun captureSurfacePixels(
        callback: (CapturedPixels?, Throwable?) -> Unit,
        readPixelsError: Throwable?,
        snapshot: SurfaceCaptureSnapshot,
    ) {
        val source = snapshot.surface
        if (source == null) {
            callback(
                null,
                IllegalStateException(
                    "readPixels falló y la Surface de Filament ya no está disponible.",
                    readPixelsError,
                ),
            )
            return
        }
        val pixelWidth = snapshot.widthPx
        val pixelHeight = snapshot.heightPx
        val byteCount = pixelWidth.toLong() * pixelHeight.toLong() * 4L
        if (pixelWidth <= 0 || pixelHeight <= 0 || byteCount > MAX_CAPTURE_BYTES) {
            callback(
                null,
                IllegalStateException(
                    "readPixels falló y la resolución no permite usar PixelCopy.",
                    readPixelsError,
                ),
            )
            return
        }
        val bitmap = try {
            Bitmap.createBitmap(pixelWidth, pixelHeight, Bitmap.Config.ARGB_8888)
        } catch (error: Throwable) {
            callback(
                null,
                IllegalStateException(
                    "No se pudo reservar el respaldo PixelCopy: ${error.message}",
                    readPixelsError,
                ),
            )
            return
        }
        try {
            PixelCopy.request(
                source,
                bitmap,
                { result ->
                    if (result != PixelCopy.SUCCESS) {
                        bitmap.recycle()
                        callback(
                            null,
                            IllegalStateException(
                                "readPixels falló (${readPixelsError?.message}); " +
                                    "PixelCopy devolvió el código $result.",
                                readPixelsError,
                            ),
                        )
                        return@request
                    }
                    try {
                        val row = IntArray(pixelWidth)
                        val rgba = ByteArray(byteCount.toInt())
                        for (sourceY in 0 until pixelHeight) {
                            bitmap.getPixels(
                                row,
                                0,
                                pixelWidth,
                                0,
                                sourceY,
                                pixelWidth,
                                1,
                            )
                            val targetY = pixelHeight - 1 - sourceY
                            for (x in 0 until pixelWidth) {
                                val color = row[x]
                                val offset = (targetY * pixelWidth + x) * 4
                                rgba[offset] = (color shr 16).toByte()
                                rgba[offset + 1] = (color shr 8).toByte()
                                rgba[offset + 2] = color.toByte()
                                rgba[offset + 3] = (color ushr 24).toByte()
                            }
                        }
                        callback(
                            CapturedPixels(
                                width = pixelWidth,
                                height = pixelHeight,
                                rgba = rgba,
                                capturedFromSurface = true,
                                modelPixelCount = PixelProbe.countDifferentPixelsSampled(
                                    rgba,
                                    pixelWidth,
                                    pixelHeight,
                                    snapshot.backgroundRgb,
                                ),
                            ),
                            null,
                        )
                    } catch (error: Throwable) {
                        callback(
                            null,
                            IllegalStateException(
                                "No se pudo convertir el respaldo PixelCopy: ${error.message}",
                                readPixelsError,
                            ),
                        )
                    } finally {
                        bitmap.recycle()
                    }
                },
                captureHandler,
            )
        } catch (error: Throwable) {
            bitmap.recycle()
            callback(
                null,
                IllegalStateException(
                    "No se pudo solicitar PixelCopy: ${error.message}",
                    readPixelsError,
                ),
            )
        }
    }

    private fun applyCameraPose() {
        val pose = cameraController.pose
        val yaw = Math.toRadians(pose.yawDegrees.toDouble())
        val pitch = Math.toRadians(pose.pitchDegrees.toDouble())
        val horizontal = pose.distance * cos(pitch)
        eye[0] = (pose.targetX + sin(yaw) * horizontal).toFloat()
        eye[1] = (pose.targetY + sin(pitch) * pose.distance).toFloat()
        eye[2] = (pose.targetZ + cos(yaw) * horizontal).toFloat()
        target[0] = pose.targetX
        target[1] = pose.targetY
        target[2] = pose.targetZ
        cameraDistance = pose.distance
        nearPlane = ViewerFraming.nearPlane(cameraDistance, MODEL_RADIUS)
        farPlane = ViewerFraming.farPlane(cameraDistance, MODEL_RADIUS)
        camera.setProjection(FOV_DEGREES, aspect, nearPlane.toDouble(), farPlane.toDouble())
        camera.lookAt(
            eye[0].toDouble(), eye[1].toDouble(), eye[2].toDouble(),
            target[0].toDouble(), target[1].toDouble(), target[2].toDouble(),
            0.0, 1.0, 0.0,
        )
        if (LightingSettings.parametersFor(lightingPreset).followsCamera) {
            updateFrontLightDirection()
        }
        requestRender()
    }

    private fun applyAnimationPose() {
        val animator: Animator = modelLoader.modelAnimator ?: return
        if (selectedAnimationIndex < 0) return
        animator.applyAnimation(selectedAnimationIndex, animationTimeline.timeSeconds)
        animator.updateBoneMatrices()
    }

    private fun requireAnimationSelected() {
        if (selectedAnimationIndex < 0 ||
            modelLoader.modelAnimations.none { it.index == selectedAnimationIndex }
        ) {
            throw IllegalStateException("No hay una animación seleccionada.")
        }
    }

    private fun updateFrontLightDirection() {
        val x = target[0] - eye[0]
        val y = target[1] - eye[1]
        val z = target[2] - eye[2]
        val length = kotlin.math.sqrt(x * x + y * y + z * z)
        if (length <= 0f) return
        lightManager.setDirection(
            lightManager.getInstance(lightEntity),
            x / length,
            y / length,
            z / length,
        )
    }

    private fun environmentRotationMatrix(degrees: Float): FloatArray {
        val radians = Math.toRadians(degrees.toDouble())
        val cosine = cos(radians).toFloat()
        val sine = sin(radians).toFloat()
        return floatArrayOf(
            cosine, 0f, -sine,
            0f, 1f, 0f,
            sine, 0f, cosine,
        )
    }

    private fun updateBoundsOverlay(throwOnError: Boolean = false) {
        if (!boundsRequested || !modelLoaded) {
            if (boundsOverlayLazy.isInitialized()) boundsOverlay.hide()
            return
        }
        val bounds = modelLoader.modelStats.bounds
        val root = modelLoader.rootEntity
        if (bounds == null || root == null) {
            if (boundsOverlayLazy.isInitialized()) boundsOverlay.hide()
            return
        }
        try {
            boundsOverlay.show(bounds, root)
            boundsError = null
        } catch (error: Throwable) {
            if (boundsOverlayLazy.isInitialized()) boundsOverlay.hide()
            boundsError =
                "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            Log.e(TAG, "No se pudo mostrar la caja envolvente", error)
            if (throwOnError) throw error
        }
    }

    private fun requirePieces(): PieceModel = modelLoader.pieceModel
        ?: throw IllegalStateException("No hay un modelo de piezas cargado.")

    private fun pieceSnapshot(pieces: PieceModel): Map<String, Any?> = mapOf(
        "pieces" to pieces.allPieces().map { piece ->
            mapOf(
                "id" to piece.id,
                "name" to piece.name,
                "parentId" to piece.parentId,
                "depth" to piece.depth,
                "hasGeometry" to piece.hasGeometry,
                "visible" to piece.visible,
            )
        },
        "pieceCount" to pieces.geometricPieceCount,
        "visibleCount" to pieces.visibleGeometryCount,
        "isolationActive" to pieces.isIsolated,
        "isolatedPieceId" to pieces.isolatedId,
        "cameraFocused" to pieceCameraState.isFocused,
        "selectedPieceId" to selectedPieceId,
    )

    private fun applyPieceVisibility(pieces: PieceModel) {
        val next = pieces.visibilityByEntity()
        val toAdd = mutableListOf<Int>()
        val toRemove = mutableListOf<Int>()
        next.forEach { (entity, visible) ->
            if (appliedPieceVisibility[entity] == visible) return@forEach
            if (visible) toAdd.add(entity) else toRemove.add(entity)
        }
        if (toAdd.isNotEmpty()) scene.addEntities(toAdd.toIntArray())
        if (toRemove.isNotEmpty()) scene.removeEntities(toRemove.toIntArray())
        appliedPieceVisibility.clear()
        appliedPieceVisibility.putAll(next)
        if (toAdd.isNotEmpty() || toRemove.isNotEmpty()) requestRender()
    }

    private fun updatePieceBoundsOverlay() {
        val selected = selectedPieceId
        val pieces = modelLoader.pieceModel
        val bounds = if (selected == null || pieces == null) null else pieces.boundsFor(selected)
        val root = modelLoader.rootEntity
        if (!modelLoaded || bounds == null || root == null) {
            if (pieceBoundsOverlayLazy.isInitialized()) pieceBoundsOverlay.hide()
            return
        }
        pieceBoundsOverlay.show(bounds, root)
    }

    private fun livePieceBounds(
        pieces: PieceModel,
        id: String,
    ): AxisAlignedBounds? {
        val renderables = engine.renderableManager
        val transforms = engine.transformManager
        val bounds = pieces.geometryEntityIdsFor(id).mapNotNull { entity ->
            if (!renderables.hasComponent(entity)) return@mapNotNull null
            val renderable = renderables.getInstance(entity)
            val transform = transforms.getInstance(entity)
            if (renderable == 0 || transform == 0) return@mapNotNull null
            val box = renderables.getAxisAlignedBoundingBox(renderable)
            ModelBounds.transform(
                min = box.getMin(FloatArray(3)),
                max = box.getMax(FloatArray(3)),
                worldTransform = transforms.getWorldTransform(transform, FloatArray(16)),
            )
        }
        return ModelBounds.union(bounds)
    }

    private fun updateProjection() {
        aspect = width.toDouble() / height.toDouble()
        // La distancia depende del aspect: en una pantalla alta el modelo
        // puede cortarse por los lados si solo se usa el campo vertical.
        val framingDistance = ViewerFraming.cameraDistance(MODEL_RADIUS, FOV_DEGREES, aspect)
        cameraController.updateFraming(framingDistance, height)
        applyCameraPose()
        // Sin viewport explicito Filament usa uno vacio en algunas versiones:
        // el frame saldria sin contenido. Se fija en cada creacion y resize.
        view.viewport = Viewport(0, 0, max(1, width), max(1, height))
    }

    private fun configureView(msaaRequested: Boolean) {
        view.camera = camera
        view.scene = scene
        view.toneMapping = View.ToneMapping.ACES
        view.bloomOptions = View.BloomOptions().apply { enabled = false }
        view.ambientOcclusionOptions = View.AmbientOcclusionOptions().apply { enabled = false }
        view.dynamicResolutionOptions = View.DynamicResolutionOptions().apply { enabled = false }

        // Filament requiere ES 3.0 en Android; se consulta ademas si el driver
        // acepta un swapchain con 4 muestras antes de activar MSAA.
        supportedMsaa = SwapChain.isMSAASwapChainSupported(engine, 4)
        msaaActive = supportedMsaa && userMsaaEnabled
        view.multiSampleAntiAliasingOptions = View.MultiSampleAntiAliasingOptions().apply {
            enabled = supportedMsaa
            sampleCount = if (supportedMsaa) 4 else 1
        }
        if (!supportedMsaa) {
            view.antiAliasing = View.AntiAliasing.FXAA
        }
        view.dynamicResolutionOptions = View.DynamicResolutionOptions().apply {
            enabled = true
            minScale = 1f
            maxScale = 1f
            homogeneousScaling = true
        }
        applyQuality(System.nanoTime())
    }

    private fun applyQuality(nowNanos: Long) {
        val level = if (captureFullQuality) QualityLevel.HIGH else qualityPolicy.currentLevel(nowNanos)
        val msaa = level.msaaEnabled && supportedMsaa && userMsaaEnabled
        if (appliedQualityLevel == level && msaaActive == msaa) return
        view.dynamicResolutionOptions = View.DynamicResolutionOptions().apply {
            enabled = true
            minScale = level.scale
            maxScale = level.scale
            homogeneousScaling = true
        }
        view.multiSampleAntiAliasingOptions = View.MultiSampleAntiAliasingOptions().apply {
            enabled = msaa
            sampleCount = if (msaa) 4 else 1
        }
        msaaActive = msaa
        appliedQualityLevel = level
        dirty = true
    }

    private fun configureBackground(mode: String) {
        activeBackgroundMode = mode
        val color = ViewerBackground.clearColor(clearColor, mode)
        renderer.clearOptions = Renderer.ClearOptions().apply {
            clear = true
            setClearColor(color[0].toDouble(), color[1].toDouble(), color[2].toDouble(), color[3].toDouble())
        }
        view.blendMode = if (mode == ViewerBackground.TRANSPARENT) {
            View.BlendMode.TRANSLUCENT
        } else {
            View.BlendMode.OPAQUE
        }
    }

    private fun createSwapChain(surface: Surface): SwapChain {
        if (activeBackgroundMode == ViewerBackground.TRANSPARENT) {
            return try {
                engine.createSwapChain(surface, SwapChain.CONFIG_TRANSPARENT)
            } catch (error: Throwable) {
                activeBackgroundMode = ViewerBackground.SOLID
                backgroundFallbackReason =
                    "SwapChain transparente no disponible: ${error.javaClass.simpleName}: " +
                    (error.message ?: "sin mensaje")
                configureBackground(activeBackgroundMode)
                engine.createSwapChain(surface)
            }
        }
        return engine.createSwapChain(surface)
    }

    private fun verifyBackgroundPixel() {
        if (activeBackgroundMode != ViewerBackground.TRANSPARENT) return
        val sample = ByteBuffer.allocateDirect(4).order(ByteOrder.nativeOrder())
        try {
            val descriptor = PixelBufferDescriptor(sample, Texture.Format.RGBA, Texture.Type.UBYTE)
            descriptor.alignment = 1
            renderer.readPixels(0, 0, 1, 1, descriptor)
            sample.rewind()
            val red = sample.get().toInt() and 0xFF
            val green = sample.get().toInt() and 0xFF
            val blue = sample.get().toInt() and 0xFF
            val alpha = sample.get().toInt() and 0xFF
            backgroundReadHex = String.format("#%02X%02X%02X", red, green, blue)
            backgroundReadAlpha = alpha
            if (alpha > TRANSPARENT_ALPHA_THRESHOLD) {
                fallbackToSolid("Alfa leído en esquina $alpha/255.")
            }
        } catch (error: Throwable) {
            fallbackToSolid(
                "No se pudo verificar el alfa: ${error.javaClass.simpleName}: " +
                (error.message ?: "sin mensaje")
            )
        }
    }

    private fun updateBackgroundRead(bytes: ByteArray, pixelWidth: Int, pixelHeight: Int) {
        if (bytes.size < 4 || pixelWidth <= 0 || pixelHeight <= 0) return
        val red = bytes[0].toInt() and 0xFF
        val green = bytes[1].toInt() and 0xFF
        val blue = bytes[2].toInt() and 0xFF
        val alpha = bytes[3].toInt() and 0xFF
        backgroundReadHex = String.format("#%02X%02X%02X", red, green, blue)
        backgroundReadAlpha = alpha
        clearRgb[0] = red
        clearRgb[1] = green
        clearRgb[2] = blue
        if (activeBackgroundMode == ViewerBackground.TRANSPARENT &&
            alpha > TRANSPARENT_ALPHA_THRESHOLD
        ) {
            fallbackToSolid("Alfa leído en esquina $alpha/255.")
        }
    }

    private fun fallbackToSolid(reason: String, recreateSwapChain: Boolean = false) {
        backgroundFallbackReason = "$reason Se usa fondo sólido."
        activeBackgroundMode = ViewerBackground.SOLID
        configureBackground(activeBackgroundMode)
        if (recreateSwapChain) {
            val surface = activeSurface
            swapChain?.let { engine.destroySwapChain(it) }
            swapChain = try {
                surface?.let { engine.createSwapChain(it) }
            } catch (error: Throwable) {
                lastError = "SwapChain sólido: ${error.javaClass.simpleName}: " +
                    (error.message ?: "sin mensaje")
                Log.e(TAG, "No se pudo crear el SwapChain sólido", error)
                null
            }
        }
        requestRender()
    }

    private fun pauseAutoRotate(nowNanos: Long = System.nanoTime()) {
        autoRotatePausedUntilNanos = nowNanos + AUTO_ROTATE_RESUME_DELAY_NANOS
    }

    private fun recordCameraInput() {
        addTimestamp(cameraInputTimes, System.nanoTime())
    }

    private fun addTimestamp(queue: ArrayDeque<Long>, timeNanos: Long) {
        queue.addLast(timeNanos)
        pruneTimestamps(queue, timeNanos)
    }

    private fun eventsPerSecond(queue: ArrayDeque<Long>): Int {
        val now = System.nanoTime()
        pruneTimestamps(queue, now)
        return queue.size
    }

    private fun pruneTimestamps(queue: ArrayDeque<Long>, now: Long) {
        val cutoff = now - DIAGNOSTIC_WINDOW_NANOS
        while (queue.isNotEmpty() && queue.peekFirst() < cutoff) queue.removeFirst()
    }

    private fun scheduleFrameDelayed(delayNanos: Long) {
        if (destroyed || !renderingEnabled || frameScheduled) return
        frameScheduled = true
        choreographer.postFrameCallbackDelayed(
            frameCallback,
            max(1L, ceil(delayNanos / 1_000_000.0).toLong()),
        )
    }

    private fun configureLight() {
        LightManager.Builder(LightManager.Type.DIRECTIONAL)
            .color(1.0f, 0.97f, 0.93f)
            .intensity(SUN_INTENSITY)
            .direction(0.35f, -0.85f, 0.4f)
            .castShadows(false)
            .build(engine, lightEntity)
    }

    /**
     * Carga el IBL del asset. Si el KTX falla, se arma un IndirectLight con
     * armonicos esfericos del mismo entorno: nunca queda sin luz ambiental.
     */
    private fun loadEnvironment() {
        val failure = tryLoadIbl()
        if (failure == null) {
            iblMode = "KTX"
            iblLoaded = true
            iblIntensity = IBL_INTENSITY
            return
        }
        iblError = failure
        Log.w(TAG, "IBL no disponible: $failure")
        applyShFallback()
    }

    /** Devuelve null si el IBL quedo aplicado, o el motivo exacto del fallo. */
    private fun tryLoadIbl(): String? {
        val bytes = assets.readOrNull(IBL_ASSET)
            ?: return "no se pudo leer ${assets.candidates(IBL_ASSET)}"
        return try {
            val bundle = KTX1Loader.createIndirectLight(engine, bytes)
            val light = bundle.indirectLight ?: return "el KTX no produjo un IndirectLight"
            val cubemap = bundle.cubemap ?: return "el KTX no produjo un cubemap"
            light.intensity = IBL_INTENSITY
            indirectLight = light
            iblTexture = cubemap
            scene.indirectLight = light
            null
        } catch (error: Throwable) {
            "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
        }
    }

    private fun applyShFallback() {
        try {
            val light = IndirectLight.Builder()
                .irradiance(3, SH_IRRADIANCE)
                .intensity(IBL_INTENSITY)
                .build(engine)
            indirectLight = light
            scene.indirectLight = light
            iblMode = "SH"
            iblIntensity = IBL_INTENSITY
            iblLoaded = true
        } catch (error: Throwable) {
            iblMode = "ninguno"
            iblLoaded = false
            iblError = "${iblError ?: "IBL"}; respaldo SH fallo: " +
                "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            Log.e(TAG, "Fallo el respaldo de iluminacion", error)
        }
    }

    fun destroy() {
        if (destroyed) return
        destroyed = true
        capturePending?.invoke(null, IllegalStateException("El visor se cerró durante la captura."))
        capturePending = null
        captureCompletion.getAndSet(null)
            ?.invoke(null, IllegalStateException("El visor se cerró durante la captura."))
        animationTimeline.reset()
        selectedAnimationIndex = -1
        choreographer.removeFrameCallback(frameCallback)
        frameScheduled = false
        loadListener = null
        if (boundsOverlayLazy.isInitialized()) boundsOverlay.destroy()
        if (pieceBoundsOverlayLazy.isInitialized()) pieceBoundsOverlay.destroy()
        modelLoader.destroy()

        swapChain?.let { engine.destroySwapChain(it) }
        swapChain = null

        scene.indirectLight = null
        scene.skybox = null
        indirectLight?.let { engine.destroyIndirectLight(it) }
        iblTexture?.let { engine.destroyTexture(it) }
        indirectLight = null
        iblTexture = null

        engine.destroyView(view)
        engine.destroyScene(scene)
        engine.destroyRenderer(renderer)
        engine.destroyCameraComponent(cameraEntity)
        engine.entityManager.destroy(cameraEntity)
        engine.entityManager.destroy(lightEntity)
        if (captureThread.isInitialized()) captureThread.value.quitSafely()
    }

    private fun ArrayDeque<Double>.averageOrZero(): Double =
        if (isEmpty()) 0.0 else average()

    private fun ArrayDeque<Double>.percentile95OrZero(): Double {
        if (isEmpty()) return 0.0
        val sorted = toList().sorted()
        val index = (kotlin.math.ceil(sorted.size * 0.95).toInt() - 1)
            .coerceIn(0, sorted.lastIndex)
        return sorted[index]
    }

    /** Guarda los bytes lineales del fondo, para comparar contra la lectura. */
    private fun updateClearRgb(argb: Int) {
        clearRgb[0] = linearByte((argb shr 16) and 0xFF)
        clearRgb[1] = linearByte((argb shr 8) and 0xFF)
        clearRgb[2] = linearByte(argb and 0xFF)
    }

    private fun linearByte(channel: Int): Int =
        (srgbToLinear(channel / 255.0) * 255.0).toInt().coerceIn(0, 255)

    /** Filament espera el color de limpieza en espacio lineal. */
    private fun srgbToLinear(channel: Double): Double {
        return if (channel <= 0.04045) channel / 12.92 else ((channel + 0.055) / 1.055).pow(2.4)
    }
}
