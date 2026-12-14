package com.glbvisor.glbvisor.viewer

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

/** Orbital camera math; deliberately independent of Android and Filament. */
internal class CameraController(
    framingDistance: Float,
    viewportHeight: Int,
    private val fovDegrees: Double,
    private val modelRadius: Float = 1f,
) {
    data class Pose(
        val targetX: Float,
        val targetY: Float,
        val targetZ: Float,
        val yawDegrees: Float,
        val pitchDegrees: Float,
        val distance: Float,
    )

    companion object {
        const val ORBIT_DEGREES_PER_PIXEL = 0.28f
        const val MIN_DISTANCE_FACTOR = 0.25f
        const val MAX_DISTANCE_FACTOR = 4f
        const val MAX_TARGET_RADIUS_FACTOR = 1.5f
        const val FLING_DECAY_PER_SECOND = 4.5f
        const val FLING_STOP_DEGREES_PER_SECOND = 1.75f
        const val DEFAULT_YAW_DEGREES = 35f
        const val DEFAULT_PITCH_DEGREES = 15f

        private const val MIN_PITCH_DEGREES = -89f
        private const val MAX_PITCH_DEGREES = 89f
    }

    private var framingDistance = framingDistance.coerceAtLeast(0.01f)
    private var viewportHeight = viewportHeight.coerceAtLeast(1)
    private var animationStart: Pose? = null
    private var animationEnd: Pose? = null
    private var animationDurationNanos = 0L
    private var animationElapsedNanos = 0L
    private var flingYawVelocity = 0f
    private var flingPitchVelocity = 0f

    var pose: Pose = defaultPose()
        private set

    val isAnimating: Boolean
        get() = animationEnd != null || hasFlingVelocity()

    fun updateFraming(distance: Float, height: Int) {
        val zoomRatio = pose.distance / framingDistance
        framingDistance = distance.coerceAtLeast(0.01f)
        viewportHeight = height.coerceAtLeast(1)
        pose = pose.copy(distance = clampDistance(framingDistance * zoomRatio))
    }

    fun onOrbit(dx: Float, dy: Float) {
        cancelMotion()
        pose = clampPose(
            pose.copy(
                yawDegrees = normalizeYaw(pose.yawDegrees - dx * ORBIT_DEGREES_PER_PIXEL),
                pitchDegrees = pose.pitchDegrees + dy * ORBIT_DEGREES_PER_PIXEL,
            ),
        )
    }

    fun rotateBy(degrees: Float) {
        cancelMotion()
        pose = pose.copy(yawDegrees = normalizeYaw(pose.yawDegrees + degrees))
    }

    fun onPan(dx: Float, dy: Float) {
        cancelMotion()
        val pitch = radians(pose.pitchDegrees)
        val yaw = radians(pose.yawDegrees)
        val worldUnitsPerPixel =
            2.0 * pose.distance * tan(Math.toRadians(fovDegrees) / 2.0) / viewportHeight
        val rightX = cos(yaw)
        val rightZ = -sin(yaw)
        val upX = -sin(yaw) * sin(pitch)
        val upY = cos(pitch)
        val upZ = -cos(yaw) * sin(pitch)
        pose = clampPose(
            pose.copy(
                targetX = (pose.targetX - dx * worldUnitsPerPixel * rightX +
                    dy * worldUnitsPerPixel * upX).toFloat(),
                targetY = (pose.targetY + dy * worldUnitsPerPixel * upY).toFloat(),
                targetZ = (pose.targetZ - dx * worldUnitsPerPixel * rightZ +
                    dy * worldUnitsPerPixel * upZ).toFloat(),
            ),
        )
    }

    /**
     * A zoom factor above 1 zooms in (distance /= factor); below 1 zooms out.
     * If supplied, focal coordinates are physical pixels relative to the viewport.
     */
    fun onZoom(
        factor: Float,
        focalX: Float? = null,
        focalY: Float? = null,
        viewportWidth: Int = 1,
        viewportHeight: Int = 1,
    ) {
        if (!factor.isFinite() || factor <= 0f) return
        cancelMotion()
        val oldDistance = pose.distance
        val newDistance = clampDistance(oldDistance / factor)
        val focusX = focalX
        val focusY = focalY
        if (focusX == null || focusY == null) {
            pose = pose.copy(distance = newDistance)
            return
        }

        val width = viewportWidth.coerceAtLeast(1)
        val height = viewportHeight.coerceAtLeast(1)
        val ndcX = 2.0 * focusX.toDouble() / width - 1.0
        val ndcY = 1.0 - 2.0 * focusY.toDouble() / height
        val distanceDelta = (oldDistance - newDistance).toDouble()
        val halfFovTangent = tan(Math.toRadians(fovDegrees) / 2.0)
        val horizontalOffset =
            ndcX * distanceDelta * halfFovTangent * width.toDouble() / height
        val verticalOffset = ndcY * distanceDelta * halfFovTangent
        val yaw = radians(pose.yawDegrees)
        val pitch = radians(pose.pitchDegrees)
        val rightX = cos(yaw)
        val rightZ = -sin(yaw)
        val upX = -sin(yaw) * sin(pitch)
        val upY = cos(pitch)
        val upZ = -cos(yaw) * sin(pitch)
        pose = clampPose(
            pose.copy(
                targetX = (
                    pose.targetX + horizontalOffset * rightX + verticalOffset * upX
                ).toFloat(),
                targetY = (pose.targetY + verticalOffset * upY).toFloat(),
                targetZ = (
                    pose.targetZ + horizontalOffset * rightZ + verticalOffset * upZ
                ).toFloat(),
                distance = newDistance,
            ),
        )
    }

    /** Input velocities are in physical pixels per second. */
    fun fling(vx: Float, vy: Float) {
        animationStart = null
        animationEnd = null
        flingYawVelocity = -vx * ORBIT_DEGREES_PER_PIXEL
        flingPitchVelocity = vy * ORBIT_DEGREES_PER_PIXEL
        if (!hasFlingVelocity()) cancelFling()
    }

    fun cancelFling() {
        flingYawVelocity = 0f
        flingPitchVelocity = 0f
    }

    fun cancelMotion() {
        cancelFling()
        animationStart = null
        animationEnd = null
    }

    fun animateTo(target: Pose, durationNanos: Long) {
        cancelFling()
        val bounded = clampPose(target)
        if (durationNanos <= 0L) {
            pose = bounded
            animationStart = null
            animationEnd = null
            return
        }
        animationStart = pose
        animationEnd = bounded.copy(
            yawDegrees = pose.yawDegrees + shortestYawDelta(pose.yawDegrees, bounded.yawDegrees),
        )
        animationDurationNanos = durationNanos
        animationElapsedNanos = 0L
    }

    fun animateTo(preset: CameraViewPreset, durationNanos: Long) {
        animateTo(
            pose.copy(
                yawDegrees = preset.yawDegrees,
                pitchDegrees = preset.pitchDegrees,
            ),
            durationNanos,
        )
    }

    fun reset(animated: Boolean, durationNanos: Long = 320_000_000L) {
        val initial = defaultPose()
        if (animated) animateTo(initial, durationNanos) else animateTo(initial, 0L)
    }

    /** Advances inertia or interpolation by the elapsed render-frame time. */
    fun update(dtNanos: Long): Boolean {
        if (dtNanos <= 0L) return isAnimating

        val end = animationEnd
        val start = animationStart
        if (end != null && start != null) {
            animationElapsedNanos =
                (animationElapsedNanos + dtNanos).coerceAtMost(animationDurationNanos)
            val t = animationElapsedNanos.toDouble() / animationDurationNanos
            val eased = easeInOutCubic(t).toFloat()
            val yawDelta = shortestYawDelta(start.yawDegrees, end.yawDegrees)
            pose = clampPose(
                Pose(
                    lerp(start.targetX, end.targetX, eased),
                    lerp(start.targetY, end.targetY, eased),
                    lerp(start.targetZ, end.targetZ, eased),
                    normalizeYaw(start.yawDegrees + yawDelta * eased),
                    lerp(start.pitchDegrees, end.pitchDegrees, eased),
                    lerp(start.distance, end.distance, eased),
                ),
            )
            if (animationElapsedNanos >= animationDurationNanos) {
                pose = clampPose(end.copy(yawDegrees = normalizeYaw(end.yawDegrees)))
                animationStart = null
                animationEnd = null
            }
            return isAnimating
        }

        if (!hasFlingVelocity()) return false
        val seconds = (dtNanos / 1_000_000_000.0).coerceAtMost(0.1)
        val decay = exp(-FLING_DECAY_PER_SECOND * seconds).toFloat()
        val yawStep = flingYawVelocity * (1f - decay) / FLING_DECAY_PER_SECOND
        val pitchStep = flingPitchVelocity * (1f - decay) / FLING_DECAY_PER_SECOND
        val previousPitch = pose.pitchDegrees
        pose = clampPose(
            pose.copy(
                yawDegrees = normalizeYaw(pose.yawDegrees + yawStep),
                pitchDegrees = pose.pitchDegrees + pitchStep,
            ),
        )
        flingYawVelocity *= decay
        flingPitchVelocity = if (pose.pitchDegrees == previousPitch &&
            (previousPitch == MIN_PITCH_DEGREES || previousPitch == MAX_PITCH_DEGREES)
        ) {
            0f
        } else {
            flingPitchVelocity * decay
        }
        if (!hasFlingVelocity()) cancelFling()
        return isAnimating
    }

    private fun defaultPose() = Pose(
        targetX = 0f,
        targetY = 0f,
        targetZ = 0f,
        yawDegrees = DEFAULT_YAW_DEGREES,
        pitchDegrees = DEFAULT_PITCH_DEGREES,
        distance = framingDistance,
    )

    private fun clampPose(value: Pose): Pose {
        val maxTarget = modelRadius * MAX_TARGET_RADIUS_FACTOR
        val targetLength = sqrt(
            value.targetX * value.targetX +
                value.targetY * value.targetY +
                value.targetZ * value.targetZ,
        )
        val targetScale = if (targetLength > maxTarget) maxTarget / targetLength else 1f
        return Pose(
            value.targetX * targetScale,
            value.targetY * targetScale,
            value.targetZ * targetScale,
            normalizeYaw(value.yawDegrees),
            value.pitchDegrees.coerceIn(MIN_PITCH_DEGREES, MAX_PITCH_DEGREES),
            clampDistance(value.distance),
        )
    }

    private fun clampDistance(value: Float): Float =
        value.coerceIn(
            framingDistance * MIN_DISTANCE_FACTOR,
            framingDistance * MAX_DISTANCE_FACTOR,
        )

    private fun hasFlingVelocity(): Boolean =
        hypot(flingYawVelocity, flingPitchVelocity) >= FLING_STOP_DEGREES_PER_SECOND

    private fun shortestYawDelta(from: Float, to: Float): Float =
        ((to - from + 540f) % 360f) - 180f

    private fun normalizeYaw(yaw: Float): Float = ((yaw + 180f) % 360f + 360f) % 360f - 180f

    private fun radians(degrees: Float): Double = degrees * PI / 180.0

    private fun easeInOutCubic(t: Double): Double =
        if (t < 0.5) 4.0 * t * t * t else 1.0 - (-2.0 * t + 2.0).pow3() / 2.0

    private fun lerp(from: Float, to: Float, amount: Float): Float =
        from + (to - from) * amount

    private fun Double.pow3(): Double = this * this * this
}
