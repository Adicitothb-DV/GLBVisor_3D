package com.glbvisor.glbvisor.viewer

import kotlin.math.atan
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

/**
 * Matematica del auto-encuadre del modelo. No depende de Android para poder
 * probarla en la JVM con los datos reales de un GLB.
 *
 * El modelo se escala y se centra para que su esfera envolvente tenga radio 1
 * en el origen. La camara se coloca a la distancia que deja el modelo completo
 * dentro del frustum, tanto en vertical como en horizontal (pantallas altas).
 */
internal object ViewerFraming {
    /** Margen extra para que el modelo no toque los bordes de la pantalla. */
    const val MARGIN = 1.08f

    /** Radio de la esfera que envuelve la caja. */
    fun radius(halfExtent: FloatArray): Float =
        sqrt(halfExtent[0] * halfExtent[0] + halfExtent[1] * halfExtent[1] +
            halfExtent[2] * halfExtent[2])

    /**
     * Matriz columna-mayor que lleva el centro del modelo al origen y su radio
     * a 1. Devuelve null si la caja no es valida.
     */
    fun modelMatrix(center: FloatArray, halfExtent: FloatArray): FloatArray? {
        val radius = radius(halfExtent)
        if (radius <= 0f || !radius.isFinite()) return null
        val scale = 1f / radius
        return floatArrayOf(
            scale, 0f, 0f, 0f,
            0f, scale, 0f, 0f,
            0f, 0f, scale, 0f,
            -center[0] * scale, -center[1] * scale, -center[2] * scale, 1f,
        )
    }

    /**
     * Distancia de camara para un modelo de radio conocido. Usa el menor de los
     * dos semicampos (vertical y horizontal): en vertical estrecho manda el
     * vertical, en una pantalla alta y estrecha manda el horizontal.
     */
    fun cameraDistance(radius: Float, fovDegrees: Double, aspect: Double): Float {
        val verticalHalf = Math.toRadians(fovDegrees) / 2.0
        val horizontalHalf = atan(tan(verticalHalf) * aspect.coerceIn(0.05, 20.0))
        val half = min(verticalHalf, horizontalHalf)
        return (radius * MARGIN / sin(half)).toFloat()
    }

    /** Plano cercano que no recorta el modelo en la camara actual. */
    fun nearPlane(distance: Float, radius: Float): Float =
        max(0.01f, distance - radius * 1.5f)

    /** Plano lejano con aire de sobra detras del modelo. */
    fun farPlane(distance: Float, radius: Float): Float = distance + radius * 4f

    /** true si el punto cae dentro del frustum. Se usa en las pruebas. */
    fun isInsideFrustum(
        point: FloatArray,
        distance: Float,
        fovDegrees: Double,
        aspect: Double,
        near: Float,
        far: Float,
    ): Boolean {
        val z = distance - point[2]
        if (z < near || z > far) return false
        val tanV = tan(Math.toRadians(fovDegrees) / 2.0)
        val tanH = tanV * aspect
        return kotlin.math.abs(point[0]) <= z * tanH && kotlin.math.abs(point[1]) <= z * tanV
    }
}
