package com.glbvisor.glbvisor.viewer

import java.util.ArrayDeque
import kotlin.math.ceil

internal enum class QualityPreset(val channelValue: String) {
    AUTO("auto"),
    HIGH("high"),
    SAVING("saving");

    companion object {
        fun fromChannelValue(value: String): QualityPreset? =
            entries.firstOrNull { it.channelValue == value }
    }
}

internal data class QualityLevel(
    val scale: Float,
    val msaaEnabled: Boolean,
) {
    companion object {
        val HIGH = QualityLevel(1f, true)
        val BALANCED = QualityLevel(0.82f, false)
        val SAVING = QualityLevel(0.65f, false)
    }
}

internal class AdaptiveQualityPolicy(
    private val windowSize: Int = 120,
    private val minimumFrameMs: Double = 20.0,
    private val maximumFrameMs: Double = 12.0,
) {
    private val frameTimesMs = ArrayDeque<Double>()
    private var levelIndex = 0
    private var samplesSinceDecision = 0
    private var interacting = false
    private var restoreAtNanos = 0L
    private var heavyModel = false

    var preset: QualityPreset = QualityPreset.AUTO
        private set

    val averageFrameTimeMs: Double
        get() = frameTimesMs.averageOrZero()

    val p95FrameTimeMs: Double
        get() = frameTimesMs.percentile95OrZero()

    fun setPreset(value: QualityPreset) {
        preset = value
        samplesSinceDecision = 0
        levelIndex = when (value) {
            QualityPreset.AUTO -> if (heavyModel) 2 else 0
            QualityPreset.HIGH -> 0
            QualityPreset.SAVING -> 2
        }
    }

    fun setHeavyModel(value: Boolean) {
        heavyModel = value
        if (preset == QualityPreset.AUTO) levelIndex = if (value) 2 else 0
    }

    fun resetMeasurements() {
        frameTimesMs.clear()
        samplesSinceDecision = 0
    }

    fun onInteractionStart() {
        interacting = true
        restoreAtNanos = 0L
    }

    fun onInteractionEnd(nowNanos: Long, restoreDelayNanos: Long) {
        interacting = false
        restoreAtNanos = nowNanos + restoreDelayNanos.coerceAtLeast(0L)
    }

    fun addFrameTime(frameTimeMs: Double): QualityLevel? {
        if (!frameTimeMs.isFinite() || frameTimeMs <= 0.0) return null
        frameTimesMs.addLast(frameTimeMs)
        while (frameTimesMs.size > windowSize.coerceAtLeast(1)) frameTimesMs.removeFirst()
        samplesSinceDecision++
        if (preset != QualityPreset.AUTO ||
            frameTimesMs.size < windowSize.coerceAtLeast(1) ||
            samplesSinceDecision < windowSize.coerceAtLeast(1)
        ) {
            return null
        }
        samplesSinceDecision = 0
        val p95 = p95FrameTimeMs
        val oldLevel = levelIndex
        if (p95 > minimumFrameMs) {
            levelIndex = (levelIndex + 1).coerceAtMost(2)
        } else if (p95 < maximumFrameMs) {
            levelIndex = (levelIndex - 1).coerceAtLeast(if (heavyModel) 2 else 0)
        }
        return qualityForLevel(levelIndex).takeIf { oldLevel != levelIndex }
    }

    fun currentLevel(nowNanos: Long): QualityLevel {
        if (interacting || heavyModel || nowNanos < restoreAtNanos) {
            return QualityLevel.SAVING
        }
        if (preset == QualityPreset.HIGH) return QualityLevel.HIGH
        if (preset == QualityPreset.SAVING) return QualityLevel.SAVING
        return qualityForLevel(levelIndex)
    }

    fun currentScale(nowNanos: Long): Float = currentLevel(nowNanos).scale

    private fun qualityForLevel(index: Int): QualityLevel = when (index) {
        0 -> QualityLevel.HIGH
        1 -> QualityLevel.BALANCED
        else -> QualityLevel.SAVING
    }

    private fun ArrayDeque<Double>.averageOrZero(): Double =
        if (isEmpty()) 0.0 else average()

    private fun ArrayDeque<Double>.percentile95OrZero(): Double {
        if (isEmpty()) return 0.0
        val sorted = toList().sorted()
        val index = (ceil(sorted.size * 0.95).toInt() - 1).coerceIn(0, sorted.lastIndex)
        return sorted[index]
    }
}

internal enum class EngineLifetimeState {
    ABSENT,
    FOREGROUND,
    BACKGROUND_GRACE,
}

internal class EngineLifetimeStateMachine {
    @Volatile
    var state: EngineLifetimeState = EngineLifetimeState.ABSENT
        private set

    @Synchronized
    fun onEngineCreated() {
        state = EngineLifetimeState.FOREGROUND
    }

    @Synchronized
    fun onBackground() {
        if (state != EngineLifetimeState.ABSENT) {
            state = EngineLifetimeState.BACKGROUND_GRACE
        }
    }

    @Synchronized
    fun onForeground() {
        if (state != EngineLifetimeState.ABSENT) {
            state = EngineLifetimeState.FOREGROUND
        }
    }

    @Synchronized
    fun onTimeout(): Boolean {
        if (state != EngineLifetimeState.BACKGROUND_GRACE) return false
        state = EngineLifetimeState.ABSENT
        return true
    }

    @Synchronized
    fun onTrimMemory(uiHiddenOrWorse: Boolean): Boolean {
        if (!uiHiddenOrWorse || state == EngineLifetimeState.ABSENT) return false
        state = EngineLifetimeState.ABSENT
        return true
    }

    @Synchronized
    fun onEngineDestroyed() {
        state = EngineLifetimeState.ABSENT
    }
}

internal object HeavyModelThresholds {
    const val FILE_SIZE_BYTES = 150L * 1024L * 1024L
    const val TRIANGLES = 2_000_000L

    fun isHeavy(fileSizeBytes: Long, triangles: Long): Boolean =
        fileSizeBytes > FILE_SIZE_BYTES || triangles > TRIANGLES
}
