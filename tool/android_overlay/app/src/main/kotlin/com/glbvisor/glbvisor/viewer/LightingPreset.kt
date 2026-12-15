package com.glbvisor.glbvisor.viewer

internal enum class LightingPreset(val channelId: String) {
    STUDIO("studio"),
    SOFT("soft"),
    CONTRAST("contrast"),
    FRONT("front");

    companion object {
        fun fromChannelId(value: String): LightingPreset? =
            entries.firstOrNull { it.channelId == value }
    }
}

internal data class LightingParameters(
    val iblIntensity: Float,
    val sunIntensity: Float,
    val sunDirectionX: Float,
    val sunDirectionY: Float,
    val sunDirectionZ: Float,
    val environmentRotationDegrees: Float,
    val followsCamera: Boolean,
)

internal object LightingSettings {
    const val MIN_INTENSITY_MULTIPLIER = 0.2
    const val MAX_INTENSITY_MULTIPLIER = 2.0
    const val MIN_ENVIRONMENT_ROTATION = 0.0
    const val MAX_ENVIRONMENT_ROTATION = 360.0

    private val parameters = mapOf(
        LightingPreset.STUDIO to LightingParameters(
            iblIntensity = 22_000f,
            sunIntensity = 40_000f,
            sunDirectionX = 0.35f,
            sunDirectionY = -0.85f,
            sunDirectionZ = 0.4f,
            environmentRotationDegrees = 0f,
            followsCamera = false,
        ),
        LightingPreset.SOFT to LightingParameters(
            iblIntensity = 30_000f,
            sunIntensity = 18_000f,
            sunDirectionX = 0.15f,
            sunDirectionY = -0.95f,
            sunDirectionZ = 0.25f,
            environmentRotationDegrees = 60f,
            followsCamera = false,
        ),
        LightingPreset.CONTRAST to LightingParameters(
            iblIntensity = 14_000f,
            sunIntensity = 65_000f,
            sunDirectionX = -0.55f,
            sunDirectionY = -0.55f,
            sunDirectionZ = 0.65f,
            environmentRotationDegrees = 225f,
            followsCamera = false,
        ),
        LightingPreset.FRONT to LightingParameters(
            iblIntensity = 22_000f,
            sunIntensity = 40_000f,
            sunDirectionX = 0f,
            sunDirectionY = 0f,
            sunDirectionZ = -1f,
            environmentRotationDegrees = 0f,
            followsCamera = true,
        ),
    )

    fun parametersFor(preset: LightingPreset): LightingParameters =
        parameters.getValue(preset)

    fun intensityMultiplier(value: Any?): Float? =
        ChannelArgs.decimal(
            value,
            MIN_INTENSITY_MULTIPLIER,
            MAX_INTENSITY_MULTIPLIER,
        )

    fun environmentRotation(value: Any?): Float? =
        ChannelArgs.decimal(
            value,
            MIN_ENVIRONMENT_ROTATION,
            MAX_ENVIRONMENT_ROTATION,
        )
}
