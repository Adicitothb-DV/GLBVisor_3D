package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.sqrt

/**
 * Prueba sin dispositivo de la matematica de encuadre, con la caja real del
 * GLB de prueba (assets/models/test.glb): nodo raiz con escala 0.01 y
 * posiciones entre -69.3 y 96.2 en el eje X.
 */
class ViewerFramingTest {
    // Caja en el espacio del nodo raiz del asset (accessors * 0.01).
    private val center = floatArrayOf(0.134407f, 0.869497f, -0.037015f)
    private val half = floatArrayOf(0.827392f, 0.770203f, 0.576267f)

    private fun corners(): List<FloatArray> {
        val matrix = ViewerFraming.modelMatrix(center, half)
        assertNotNull(matrix)
        val scale = matrix!![0]
        val out = ArrayList<FloatArray>(8)
        for (sx in floatArrayOf(-1f, 1f)) {
            for (sy in floatArrayOf(-1f, 1f)) {
                for (sz in floatArrayOf(-1f, 1f)) {
                    out.add(
                        floatArrayOf(
                            (center[0] + sx * half[0]) * scale + matrix[12],
                            (center[1] + sy * half[1]) * scale + matrix[13],
                            (center[2] + sz * half[2]) * scale + matrix[14],
                        ),
                    )
                }
            }
        }
        return out
    }

    @Test
    fun elModeloQuedaCentradoYConRadioUno() {
        for (corner in corners()) {
            val radius = sqrt(corner[0] * corner[0] + corner[1] * corner[1] + corner[2] * corner[2])
            assertTrue("radio $radius", radius <= 1.001f)
            assertTrue("radio $radius", radius >= 0.999f)
        }
    }

    @Test
    fun laCamaraVeElModeloCompletoEnPantallaAlta() {
        val aspect = 1220.0 / 2400.0
        val distance = ViewerFraming.cameraDistance(1f, 45.0, aspect)
        val near = ViewerFraming.nearPlane(distance, 1f)
        val far = ViewerFraming.farPlane(distance, 1f)
        assertTrue(distance > 3.2f)
        for (corner in corners()) {
            assertTrue(
                "esquina fuera del frustum: ${formatVec(corner)}",
                ViewerFraming.isInsideFrustum(corner, distance, 45.0, aspect, near, far),
            )
        }
    }

    @Test
    fun laCamaraVeElModeloCompletoEnHorizontal() {
        val aspect = 2400.0 / 1220.0
        val distance = ViewerFraming.cameraDistance(1f, 45.0, aspect)
        val near = ViewerFraming.nearPlane(distance, 1f)
        val far = ViewerFraming.farPlane(distance, 1f)
        for (corner in corners()) {
            assertTrue(ViewerFraming.isInsideFrustum(corner, distance, 45.0, aspect, near, far))
        }
    }

    @Test
    fun unaCajaVaciaNoProduceMatriz() {
        assertNull(ViewerFraming.modelMatrix(floatArrayOf(0f, 0f, 0f), floatArrayOf(0f, 0f, 0f)))
        assertNull(ViewerFraming.modelMatrix(floatArrayOf(0f, 0f, 0f), floatArrayOf(0f, Float.NaN, 0f)))
    }

    @Test
    fun laProyeccionNoRecortaElModelo() {
        val aspect = 1220.0 / 2400.0
        val distance = ViewerFraming.cameraDistance(1f, 45.0, aspect)
        val near = ViewerFraming.nearPlane(distance, 1f)
        val far = ViewerFraming.farPlane(distance, 1f)
        // El punto mas cercano a la camara esta a distance - 1.
        assertEquals(distance - 1f, near + 0.5f, 0.01f)
        assertTrue(far > distance + 1f)
    }
}
