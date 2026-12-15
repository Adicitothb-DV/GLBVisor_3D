package com.glbvisor.glbvisor.viewer

import java.util.Locale
import kotlin.math.abs

/**
 * Analiza una lectura de pixeles RGBA8 del frame completo.
 *
 * No usa clases de Android a proposito: se puede probar en la JVM.
 * El color de fondo viene en los mismos bytes lineales que Filament escribe.
 */
internal object PixelProbe {
    /** Diferencia minima por canal para considerar que un pixel se dibujo. */
    private const val CHANNEL_THRESHOLD = 8

    data class Result(
        val total: Int,
        val different: Int,
        val centerHex: String,
        val averageHex: String,
        val backgroundHex: String,
        val error: String? = null,
    ) {
        val measured: Boolean
            get() = error == null && total > 0
    }

    fun analyze(bytes: ByteArray, width: Int, height: Int, background: IntArray): Result {
        val backgroundHex = hex(background[0], background[1], background[2])
        if (width <= 0 || height <= 0) {
            return failure(backgroundHex, "tamano de medicion invalido: ${width}x$height")
        }
        val total = width * height
        if (bytes.size < total * 4) {
            return failure(
                backgroundHex,
                "lectura corta: ${bytes.size} bytes para $total pixeles RGBA",
            )
        }

        var different = 0
        var sumRed = 0L
        var sumGreen = 0L
        var sumBlue = 0L
        for (index in 0 until total) {
            val offset = index * 4
            val red = bytes[offset].toInt() and 0xFF
            val green = bytes[offset + 1].toInt() and 0xFF
            val blue = bytes[offset + 2].toInt() and 0xFF
            if (isDifferent(red, background[0]) ||
                isDifferent(green, background[1]) ||
                isDifferent(blue, background[2])
            ) {
                different++
                sumRed += red
                sumGreen += green
                sumBlue += blue
            }
        }

        val averageHex = if (different == 0) {
            backgroundHex
        } else {
            hex(
                (sumRed / different).toInt(),
                (sumGreen / different).toInt(),
                (sumBlue / different).toInt(),
            )
        }

        val centerOffset = (((height / 2) * width) + (width / 2)) * 4
        val centerHex = hex(
            bytes[centerOffset].toInt() and 0xFF,
            bytes[centerOffset + 1].toInt() and 0xFF,
            bytes[centerOffset + 2].toInt() and 0xFF,
        )

        return Result(
            total = total,
            different = different,
            centerHex = centerHex,
            averageHex = averageHex,
            backgroundHex = backgroundHex,
        )
    }

    fun countDifferentPixelsSampled(
        bytes: ByteArray,
        width: Int,
        height: Int,
        background: IntArray,
    ): Int {
        if (width <= 0 || height <= 0 ||
            bytes.size.toLong() < width.toLong() * height.toLong() * 4L
        ) {
            return 0
        }
        val stepX = maxOf(1, (width + 63) / 64)
        val stepY = maxOf(1, (height + 63) / 64)
        var different = 0
        for (y in 0 until height step stepY) {
            for (x in 0 until width step stepX) {
                val offset = (y * width + x) * 4
                val red = bytes[offset].toInt() and 0xFF
                val green = bytes[offset + 1].toInt() and 0xFF
                val blue = bytes[offset + 2].toInt() and 0xFF
                if (isDifferent(red, background[0]) ||
                    isDifferent(green, background[1]) ||
                    isDifferent(blue, background[2])
                ) {
                    different++
                }
            }
        }
        return different
    }

    private fun failure(backgroundHex: String, message: String) = Result(
        total = 0,
        different = 0,
        centerHex = "—",
        averageHex = "—",
        backgroundHex = backgroundHex,
        error = message,
    )

    private fun isDifferent(value: Int, reference: Int): Boolean =
        abs(value - reference) > CHANNEL_THRESHOLD

    fun hex(red: Int, green: Int, blue: Int): String = String.format(
        Locale.US,
        "#%02X%02X%02X",
        red.coerceIn(0, 255),
        green.coerceIn(0, 255),
        blue.coerceIn(0, 255),
    )
}
