package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.sqrt

class CameraControllerTest {
    private fun controller() = CameraController(
        framingDistance = 4f,
        viewportHeight = 1000,
        fovDegrees = 45.0,
    )

    @Test
    fun posePredeterminadaEsIsometricaYLimitaPitchYZoom() {
        val camera = controller()
        assertEquals(35f, camera.pose.yawDegrees, 0f)
        assertEquals(15f, camera.pose.pitchDegrees, 0f)
        assertEquals(4f, camera.pose.distance, 0f)

        camera.onOrbit(0f, 1000f)
        assertEquals(89f, camera.pose.pitchDegrees, 0f)
        camera.onOrbit(0f, -1000f)
        assertEquals(-89f, camera.pose.pitchDegrees, 0f)

        camera.onZoom(0.001f)
        assertEquals(1f, camera.pose.distance, 0f)
        camera.onZoom(1000f)
        assertEquals(16f, camera.pose.distance, 0f)
    }

    @Test
    fun panEscalaConDistanciaFovYAltoDelViewport() {
        val camera = CameraController(5f, 1000, 45.0).apply {
            animateTo(pose.copy(yawDegrees = 0f, pitchDegrees = 0f), 0)
        }
        camera.onPan(100f, 0f)
        val expected =
            (-100.0 * 2.0 * 5.0 * kotlin.math.tan(Math.toRadians(22.5)) / 1000.0).toFloat()
        assertEquals(expected, camera.pose.targetX, 0.0001f)
        assertEquals(0f, camera.pose.targetY, 0f)
        assertEquals(0f, camera.pose.targetZ, 0f)

        camera.onPan(10000f, 10000f)
        val targetRadius = sqrt(
            camera.pose.targetX * camera.pose.targetX +
                camera.pose.targetY * camera.pose.targetY +
                camera.pose.targetZ * camera.pose.targetZ,
        )
        assertTrue(targetRadius <= 1.5f)
    }

    @Test
    fun flingDecaeHastaDetenerseYPuedeCancelarse() {
        val camera = controller()
        val initialYaw = camera.pose.yawDegrees
        camera.fling(900f, 0f)
        assertTrue(camera.isAnimating)
        var frames = 0
        while (camera.update(16_000_000L)) {
            frames++
            assertTrue("el fling debe terminar", frames < 300)
        }
        assertNotEquals(initialYaw, camera.pose.yawDegrees)
        assertFalse(camera.isAnimating)

        camera.fling(900f, 100f)
        camera.cancelFling()
        assertFalse(camera.update(16_000_000L))
    }

    @Test
    fun animateToUsaElCaminoMasCortoDelYaw() {
        val camera = controller().apply {
            animateTo(pose.copy(yawDegrees = 179f), 0)
            animateTo(pose.copy(yawDegrees = -179f), 1_000_000_000L)
        }
        assertTrue(camera.update(500_000_000L))
        assertEquals(180f, kotlin.math.abs(camera.pose.yawDegrees), 1.1f)
        assertFalse(camera.update(500_000_000L))
        assertEquals(-179f, camera.pose.yawDegrees, 0.001f)
    }

    @Test
    fun resetDevuelveLaPoseInicialInmediataOAnimada() {
        val camera = controller()
        camera.onOrbit(200f, 70f)
        camera.onZoom(0.5f)
        camera.onPan(45f, -30f)
        camera.reset(animated = false)
        assertEquals(35f, camera.pose.yawDegrees, 0f)
        assertEquals(15f, camera.pose.pitchDegrees, 0f)
        assertEquals(4f, camera.pose.distance, 0f)
        assertEquals(0f, camera.pose.targetX, 0f)

        camera.onOrbit(200f, 0f)
        camera.reset(animated = true, durationNanos = 100_000_000L)
        assertTrue(camera.update(50_000_000L))
        assertNotEquals(35f, camera.pose.yawDegrees)
        assertFalse(camera.update(50_000_000L))
        assertEquals(35f, camera.pose.yawDegrees, 0f)
    }
}
