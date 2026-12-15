package com.glbvisor.glbvisor.viewer

/**
 * Conversion y validacion de los argumentos que llegan por el MethodChannel.
 *
 * Flutter envia los enteros que no caben en un Int con signo (por ejemplo un
 * color ARGB 0xFFF5F5F7) como java.lang.Long. Leerlos con argument<Int>()
 * lanza ClassCastException. Aqui todo entra como java.lang.Number.
 *
 * Este archivo no usa clases de Android a proposito, para poder probarlo en la
 * JVM con pruebas unitarias normales.
 */
internal object ChannelArgs {
    /** Tamano maximo de textura aceptado; evita pedir texturas imposibles. */
    const val MAX_PIXELS = 16384
    const val MIN_PIXELS = 1

    /** Color ARGB de 32 bits, con signo (Int) o sin signo (Long hasta 0xFFFFFFFF). */
    fun color(value: Any?): Int? {
        val number = value as? Number ?: return null
        if (!isWholeNumber(number)) return null
        val asLong = number.toLong()
        if (asLong < Int.MIN_VALUE.toLong() || asLong > 0xFFFF_FFFFL) return null
        return asLong.toInt()
    }

    /** Tamano en pixeles fisicos; debe ser un entero razonable. */
    fun pixels(value: Any?): Int? {
        val number = value as? Number ?: return null
        if (!isWholeNumber(number)) return null
        val asLong = number.toLong()
        if (asLong < MIN_PIXELS || asLong > MAX_PIXELS) return null
        return asLong.toInt()
    }

    /** A zero-based integer coordinate inside the maximum supported viewport. */
    fun pixelCoordinate(value: Any?): Int? {
        val number = value as? Number ?: return null
        if (!isWholeNumber(number)) return null
        val asLong = number.toLong()
        if (asLong < 0L || asLong >= MAX_PIXELS.toLong()) return null
        return asLong.toInt()
    }

    fun animationIndex(value: Any?): Int? {
        val number = value as? Number ?: return null
        if (!isWholeNumber(number)) return null
        val asLong = number.toLong()
        if (asLong < 0L || asLong > Int.MAX_VALUE.toLong()) return null
        return asLong.toInt()
    }

    fun animationSpeed(value: Any?): Float? {
        val number = value as? Number ?: return null
        return when (number.toDouble()) {
            0.5 -> 0.5f
            1.0 -> 1f
            2.0 -> 2f
            else -> null
        }
    }

    fun flag(value: Any?): Boolean? = value as? Boolean

    /** Finite numeric argument inside an inclusive range. */
    fun decimal(value: Any?, minimum: Double, maximum: Double): Float? {
        val number = value as? Number ?: return null
        val decimal = number.toDouble()
        if (!decimal.isFinite() || decimal < minimum || decimal > maximum) return null
        val result = decimal.toFloat()
        return result.takeIf { it.isFinite() }
    }

    fun text(value: Any?): String? = (value as? String)?.trim()?.takeIf { it.isNotEmpty() }

    /** Descripcion corta del valor recibido, para el mensaje de error. */
    fun describe(value: Any?): String {
        val raw = value?.toString() ?: return "null"
        val short = if (raw.length > 40) raw.take(40) + "..." else raw
        return "${value!!.javaClass.simpleName}($short)"
    }

    private fun isWholeNumber(number: Number): Boolean {
        val asDouble = number.toDouble()
        return asDouble.isFinite() && asDouble == Math.floor(asDouble)
    }
}
