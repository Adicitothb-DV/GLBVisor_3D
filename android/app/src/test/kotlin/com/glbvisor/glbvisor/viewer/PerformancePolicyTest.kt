package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PerformancePolicyTest {
    @Test
    fun autoDegradaYRecuperaConVentanaCompletaDeFrames() {
        val policy = AdaptiveQualityPolicy(windowSize = 4)
        repeat(3) { assertNull(policy.addFrameTime(24.0)) }
        assertEquals(QualityLevel.BALANCED, policy.addFrameTime(24.0))
        repeat(4) { policy.addFrameTime(10.0) }
        assertEquals(QualityLevel.HIGH, policy.currentLevel(0L))
    }

    @Test
    fun autoCambiaSoloUnEscalonPorVentanaDeMedicion() {
        val policy = AdaptiveQualityPolicy(windowSize = 4)
        repeat(4) { policy.addFrameTime(24.0) }
        assertEquals(QualityLevel.BALANCED, policy.currentLevel(0L))
        repeat(3) { assertNull(policy.addFrameTime(24.0)) }
        assertEquals(QualityLevel.BALANCED, policy.currentLevel(0L))
        assertEquals(QualityLevel.SAVING, policy.addFrameTime(24.0))
    }

    @Test
    fun gestoFuerzaAhorroYRespetaElRetardoDeRestauracion() {
        val policy = AdaptiveQualityPolicy(windowSize = 2)
        policy.onInteractionStart()
        assertEquals(QualityLevel.SAVING, policy.currentLevel(0L))
        policy.onInteractionEnd(nowNanos = 1_000L, restoreDelayNanos = 200L)
        assertEquals(QualityLevel.SAVING, policy.currentLevel(1_199L))
        assertEquals(QualityLevel.HIGH, policy.currentLevel(1_200L))
    }

    @Test
    fun heavyModelEmpiezaEnAhorroYNoEscalaArribaEnAuto() {
        val policy = AdaptiveQualityPolicy(windowSize = 2)
        policy.setHeavyModel(true)
        assertEquals(QualityLevel.SAVING, policy.currentLevel(0L))
        repeat(2) { policy.addFrameTime(8.0) }
        assertEquals(QualityLevel.SAVING, policy.currentLevel(0L))
    }

    @Test
    fun modeloPesadoPriorizaAhorroAunquePresetSeaAlta() {
        val policy = AdaptiveQualityPolicy()
        policy.setPreset(QualityPreset.HIGH)
        policy.setHeavyModel(true)
        assertEquals(QualityLevel.SAVING, policy.currentLevel(0L))
    }

    @Test
    fun estadosDelEngineCancelanTimeoutAlVolverYTrimanDeInmediato() {
        val machine = EngineLifetimeStateMachine()
        machine.onEngineCreated()
        machine.onBackground()
        machine.onForeground()
        assertFalse(machine.onTimeout())
        machine.onBackground()
        assertTrue(machine.onTimeout())
        assertEquals(EngineLifetimeState.ABSENT, machine.state)

        machine.onEngineCreated()
        assertFalse(machine.onTrimMemory(uiHiddenOrWorse = false))
        assertTrue(machine.onTrimMemory(uiHiddenOrWorse = true))
    }

    @Test
    fun thresholdsHeavyModelUsanTamanoOConteoDeTriangulos() {
        assertFalse(HeavyModelThresholds.isHeavy(HeavyModelThresholds.FILE_SIZE_BYTES, 0L))
        assertTrue(HeavyModelThresholds.isHeavy(HeavyModelThresholds.FILE_SIZE_BYTES + 1L, 0L))
        assertTrue(HeavyModelThresholds.isHeavy(0L, HeavyModelThresholds.TRIANGLES + 1L))
    }
}
