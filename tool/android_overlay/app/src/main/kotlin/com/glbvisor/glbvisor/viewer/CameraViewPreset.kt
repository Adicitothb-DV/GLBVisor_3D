package com.glbvisor.glbvisor.viewer

internal enum class CameraViewPreset(
    val channelId: String,
    val yawDegrees: Float,
    val pitchDegrees: Float,
) {
    FRONT("front", 0f, 0f),
    RIGHT("right", 90f, 0f),
    BACK("back", -180f, 0f),
    LEFT("left", -90f, 0f),
    ABOVE("above", 0f, 89f),
    BELOW("below", 0f, -89f),
    ISOMETRIC(
        "isometric",
        CameraController.DEFAULT_YAW_DEGREES,
        CameraController.DEFAULT_PITCH_DEGREES,
    ),
    ;

    fun next(): CameraViewPreset = entries[(ordinal + 1) % entries.size]

    companion object {
        fun fromChannelId(value: String): CameraViewPreset? =
            entries.firstOrNull { it.channelId == value }
    }
}
