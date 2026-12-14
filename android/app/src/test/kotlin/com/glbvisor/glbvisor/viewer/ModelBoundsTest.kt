package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ModelBoundsTest {
    @Test
    fun transformaEsquinasConEscalaRotacionYTraslacion() {
        val transformed = ModelBounds.transform(
            min = floatArrayOf(-1f, -2f, -1f),
            max = floatArrayOf(1f, 2f, 1f),
            worldTransform = floatArrayOf(
                0f, 2f, 0f, 0f,
                -1f, 0f, 0f, 0f,
                0f, 0f, 1f, 0f,
                3f, 4f, 0f, 1f,
            ),
        )

        assertNotNull(transformed)
        assertEquals(1f, transformed!!.min.x, 0.0001f)
        assertEquals(2f, transformed.min.y, 0.0001f)
        assertEquals(-1f, transformed.min.z, 0.0001f)
        assertEquals(5f, transformed.max.x, 0.0001f)
        assertEquals(6f, transformed.max.y, 0.0001f)
        assertEquals(1f, transformed.max.z, 0.0001f)
        assertEquals(4f, transformed.width, 0.0001f)
        assertEquals(4f, transformed.height, 0.0001f)
        assertEquals(2f, transformed.depth, 0.0001f)
    }

    @Test
    fun combinaBoundsDeNodosConTransformacionesDistintas() {
        val first = ModelBounds.transform(
            min = floatArrayOf(0f, 0f, 0f),
            max = floatArrayOf(1f, 1f, 1f),
            worldTransform = translation(-2f, 0f, 0f),
        )
        val second = ModelBounds.transform(
            min = floatArrayOf(0f, -1f, 0f),
            max = floatArrayOf(1f, 0f, 1f),
            worldTransform = translation(4f, 2f, 1f),
        )

        val combined = ModelBounds.union(listOfNotNull(first, second))

        assertNotNull(combined)
        assertEquals(-2f, combined!!.min.x, 0.0001f)
        assertEquals(0f, combined.min.y, 0.0001f)
        assertEquals(0f, combined.min.z, 0.0001f)
        assertEquals(5f, combined.max.x, 0.0001f)
        assertEquals(3f, combined.max.y, 0.0001f)
        assertEquals(2f, combined.max.z, 0.0001f)
    }

    @Test
    fun cajaProduceOchoEsquinasYDoceAristasColoreablesPorEje() {
        val bounds = AxisAlignedBounds(
            min = BoundsPoint(-1f, -2f, -3f),
            max = BoundsPoint(1f, 2f, 3f),
        )

        assertEquals(8, bounds.corners().size)
        assertEquals(12, bounds.edges().size)
        assertEquals(4, bounds.edges().count { it.axis == BoundsAxis.X })
        assertEquals(4, bounds.edges().count { it.axis == BoundsAxis.Y })
        assertEquals(4, bounds.edges().count { it.axis == BoundsAxis.Z })
    }

    @Test
    fun ignoraBoundsConTransformacionInvalidaOVacia() {
        assertNull(
            ModelBounds.transform(
                min = floatArrayOf(0f, 0f, 0f),
                max = floatArrayOf(1f, 1f, 1f),
                worldTransform = FloatArray(15),
            ),
        )
        assertNull(ModelBounds.union(emptyList()))
        assertTrue(
            ModelBounds.transform(
                min = floatArrayOf(0f, 0f, 0f),
                max = floatArrayOf(1f, 1f, 1f),
                worldTransform = translation(Float.NaN, 0f, 0f),
            ) == null,
        )
    }

    private fun translation(x: Float, y: Float, z: Float) = floatArrayOf(
        1f, 0f, 0f, 0f,
        0f, 1f, 0f, 0f,
        0f, 0f, 1f, 0f,
        x, y, z, 1f,
    )
}
