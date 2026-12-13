package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Pruebas de la medicion de pixeles: separa "Filament dibujo algo" de
 * "Filament solo pinto el fondo".
 */
class PixelProbeTest {
    private val background = intArrayOf(10, 20, 30)

    @Test
    fun `solo fondo da cero pixeles distintos y centro igual al fondo`() {
        val size = 4
        val bytes = ByteArray(size * size * 4)
        for (index in 0 until size * size) {
            val offset = index * 4
            bytes[offset] = 10
            bytes[offset + 1] = 20
            bytes[offset + 2] = 30
            bytes[offset + 3] = 255.toByte()
        }

        val result = PixelProbe.analyze(bytes, size, size, background)

        assertEquals(16, result.total)
        assertEquals(0, result.different)
        assertEquals("#0A141E", result.centerHex)
        assertEquals("#0A141E", result.averageHex)
        assertEquals("#0A141E", result.backgroundHex)
        assertTrue(result.measured)
        assertNull(result.error)
    }

    @Test
    fun `cuenta solo los pixeles que cambian por encima del umbral`() {
        val size = 2
        val bytes = ByteArray(size * size * 4)
        for (index in 0 until size * size) {
            val offset = index * 4
            bytes[offset] = 10
            bytes[offset + 1] = 20
            bytes[offset + 2] = 30
            bytes[offset + 3] = 255.toByte()
        }
        // Pixel 0: blanco. Pixel 1: casi fondo (diferencia 4, no cuenta).
        bytes[0] = 255.toByte()
        bytes[1] = 255.toByte()
        bytes[2] = 255.toByte()
        bytes[4] = 14
        bytes[5] = 24
        bytes[6] = 34

        val result = PixelProbe.analyze(bytes, size, size, background)

        assertEquals(4, result.total)
        assertEquals(1, result.different)
        assertEquals("#0A141E", result.centerHex)
        assertEquals("#FFFFFF", result.averageHex)
    }

    @Test
    fun `una lectura corta se informa como error`() {
        val result = PixelProbe.analyze(ByteArray(4), 2, 2, background)

        assertFalse(result.measured)
        assertNotNull(result.error)
        assertEquals(0, result.total)
    }
}
