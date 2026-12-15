package com.glbvisor.glbvisor.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LightingPresetTest {
    @Test
    fun studioPresetPreservesExistingLightParameters() {
        assertEquals(
            LightingParameters(
                iblIntensity = 22_000f,
                sunIntensity = 40_000f,
                sunDirectionX = 0.35f,
                sunDirectionY = -0.85f,
                sunDirectionZ = 0.4f,
                environmentRotationDegrees = 0f,
                followsCamera = false,
            ),
            LightingSettings.parametersFor(LightingPreset.STUDIO),
        )
    }

    @Test
    fun frontPresetTracksCameraAndOtherPresetsAreDistinct() {
        assertTrue(LightingSettings.parametersFor(LightingPreset.FRONT).followsCamera)
        assertFalse(LightingSettings.parametersFor(LightingPreset.SOFT).followsCamera)
        assertFalse(LightingSettings.parametersFor(LightingPreset.CONTRAST).followsCamera)
        assertNotNull(LightingPreset.fromChannelId("soft"))
        assertNull(LightingPreset.fromChannelId("unknown"))
        assertTrue(
            LightingSettings.parametersFor(LightingPreset.SOFT) !=
                LightingSettings.parametersFor(LightingPreset.CONTRAST),
        )
    }

    @Test
    fun sliderArgumentsAcceptInclusiveBoundsAndRejectInvalidValues() {
        assertEquals(0.2f, LightingSettings.intensityMultiplier(0.2), 0f)
        assertEquals(2f, LightingSettings.intensityMultiplier(2), 0f)
        assertNull(LightingSettings.intensityMultiplier(0.19))
        assertNull(LightingSettings.intensityMultiplier(Double.NaN))
        assertNull(LightingSettings.intensityMultiplier("1"))

        assertEquals(0f, LightingSettings.environmentRotation(0), 0f)
        assertEquals(360f, LightingSettings.environmentRotation(360), 0f)
        assertNull(LightingSettings.environmentRotation(-0.1))
        assertNull(LightingSettings.environmentRotation(Double.POSITIVE_INFINITY))
    }
}
