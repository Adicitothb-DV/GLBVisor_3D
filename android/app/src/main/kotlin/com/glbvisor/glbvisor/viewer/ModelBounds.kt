package com.glbvisor.glbvisor.viewer

internal data class BoundsPoint(val x: Float, val y: Float, val z: Float)

internal enum class BoundsAxis {
    X,
    Y,
    Z,
}

internal data class BoundsEdge(
    val axis: BoundsAxis,
    val start: BoundsPoint,
    val end: BoundsPoint,
)

internal data class AxisAlignedBounds(
    val min: BoundsPoint,
    val max: BoundsPoint,
) {
    val width: Float
        get() = max.x - min.x

    val height: Float
        get() = max.y - min.y

    val depth: Float
        get() = max.z - min.z

    val center: BoundsPoint
        get() = BoundsPoint(
            (min.x + max.x) * 0.5f,
            (min.y + max.y) * 0.5f,
            (min.z + max.z) * 0.5f,
        )

    val halfExtent: FloatArray
        get() = floatArrayOf(width * 0.5f, height * 0.5f, depth * 0.5f)

    fun corners(): List<BoundsPoint> = listOf(
        BoundsPoint(min.x, min.y, min.z),
        BoundsPoint(min.x, min.y, max.z),
        BoundsPoint(min.x, max.y, min.z),
        BoundsPoint(min.x, max.y, max.z),
        BoundsPoint(max.x, min.y, min.z),
        BoundsPoint(max.x, min.y, max.z),
        BoundsPoint(max.x, max.y, min.z),
        BoundsPoint(max.x, max.y, max.z),
    )

    fun edges(): List<BoundsEdge> {
        val points = corners()
        return listOf(
            BoundsEdge(BoundsAxis.X, points[0], points[4]),
            BoundsEdge(BoundsAxis.X, points[1], points[5]),
            BoundsEdge(BoundsAxis.X, points[2], points[6]),
            BoundsEdge(BoundsAxis.X, points[3], points[7]),
            BoundsEdge(BoundsAxis.Y, points[0], points[2]),
            BoundsEdge(BoundsAxis.Y, points[1], points[3]),
            BoundsEdge(BoundsAxis.Y, points[4], points[6]),
            BoundsEdge(BoundsAxis.Y, points[5], points[7]),
            BoundsEdge(BoundsAxis.Z, points[0], points[1]),
            BoundsEdge(BoundsAxis.Z, points[2], points[3]),
            BoundsEdge(BoundsAxis.Z, points[4], points[5]),
            BoundsEdge(BoundsAxis.Z, points[6], points[7]),
        )
    }

    fun include(other: AxisAlignedBounds): AxisAlignedBounds = AxisAlignedBounds(
        min = BoundsPoint(
            min.x.coerceAtMost(other.min.x),
            min.y.coerceAtMost(other.min.y),
            min.z.coerceAtMost(other.min.z),
        ),
        max = BoundsPoint(
            max.x.coerceAtLeast(other.max.x),
            max.y.coerceAtLeast(other.max.y),
            max.z.coerceAtLeast(other.max.z),
        ),
    )
}

internal object ModelBounds {
    fun transform(
        min: FloatArray,
        max: FloatArray,
        worldTransform: FloatArray,
    ): AxisAlignedBounds? {
        if (min.size < 3 || max.size < 3 || worldTransform.size < 16) return null
        if (min.any { !it.isFinite() } || max.any { !it.isFinite() } ||
            worldTransform.any { !it.isFinite() }
        ) {
            return null
        }
        if ((0..2).any { min[it] > max[it] }) return null

        val points = ArrayList<BoundsPoint>(8)
        for (x in floatArrayOf(min[0], max[0])) {
            for (y in floatArrayOf(min[1], max[1])) {
                for (z in floatArrayOf(min[2], max[2])) {
                    points.add(
                        BoundsPoint(
                            worldTransform[0] * x + worldTransform[4] * y +
                                worldTransform[8] * z + worldTransform[12],
                            worldTransform[1] * x + worldTransform[5] * y +
                                worldTransform[9] * z + worldTransform[13],
                            worldTransform[2] * x + worldTransform[6] * y +
                                worldTransform[10] * z + worldTransform[14],
                        ),
                    )
                }
            }
        }
        if (points.any { !it.x.isFinite() || !it.y.isFinite() || !it.z.isFinite() }) {
            return null
        }
        return fromPoints(points)
    }

    fun union(bounds: Iterable<AxisAlignedBounds>): AxisAlignedBounds? {
        val iterator = bounds.iterator()
        if (!iterator.hasNext()) return null
        var result = iterator.next()
        while (iterator.hasNext()) result = result.include(iterator.next())
        return result
    }

    private fun fromPoints(points: List<BoundsPoint>): AxisAlignedBounds {
        var minX = Float.POSITIVE_INFINITY
        var minY = Float.POSITIVE_INFINITY
        var minZ = Float.POSITIVE_INFINITY
        var maxX = Float.NEGATIVE_INFINITY
        var maxY = Float.NEGATIVE_INFINITY
        var maxZ = Float.NEGATIVE_INFINITY
        for (point in points) {
            minX = minX.coerceAtMost(point.x)
            minY = minY.coerceAtMost(point.y)
            minZ = minZ.coerceAtMost(point.z)
            maxX = maxX.coerceAtLeast(point.x)
            maxY = maxY.coerceAtLeast(point.y)
            maxZ = maxZ.coerceAtLeast(point.z)
        }
        return AxisAlignedBounds(
            min = BoundsPoint(minX, minY, minZ),
            max = BoundsPoint(maxX, maxY, maxZ),
        )
    }
}
