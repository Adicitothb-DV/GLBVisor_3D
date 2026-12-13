package com.glbvisor.glbvisor.viewer

import android.content.Context
import android.util.Log
import android.view.Choreographer
import android.view.Surface
import com.google.android.filament.Engine
import com.google.android.filament.IndirectLight
import com.google.android.filament.LightManager
import com.google.android.filament.PixelBufferDescriptor
import com.google.android.filament.Renderer
import com.google.android.filament.Scene
import com.google.android.filament.SwapChain
import com.google.android.filament.Texture
import com.google.android.filament.View
import com.google.android.filament.Viewport
import com.google.android.filament.utils.KTX1Loader
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin

/** Resultado de una carga asincrona, siempre reenviado al hilo principal. */
internal interface LoadListener {
    fun onReady()
    fun onError(code: String, message: String)
}

/**
 * Duenio de todos los objetos de Filament. Se construye y se usa UNICAMENTE en
 * el hilo "glbvisor-render".
 *
 * Render bajo demanda: Choreographer solo programa un frame si hay algo nuevo
 * (dirty), si el modelo sigue cargando o si el auto-giro esta activo.
 */
internal class FilamentRenderer(
    context: Context,
    flutterAssets: FlutterAssets,
    widthPx: Int,
    heightPx: Int,
    clearColorArgb: Int,
    msaaRequested: Boolean,
) {
    companion object {
        private const val TAG = "GlbVisor"
        private const val IBL_ASSET = "assets/ibl/studio_ibl.ktx"
        private const val FOV_DEGREES = 45.0
        private const val MODEL_RADIUS = 1f
        private const val AUTO_ROTATE_RAD_PER_SECOND = 0.18f
        private const val CAMERA_ELEVATION_RAD = 0.20f
        private const val IBL_INTENSITY = 22000f
        private const val SUN_INTENSITY = 40000f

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
    private val engine = Engine.create()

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

    private val choreographer = Choreographer.getInstance()
    private val frameCallback = Choreographer.FrameCallback { frameTimeNanos -> onFrame(frameTimeNanos) }

    private var swapChain: SwapChain? = null
    private var indirectLight: IndirectLight? = null
    private var iblTexture: com.google.android.filament.Texture? = null

    private var width = max(1, widthPx)
    private var height = max(1, heightPx)
    private var clearColor = clearColorArgb
    private val clearRgb = IntArray(3)
    private var destroyed = false

    private var frameScheduled = false
    private var dirty = true
    private var autoRotate = false
    private var orbitRadians = 0f
    private var lastFrameNanos = 0L
    private var loadListener: LoadListener? = null

    private var frames = 0L
    private var beginFrameTrue = 0L
    private var beginFrameFalse = 0L
    private var modelLoaded = false
    private var iblLoaded = false
    private var iblEnabled = true
    private var msaaActive = false
    private var lastError: String? = null

    private var iblMode = "ninguno"
    private var iblError: String? = null
    private var iblIntensity = 0f

    private var sunIntensity = SUN_INTENSITY
    private var cullingDisabled = false

    private var cameraDistance = 0f
    private var nearPlane = 0f
    private var farPlane = 0f
    private var aspect = 1.0
    private val eye = FloatArray(3)
    private val target = floatArrayOf(0f, 0f, 0f)

    /** Medicion de pixeles: pedida por boton, se ejecuta una sola vez. */
    private var measurePending = false
    private var pixelResult: PixelProbe.Result? = null
    private var pixelReadBuffer: ByteBuffer? = null

    /** Se lee una vez: crear un contexto EGL extra en cada consulta es lento. */
    private val gpuName: String by lazy { GpuInfo.describe() }

    init {
        updateClearRgb(clearColorArgb)
        renderer.clearOptions = Renderer.ClearOptions().apply {
            clear = true
            setClearColor(clearColorArgb)
        }
        configureView(msaaRequested)
        configureLight()
        loadEnvironment()
        updateProjection()
        applyCameraOrbit()
    }

    /** Crea el primer SwapChain; el constructor no lo hace para fallar antes si el engine no arranca. */
    fun attachSurface(surface: Surface) {
        swapChain?.let { engine.destroySwapChain(it) }
        swapChain = try {
            engine.createSwapChain(surface)
        } catch (error: Throwable) {
            lastError = "SwapChain: ${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            Log.e(TAG, "No se pudo crear el SwapChain", error)
            null
        }
        requestRender()
    }

    fun onSurfaceDestroyed() {
        choreographer.removeFrameCallback(frameCallback)
        frameScheduled = false
        swapChain?.let { engine.destroySwapChain(it) }
        swapChain = null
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
        renderer.clearOptions = Renderer.ClearOptions().apply {
            clear = true
            setClearColor(argb)
        }
        requestRender()
    }

    fun setAutoRotate(enabled: Boolean) {
        if (autoRotate == enabled) return
        autoRotate = enabled
        lastFrameNanos = 0L
        requestRender()
    }

    /** Pide una lectura del frame completo; se hace en el proximo dibujo. */
    fun measurePixels() {
        measurePending = true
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
                lightManager.setIntensity(lightEntity, sunIntensity)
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

    fun startLoad(buffer: ByteBuffer, listener: LoadListener) {
        loadListener = listener
        modelLoaded = false
        lastError = null
        try {
            modelLoader.beginLoad(buffer)
        } catch (error: ModelLoadException) {
            loadListener = null
            lastError = "${error.code}: ${error.message}"
            listener.onError(error.code, error.message)
            requestRender()
            return
        } catch (error: OutOfMemoryError) {
            loadListener = null
            lastError = "${ViewerErrorCodes.OUT_OF_MEMORY}: memoria agotada"
            listener.onError(
                ViewerErrorCodes.OUT_OF_MEMORY,
                "No hay memoria suficiente para cargar el modelo.",
            )
            requestRender()
            return
        } catch (error: Throwable) {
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
        )
    }

    private fun scheduleFrame() {
        if (destroyed || frameScheduled) return
        frameScheduled = true
        choreographer.postFrameCallback(frameCallback)
    }

    private fun onFrame(frameTimeNanos: Long) {
        frameScheduled = false
        if (destroyed) return

        tickModelLoad()

        // Hay que dibujar al menos un frame justo despues de cargar: si el
        // modelo termina de cargar y no se marca dirty, nunca se ve.
        val sc = swapChain
        if (sc != null && (dirty || autoRotate || modelLoader.isLoading)) {
            updateOrbit(frameTimeNanos)
            draw(sc, frameTimeNanos)
            dirty = false
        }

        if (autoRotate || modelLoader.isLoading) {
            scheduleFrame()
        }
    }

    private fun tickModelLoad() {
        if (!modelLoader.isLoading) return
        try {
            if (modelLoader.updateLoad()) {
                val listener = loadListener
                loadListener = null
                modelLoaded = true
                lastError = null
                orbitRadians = 0f
                lastFrameNanos = 0L
                applyCameraOrbit()
                // El modelo ya esta en la escena: fuerza un frame nuevo.
                requestRender()
                listener?.onReady()
            }
        } catch (error: ModelLoadException) {
            val listener = loadListener
            loadListener = null
            modelLoaded = false
            lastError = "${error.code}: ${error.message}"
            requestRender()
            listener?.onError(error.code, error.message)
        } catch (error: OutOfMemoryError) {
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
            val listener = loadListener
            loadListener = null
            modelLoaded = false
            val message = "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
            lastError = "${ViewerErrorCodes.LOAD_FAILED}: $message"
            requestRender()
            listener?.onError(ViewerErrorCodes.LOAD_FAILED, message)
        }
    }

    private fun draw(swapChain: SwapChain, frameTimeNanos: Long) {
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
            return
        }
        beginFrameTrue++
        try {
            renderer.render(view)
            // La lectura solo es valida entre beginFrame y endFrame.
            if (measurePending) {
                measurePending = false
                measureCurrentFrame()
            }
        } catch (error: Throwable) {
            Log.w(TAG, "render fallo", error)
        } finally {
            try {
                renderer.endFrame()
                frames++
            } catch (error: Throwable) {
                Log.w(TAG, "endFrame fallo", error)
            }
        }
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
            pixelResult = PixelProbe.analyze(bytes, probeWidth, probeHeight, clearRgb)
        } catch (error: Throwable) {
            pixelResult = PixelProbe.Result(
                total = 0,
                different = 0,
                centerHex = "—",
                averageHex = "—",
                backgroundHex = PixelProbe.hex(clearRgb[0], clearRgb[1], clearRgb[2]),
                error = "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}",
            )
            Log.w(TAG, "readPixels fallo", error)
        }
    }

    private fun updateOrbit(frameTimeNanos: Long) {
        if (!autoRotate) return
        val last = lastFrameNanos
        if (last != 0L) {
            val deltaSeconds = (frameTimeNanos - last) / 1_000_000_000.0
            if (deltaSeconds > 0.0 && deltaSeconds < 0.25) {
                orbitRadians = (orbitRadians + deltaSeconds.toFloat() * AUTO_ROTATE_RAD_PER_SECOND) % (2f * Math.PI.toFloat())
            }
        }
        lastFrameNanos = frameTimeNanos
        applyCameraOrbit()
    }

    private fun applyCameraOrbit() {
        val horizontal = cameraDistance * cos(CAMERA_ELEVATION_RAD).toDouble()
        eye[0] = (sin(orbitRadians.toDouble()) * horizontal).toFloat()
        eye[1] = (sin(CAMERA_ELEVATION_RAD.toDouble()) * cameraDistance).toFloat()
        eye[2] = (cos(orbitRadians.toDouble()) * horizontal).toFloat()
        camera.lookAt(
            eye[0].toDouble(), eye[1].toDouble(), eye[2].toDouble(),
            target[0].toDouble(), target[1].toDouble(), target[2].toDouble(),
            0.0, 1.0, 0.0,
        )
        requestRender()
    }

    private fun updateProjection() {
        aspect = width.toDouble() / height.toDouble()
        // La distancia depende del aspect: en una pantalla alta el modelo
        // puede cortarse por los lados si solo se usa el campo vertical.
        cameraDistance = ViewerFraming.cameraDistance(MODEL_RADIUS, FOV_DEGREES, aspect)
        nearPlane = ViewerFraming.nearPlane(cameraDistance, MODEL_RADIUS)
        farPlane = ViewerFraming.farPlane(cameraDistance, MODEL_RADIUS)
        camera.setProjection(FOV_DEGREES, aspect, nearPlane.toDouble(), farPlane.toDouble())
        // Sin viewport explicito Filament usa uno vacio en algunas versiones:
        // el frame saldria sin contenido. Se fija en cada creacion y resize.
        view.viewport = Viewport(0, 0, max(1, width), max(1, height))
    }

    private fun configureView(msaaRequested: Boolean) {
        view.camera = camera
        view.scene = scene
        // El visor siempre tapa el fondo: sin mezcla con lo que hay detras.
        view.blendMode = View.BlendMode.OPAQUE
        view.toneMapping = View.ToneMapping.ACES
        view.bloomOptions = View.BloomOptions().apply { enabled = false }
        view.ambientOcclusionOptions = View.AmbientOcclusionOptions().apply { enabled = false }
        view.dynamicResolutionOptions = View.DynamicResolutionOptions().apply { enabled = false }

        // Filament requiere ES 3.0 en Android; se consulta ademas si el driver
        // acepta un swapchain con 4 muestras antes de activar MSAA.
        val msaaSupported = msaaRequested && SwapChain.isMSAASwapChainSupported(engine, 4)
        msaaActive = msaaSupported
        view.multiSampleAntiAliasingOptions = View.MultiSampleAntiAliasingOptions().apply {
            enabled = msaaSupported
            sampleCount = if (msaaSupported) 4 else 1
        }
        if (!msaaSupported) {
            view.antiAliasing = View.AntiAliasing.FXAA
        }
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
        choreographer.removeFrameCallback(frameCallback)
        frameScheduled = false
        loadListener = null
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
        engine.destroy()
    }

    private fun Renderer.ClearOptions.setClearColor(argb: Int) {
        val alpha = ((argb shr 24) and 0xFF) / 255.0
        val red = srgbToLinear(((argb shr 16) and 0xFF) / 255.0)
        val green = srgbToLinear(((argb shr 8) and 0xFF) / 255.0)
        val blue = srgbToLinear((argb and 0xFF) / 255.0)
        setClearColor(red, green, blue, alpha)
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
