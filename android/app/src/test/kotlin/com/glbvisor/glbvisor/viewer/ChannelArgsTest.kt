package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Pruebas de la conversion de argumentos del MethodChannel.
 *
 * Flutter manda los colores ARGB mayores que Int.MAX_VALUE como Long; antes
 * esto lanzaba ClassCastException en el dispositivo.
 */
class ChannelArgsTest {
    @Test
    fun colorAceptaValoresSinSignoDe32Bits() {
        assertEquals(-657929, ChannelArgs.color(0xFFF5F5F7L))
        // 0xFF000000 como Int con signo es negativo, no Int.MIN_VALUE.
        assertEquals(-16777216, ChannelArgs.color(0xFF000000L))
        assertEquals(-1, ChannelArgs.color(0xFFFFFFFFL))
        assertEquals(0x00FF0000, ChannelArgs.color(0x00FF0000L))
    }

    @Test
    fun colorAceptaIntyNegativos() {
        assertEquals(7, ChannelArgs.color(7))
        assertEquals(-1, ChannelArgs.color(-1))
        assertEquals(0xFF1C1C1E.toInt(), ChannelArgs.color(0xFF1C1C1EL))
    }

    @Test
    fun colorRechazaValoresInvalidos() {
        assertNull(ChannelArgs.color(null))
        assertNull(ChannelArgs.color("naranja"))
        assertNull(ChannelArgs.color(4294967296L))
        assertNull(ChannelArgs.color(-2147483649L))
        assertNull(ChannelArgs.color(1.5))
        assertNull(ChannelArgs.color(0.0 / 0.0))
    }

    @Test
    fun pixelsAceptaRangosValidos() {
        assertEquals(1080, ChannelArgs.pixels(1080))
        assertEquals(1, ChannelArgs.pixels(1L))
        assertEquals(16384, ChannelArgs.pixels(16384L))
    }

    @Test
    fun pixelsRechazaValoresInvalidos() {
        assertNull(ChannelArgs.pixels(null))
        assertNull(ChannelArgs.pixels(0))
        assertNull(ChannelArgs.pixels(-5))
        assertNull(ChannelArgs.pixels(16385))
        assertNull(ChannelArgs.pixels(4294307319L))
        assertNull(ChannelArgs.pixels("1080"))
        assertNull(ChannelArgs.pixels(12.5))
    }

    @Test
    fun flagSoloAceptaBooleanos() {
        assertEquals(true, ChannelArgs.flag(true))
        assertEquals(false, ChannelArgs.flag(false))
        assertNull(ChannelArgs.flag("true"))
        assertNull(ChannelArgs.flag(1))
        assertNull(ChannelArgs.flag(null))
    }

    @Test
    fun textRecortaLosEspaciosYRechazaVacios() {
        assertEquals("assets/models/test.glb", ChannelArgs.text("  assets/models/test.glb "))
        assertNull(ChannelArgs.text("   "))
        assertNull(ChannelArgs.text(""))
        assertNull(ChannelArgs.text(12))
        assertNull(ChannelArgs.text(null))
    }

    @Test
    fun describeIncluyeElTipoRecibido() {
        assertTrue(ChannelArgs.describe(0xFFF5F5F7L).startsWith("Long("))
        assertEquals("null", ChannelArgs.describe(null))
        assertTrue(ChannelArgs.describe("x").startsWith("String("))
    }

    @Test
    fun decimalRechazaValoresNoNumericosNoFinitosYFueraDeRango() {
        assertEquals(0.35f, ChannelArgs.decimal(0.35, -1.0, 1.0)!!, 0f)
        assertNull(ChannelArgs.decimal("0.35", -1.0, 1.0))
        assertNull(ChannelArgs.decimal(Double.NaN, -1.0, 1.0))
        assertNull(ChannelArgs.decimal(Double.POSITIVE_INFINITY, -1.0, 1.0))
        assertNull(ChannelArgs.decimal(2.0, -1.0, 1.0))
    }

    @Test
    fun animationIndexRequiresNonNegativeWholeNumber() {
        assertEquals(0, ChannelArgs.animationIndex(0L))
        assertEquals(Int.MAX_VALUE, ChannelArgs.animationIndex(Int.MAX_VALUE.toLong()))
        assertNull(ChannelArgs.animationIndex(-1))
        assertNull(ChannelArgs.animationIndex(1.5))
        assertNull(ChannelArgs.animationIndex("1"))
        assertNull(ChannelArgs.animationIndex(2147483648L))
    }

    @Test
    fun animationSpeedAcceptsOnlySupportedRates() {
        assertEquals(0.5f, ChannelArgs.animationSpeed(0.5), 0f)
        assertEquals(1f, ChannelArgs.animationSpeed(1), 0f)
        assertEquals(2f, ChannelArgs.animationSpeed(2L), 0f)
        assertNull(ChannelArgs.animationSpeed(0.75))
        assertNull(ChannelArgs.animationSpeed(Double.NaN))
        assertNull(ChannelArgs.animationSpeed(1.00000001))
        assertNull(ChannelArgs.animationSpeed("1"))
    }
}
