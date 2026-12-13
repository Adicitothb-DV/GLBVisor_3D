package com.glbvisor.glbvisor.viewer

import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Pruebas puras de la validacion GLB. No usan Android: corren en la JVM.
 */
class GlbValidationTest {
    private fun glb(json: String, version: Int = 2): ByteArray {
        val jsonBytes = json.toByteArray(Charsets.UTF_8)
        val pad = (4 - jsonBytes.size % 4) % 4
        val chunk = jsonBytes + ByteArray(pad) { ' '.code.toByte() }
        val total = 12 + 8 + chunk.size
        val buffer = ByteBuffer.allocate(total).order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(GlbValidation.MAGIC)
        buffer.putInt(version)
        buffer.putInt(total)
        buffer.putInt(chunk.size)
        buffer.putInt(0x4E4F534A)
        buffer.put(chunk)
        return buffer.array()
    }

    private fun check(bytes: ByteArray) =
        GlbValidation.validate(ByteBuffer.wrap(bytes))

    private fun assertInvalid(expectedCode: String, result: GlbValidationResult) {
        assertTrue("se esperaba un error, llego $result", result is GlbValidationResult.Invalid)
        assertEquals(expectedCode, (result as GlbValidationResult.Invalid).code)
        assertTrue(result.message.isNotBlank())
    }

    @Test
    fun unGlbMinimoEsValido() {
        val result = check(glb("""{"asset":{"version":"2.0"},"scenes":[{}]}"""))
        assertTrue("se esperaba valido, llego $result", result is GlbValidationResult.Valid)
    }

    @Test
    fun unArchivoQueNoEsGlbFalla() {
        val bytes = "PK\u0003\u0004 no soy un glb".toByteArray(Charsets.UTF_8)
        assertInvalid(ViewerErrorCodes.NOT_GLB, check(bytes))
    }

    @Test
    fun unGlbVacioFalla() {
        assertInvalid(ViewerErrorCodes.TRUNCATED, check(ByteArray(0)))
    }

    @Test
    fun unaVersionDistintaDeDosFalla() {
        assertInvalid(
            ViewerErrorCodes.UNSUPPORTED_VERSION,
            check(glb("""{"asset":{"version":"2.0"}}""", version = 3)),
        )
    }

    @Test
    fun unArchivoTruncadoFalla() {
        val full = glb("""{"asset":{"version":"2.0"},"scenes":[{}]}""")
        val truncated = full.copyOf(full.size / 2)
        assertInvalid(ViewerErrorCodes.TRUNCATED, check(truncated))
    }

    @Test
    fun unaLongitudInconsistenteFalla() {
        val bytes = glb("""{"asset":{"version":"2.0"}}""")
        // La cabecera dice menos bytes de los que hay.
        ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).putInt(8, bytes.size - 4)
        assertInvalid(ViewerErrorCodes.TRUNCATED, check(bytes))
    }

    @Test
    fun elPrimerChunkTieneQueSerJson() {
        val bytes = glb("""{"asset":{"version":"2.0"}}""")
        ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).putInt(16, 0x004E4942)
        assertInvalid(ViewerErrorCodes.NOT_GLB, check(bytes))
    }

    @Test
    fun unaExtensionRequeridaDesconocidaFalla() {
        val json = """{"asset":{"version":"2.0"},"extensionsRequired":["EXT_inexistente"]}"""
        assertInvalid(ViewerErrorCodes.UNSUPPORTED_EXTENSION, check(glb(json)))
    }

    @Test
    fun dracoNoEstaSoportadoPorqueNoHayDecodificador() {
        val json = """{"asset":{"version":"2.0"},"extensionsRequired":["KHR_draco_mesh_compression"]}"""
        assertInvalid(ViewerErrorCodes.UNSUPPORTED_EXTENSION, check(glb(json)))
    }

    @Test
    fun unaExtensionSoportadaNoFalla() {
        val json = """{"asset":{"version":"2.0"},"extensionsRequired":["KHR_materials_emissive_strength"]}"""
        assertTrue(check(glb(json)) is GlbValidationResult.Valid)
    }

    @Test
    fun unModeloConRecursosExternosFallaConMensajeClaro() {
        val json = """{"asset":{"version":"2.0"},"images":[{"uri":"textura.png"}]}"""
        val result = check(glb(json))
        assertInvalid(ViewerErrorCodes.LOAD_FAILED, result)
        assertTrue((result as GlbValidationResult.Invalid).message.contains("textura.png"))
    }

    @Test
    fun unArchivoDemasiadoGrandeFalla() {
        val size = GlbValidation.MAX_FILE_BYTES + 1
        assertInvalid(ViewerErrorCodes.TOO_LARGE, GlbValidation.tooLarge(size))
    }
}
