package com.glbvisor.glbvisor.viewer

import java.util.Locale

/**
 * Foto del estado interno del visor. Solo se usa para el panel de diagnostico
 * temporal de la pantalla "Viewer Test".
 */
internal data class ViewerStats(
    val backend: String,
    val gpu: String,
    val widthPx: Int,
    val heightPx: Int,
    val viewport: String,
    val frames: Long,
    val beginFrameTrue: Long,
    val beginFrameFalse: Long,
    val modelLoaded: Boolean,
    val iblLoaded: Boolean,
    val iblEnabled: Boolean,
    val msaa: Boolean,
    val autoRotate: Boolean,
    val clearColorArgb: Int,
    val lastError: String?,
    val entities: Int,
    val renderables: Int,
    val sceneEntities: Int,
    val renderableDetail: String?,
    val materialCount: Int,
    val boxBefore: String?,
    val boxAfter: String?,
    val transformApplied: Boolean,
    val boundsVisible: Boolean,
    val boundsError: String?,
    val dimensionX: Float?,
    val dimensionY: Float?,
    val dimensionZ: Float?,
    val loadProgress: Float,
    val camera: String,
    val cameraDistance: Float,
    val nearPlane: Float,
    val farPlane: Float,
    val fovDegrees: Double,
    val aspect: Double,
    val lightCount: Int,
    val sunIntensity: Float,
    val cullingDisabled: Boolean,
    val iblMode: String,
    val iblIntensity: Float,
    val iblError: String?,
    val pixels: PixelProbe.Result?,
    val backgroundMode: String,
    val backgroundRequestedMode: String,
    val backgroundFallbackReason: String?,
    val backgroundReadHex: String,
    val backgroundReadAlpha: Int,
    val cameraInputEventsPerSecond: Int,
    val gestureFramesPerSecond: Int,
) {
    companion object {
        /** Debe coincidir con FILAMENT_VERSION de tool/apply_android_overlay.py. */
        const val FILAMENT_VERSION = "1.81.2"
    }

    fun toMap(surfaceSource: String): Map<String, Any?> = mapOf(
        "viewerCreated" to true,
        "filamentVersion" to FILAMENT_VERSION,
        "backend" to backend,
        "gpu" to gpu,
        "widthPx" to widthPx,
        "heightPx" to heightPx,
        "viewport" to viewport,
        "frames" to frames,
        "beginFrameTrue" to beginFrameTrue,
        "beginFrameFalse" to beginFrameFalse,
        "modelLoaded" to modelLoaded,
        "iblLoaded" to iblLoaded,
        "iblEnabled" to iblEnabled,
        "msaa" to msaa,
        "autoRotate" to autoRotate,
        "clearColorArgb" to clearColorArgb,
        "lastError" to lastError,
        "entities" to entities,
        "renderables" to renderables,
        "sceneEntities" to sceneEntities,
        "renderableDetail" to renderableDetail,
        "materialCount" to materialCount,
        "boxBefore" to boxBefore,
        "boxAfter" to boxAfter,
        "transformApplied" to transformApplied,
        "boundsVisible" to boundsVisible,
        "boundsError" to boundsError,
        "dimensionX" to dimensionX?.toDouble(),
        "dimensionY" to dimensionY?.toDouble(),
        "dimensionZ" to dimensionZ?.toDouble(),
        "loadProgress" to loadProgress.toDouble(),
        "camera" to camera,
        "cameraDistance" to cameraDistance.toDouble(),
        "nearPlane" to nearPlane.toDouble(),
        "farPlane" to farPlane.toDouble(),
        "fovDegrees" to fovDegrees,
        "aspect" to aspect,
        "lightCount" to lightCount,
        "sunIntensity" to sunIntensity.toDouble(),
        "cullingDisabled" to cullingDisabled,
        "iblMode" to iblMode,
        "iblIntensity" to iblIntensity.toDouble(),
        "iblError" to iblError,
        "surfaceSource" to surfaceSource,
        "pixelMeasured" to (pixels?.measured == true),
        "pixelTotal" to (pixels?.total ?: 0),
        "pixelDifferent" to (pixels?.different ?: 0),
        "pixelCenterHex" to (pixels?.centerHex ?: "—"),
        "pixelAverageHex" to (pixels?.averageHex ?: "—"),
        "pixelBackgroundHex" to (pixels?.backgroundHex ?: "—"),
        "pixelError" to pixels?.error,
        "backgroundMode" to backgroundMode,
        "backgroundRequestedMode" to backgroundRequestedMode,
        "backgroundFallbackReason" to backgroundFallbackReason,
        "backgroundReadHex" to backgroundReadHex,
        "backgroundReadAlpha" to backgroundReadAlpha,
        "cameraInputEventsPerSecond" to cameraInputEventsPerSecond,
        "gestureFramesPerSecond" to gestureFramesPerSecond,
    )
}

/** Numero con punto decimal, sin depender del idioma del telefono. */
internal fun formatFloat(value: Float, decimals: Int = 2): String =
    String.format(Locale.US, "%.${decimals}f", value)

/** Vector compacto "(x, y, z)" para el panel. */
internal fun formatVec(values: FloatArray): String =
    "(${formatFloat(values[0])}, ${formatFloat(values[1])}, ${formatFloat(values[2])})"
