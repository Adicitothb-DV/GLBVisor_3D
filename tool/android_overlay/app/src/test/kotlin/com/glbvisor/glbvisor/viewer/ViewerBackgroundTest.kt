package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class ViewerBackgroundTest {
    @Test
    fun fondoTransparenteLimpiaConAlfaCero() {
        assertEquals(
            listOf(0f, 0f, 0f, 0f),
            ViewerBackground.clearColor(0xFFF5F5F7.toInt(), ViewerBackground.TRANSPARENT).toList(),
        )
    }

    @Test
    fun fondoSolidoCompensaElMapeoAcesParaReproducirSrgbSolicitado() {
        val requested = 0xFFF5F5F7.toInt()
        val clear = ViewerBackground.clearColor(requested, ViewerBackground.SOLID)
        val expected = listOf(0xF5, 0xF5, 0xF7)
        for (index in 0..2) {
            val mapped = aces(clear[index].toDouble())
            val srgb = linearToSrgb(mapped)
            assertTrue(abs(expected[index] - (srgb * 255.0).toInt()) <= 1)
        }
        assertEquals(1f, clear[3], 0f)
    }

    private fun aces(value: Double): Double =
        (value * (2.51 * value + 0.03)) / (value * (2.43 * value + 0.59) + 0.14)

    private fun linearToSrgb(value: Double): Double =
        if (value <= 0.0031308) value * 12.92 else 1.055 * value.pow(1.0 / 2.4) - 0.055

    private fun Double.pow(exponent: Double): Double =
        kotlin.math.exp(kotlin.math.ln(this) * exponent)
}
