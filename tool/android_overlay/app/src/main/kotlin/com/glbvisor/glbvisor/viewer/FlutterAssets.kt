package com.glbvisor.glbvisor.viewer

import android.content.Context
import android.util.Log
import io.flutter.FlutterInjector
import java.io.IOException
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Lee assets que vienen del pubspec de Flutter.
 *
 * Flutter no copia `assets/x` tal cual: lo empaqueta como `flutter_assets/assets/x`.
 * La ruta correcta la da FlutterLoader.getLookupKeyForAsset(); si ese loader no
 * esta disponible se usa el prefijo conocido `flutter_assets/`. Como ultimo
 * recurso se prueba la ruta sin prefijo.
 */
internal class FlutterAssets(context: Context) {
    companion object {
        private const val TAG = "GlbVisor"
        private const val FALLBACK_PREFIX = "flutter_assets/"
    }

    private val assets = context.applicationContext.assets

    private val loader = try {
        FlutterInjector.instance().flutterLoader()
    } catch (error: Throwable) {
        Log.w(TAG, "FlutterLoader no disponible; se usa el prefijo de assets", error)
        null
    }

    /** Ruta real dentro del APK, por ejemplo "flutter_assets/assets/ibl/x.ktx". */
    fun keyFor(assetPath: String): String {
        val clean = assetPath.removePrefix("/")
        val key = try {
            loader?.getLookupKeyForAsset(clean)
        } catch (error: Throwable) {
            Log.w(TAG, "getLookupKeyForAsset fallo para $clean", error)
            null
        }
        return key?.takeIf { it.isNotBlank() } ?: (FALLBACK_PREFIX + clean)
    }

    /**
     * Rutas probadas, en orden. La del loader primero; el prefijo conocido
     * queda como red de seguridad por si el loader no estaba inicializado.
     */
    fun candidates(assetPath: String): List<String> {
        val clean = assetPath.removePrefix("/")
        return listOf(keyFor(clean), FALLBACK_PREFIX + clean, clean).distinct()
    }

    fun read(assetPath: String): ByteBuffer {
        var lastFailure: Throwable? = null
        for (candidate in candidates(assetPath)) {
            try {
                assets.open(candidate).use { input ->
                    return readDirect(input)
                }
            } catch (error: Throwable) {
                lastFailure = error
            }
        }
        throw IOException(
            "no se pudo abrir ninguno de ${candidates(assetPath)}: " +
                "${lastFailure?.javaClass?.simpleName}: ${lastFailure?.message ?: "sin mensaje"}",
        )
    }

    private fun readDirect(input: InputStream): ByteBuffer {
        val block = ByteArray(64 * 1024)
        var buffer = ByteBuffer.allocateDirect(block.size).order(ByteOrder.nativeOrder())
        while (true) {
            val read = input.read(block)
            if (read < 0) break
            if (read == 0) continue
            if (buffer.remaining() < read) {
                val required = buffer.position().toLong() + read
                require(required <= GlbValidation.MAX_FILE_BYTES) {
                    "El asset supera el límite de ${GlbValidation.MAX_FILE_BYTES} bytes."
                }
                val capacity = maxOf(buffer.capacity().toLong() * 2L, required)
                    .coerceAtMost(GlbValidation.MAX_FILE_BYTES)
                    .toInt()
                val expanded = ByteBuffer.allocateDirect(capacity).order(ByteOrder.nativeOrder())
                buffer.flip()
                expanded.put(buffer)
                buffer = expanded
            }
            buffer.put(block, 0, read)
        }
        buffer.flip()
        return buffer
    }

    fun readOrNull(assetPath: String): ByteBuffer? = try {
        read(assetPath)
    } catch (error: Throwable) {
        Log.e(TAG, "No se pudo leer $assetPath", error)
        null
    }
}
