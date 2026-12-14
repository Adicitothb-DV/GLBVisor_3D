package com.glbvisor.glbvisor.viewer

import kotlin.math.sqrt
import kotlin.math.pow

/** Color conversion for matching the opaque fallback to Flutter's sRGB canvas. */
internal object ViewerBackground {
    const val TRANSPARENT = "transparent"
    const val SOLID = "solid"

    fun clearColor(argb: Int, mode: String): FloatArray {
        if (mode == TRANSPARENT) return floatArrayOf(0f, 0f, 0f, 0f)
        return floatArrayOf(
            inverseAces(srgbToLinear(((argb shr 16) and 0xFF) / 255.0)).toFloat(),
            inverseAces(srgbToLinear(((argb shr 8) and 0xFF) / 255.0)).toFloat(),
            inverseAces(srgbToLinear((argb and 0xFF) / 255.0)).toFloat(),
            1f,
        )
    }

    private fun srgbToLinear(value: Double): Double =
        if (value <= 0.04045) value / 12.92 else ((value + 0.055) / 1.055).pow(2.4)

    private fun inverseAces(value: Double): Double {
        if (value <= 0.0) return 0.0
        val a = 2.51 - 2.43 * value
        val b = 0.03 - 0.59 * value
        val discriminant = b * b + 4.0 * a * value * 0.14
        return ((-b + sqrt(discriminant)) / (2.0 * a)).coerceAtLeast(0.0)
    }
}
