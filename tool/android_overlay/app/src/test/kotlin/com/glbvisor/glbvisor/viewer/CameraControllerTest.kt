package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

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
        assertEquals(16f, camera.pose.distance, 0f)
        camera.onZoom(1000f)
        assertEquals(1f, camera.pose.distance, 0f)
    }

    @Test
    fun abrirLosDedosAcercaYPellizcarAleja() {
        val camera = controller()

        camera.onZoom(1.2f)
        assertEquals(4f / 1.2f, camera.pose.distance, 0.0001f)

        camera.onZoom(0.8f)
        assertEquals((4f / 1.2f) / 0.8f, camera.pose.distance, 0.0001f)
    }

    @Test
    fun unaOrbitaDeCienPixelesGiraVeintiochoGrados() {
        val camera = controller()

        camera.onOrbit(100f, 0f)

        assertEquals(7f, camera.pose.yawDegrees, 0.0001f)
    }

    @Test
    fun elPuntoDelMundoBajoElFocoNoSeDesplazaAlHacerZoom() {
        val width = 1_600
        val height = 900
        val focalX = 1_100f
        val focalY = 280f
        val camera = CameraController(4f, height, 45.0).apply {
            animateTo(pose.copy(yawDegrees = 35f, pitchDegrees = 15f), 0)
        }
        val pointBefore = worldPointUnderFocus(
            camera.pose,
            focalX,
            focalY,
            width,
            height,
        )

        camera.onZoom(1.2f, focalX, focalY, width, height)

        val pointAfter = worldPointUnderFocus(
            camera.pose,
            focalX,
            focalY,
            width,
            height,
        )
        for (axis in pointBefore.indices) {
            assertEquals(pointBefore[axis], pointAfter[axis], 0.00001)
        }
    }

    @Test
    fun zoomFocalRespetaLimitesDeDistanciaYPan() {
        val camera = controller()

        camera.onZoom(0.001f, 4_000f, -2_000f, 1_000, 1_000)
        assertEquals(16f, camera.pose.distance, 0f)
        assertTargetWithinLimit(camera)

        camera.onZoom(1_000f, -3_000f, 5_000f, 1_000, 1_000)
        assertEquals(1f, camera.pose.distance, 0f)
        assertTargetWithinLimit(camera)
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
    fun cadaVistaConservaTargetYDistanciaYUsaSuPoseCardinal() {
        val camera = controller().apply {
            animateTo(
                pose.copy(
                    targetX = 0.2f,
                    targetY = -0.1f,
                    targetZ = 0.3f,
                    distance = 3f,
                ),
                0,
            )
        }
        val expected = listOf(
            CameraViewPreset.FRONT to (0f to 0f),
            CameraViewPreset.RIGHT to (90f to 0f),
            CameraViewPreset.BACK to (-180f to 0f),
            CameraViewPreset.LEFT to (-90f to 0f),
            CameraViewPreset.ABOVE to (0f to 89f),
            CameraViewPreset.BELOW to (0f to -89f),
            CameraViewPreset.ISOMETRIC to (35f to 15f),
        )

        for ((preset, angles) in expected) {
            camera.animateTo(preset, 0)
            assertEquals(angles.first, camera.pose.yawDegrees, 0f)
            assertEquals(angles.second, camera.pose.pitchDegrees, 0f)
            assertEquals(0.2f, camera.pose.targetX, 0f)
            assertEquals(-0.1f, camera.pose.targetY, 0f)
            assertEquals(0.3f, camera.pose.targetZ, 0f)
            assertEquals(3f, camera.pose.distance, 0f)
        }
    }

    @Test
    fun cicloDeVistasRespetaElOrdenSolicitado() {
        val sequence = generateSequence(CameraViewPreset.FRONT) { it.next() }
            .take(CameraViewPreset.entries.size + 1)
            .toList()

        assertEquals(
            listOf(
                CameraViewPreset.FRONT,
                CameraViewPreset.RIGHT,
                CameraViewPreset.BACK,
                CameraViewPreset.LEFT,
                CameraViewPreset.ABOVE,
                CameraViewPreset.BELOW,
                CameraViewPreset.ISOMETRIC,
                CameraViewPreset.FRONT,
            ),
            sequence,
        )
        assertEquals(
            "front",
            CameraViewPreset.fromChannelId("front")?.channelId,
        )
        assertEquals(null, CameraViewPreset.fromChannelId("unknown"))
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

    private fun worldPointUnderFocus(
        pose: CameraController.Pose,
        focalX: Float,
        focalY: Float,
        width: Int,
        height: Int,
    ): DoubleArray {
        val yaw = Math.toRadians(pose.yawDegrees.toDouble())
        val pitch = Math.toRadians(pose.pitchDegrees.toDouble())
        val ndcX = 2.0 * focalX / width - 1.0
        val ndcY = 1.0 - 2.0 * focalY / height
        val halfFovTangent = tan(Math.toRadians(45.0) / 2.0)
        val horizontal = ndcX * pose.distance * halfFovTangent * width / height
        val vertical = ndcY * pose.distance * halfFovTangent
        val rightX = cos(yaw)
        val rightZ = -sin(yaw)
        val upX = -sin(yaw) * sin(pitch)
        val upY = cos(pitch)
        val upZ = -cos(yaw) * sin(pitch)
        return doubleArrayOf(
            pose.targetX + horizontal * rightX + vertical * upX,
            pose.targetY + vertical * upY,
            pose.targetZ + horizontal * rightZ + vertical * upZ,
        )
    }

    private fun assertTargetWithinLimit(camera: CameraController) {
        val targetLength = sqrt(
            camera.pose.targetX * camera.pose.targetX +
                camera.pose.targetY * camera.pose.targetY +
                camera.pose.targetZ * camera.pose.targetZ,
        )
        assertTrue(targetLength <= CameraController.MAX_TARGET_RADIUS_FACTOR)
    }
}
