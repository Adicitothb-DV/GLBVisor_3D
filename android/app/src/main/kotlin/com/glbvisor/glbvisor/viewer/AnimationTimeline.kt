package com.glbvisor.glbvisor.viewer

/**
 * Pure playback state shared by the Filament renderer and JVM tests.
 * Times are seconds, matching gltfio Animator.
 */
internal class AnimationTimeline {
    var durationSeconds: Float = 0f
        private set
    var timeSeconds: Float = 0f
        private set
    var speed: Float = 1f
        private set
    var loop: Boolean = false
        private set
    var isPlaying: Boolean = false
        private set

    fun reset() {
        durationSeconds = 0f
        timeSeconds = 0f
        speed = 1f
        loop = false
        isPlaying = false
    }

    fun selectDuration(duration: Float) {
        require(duration.isFinite() && duration >= 0f) {
            "Animation duration must be finite and non-negative."
        }
        durationSeconds = duration
        timeSeconds = 0f
        isPlaying = false
    }

    fun play(): Boolean {
        if (durationSeconds <= 0f) return false
        if (!loop && timeSeconds >= durationSeconds) timeSeconds = 0f
        isPlaying = true
        return true
    }

    fun pause() {
        isPlaying = false
    }

    fun seek(time: Float): Float {
        require(time.isFinite()) { "Animation time must be finite." }
        timeSeconds = time.coerceIn(0f, durationSeconds)
        if (!loop && timeSeconds >= durationSeconds) isPlaying = false
        return timeSeconds
    }

    fun setSpeed(value: Float) {
        require(value == 0.5f || value == 1f || value == 2f) {
            "Animation speed must be 0.5, 1, or 2."
        }
        speed = value
    }

    fun setLoop(enabled: Boolean) {
        loop = enabled
    }

    fun advance(deltaSeconds: Float): Boolean {
        if (!isPlaying || !deltaSeconds.isFinite() || deltaSeconds <= 0f) {
            return false
        }
        val duration = durationSeconds.toDouble()
        if (duration <= 0.0) {
            isPlaying = false
            return false
        }

        val previous = timeSeconds
        val next = timeSeconds.toDouble() + deltaSeconds.toDouble() * speed
        if (loop) {
            timeSeconds = (next % duration).toFloat()
        } else if (next >= duration) {
            timeSeconds = durationSeconds
            isPlaying = false
        } else {
            timeSeconds = next.toFloat()
        }
        return previous != timeSeconds
    }
}
