package com.glbvisor.glbvisor.viewer

import android.content.Context
import android.net.Uri
import java.nio.ByteBuffer

/**
 * Origen de un modelo. Hay un solo camino hacia gltfio: [prepare] entrega el
 * ByteBuffer y [ModelLoader.beginLoad] crea el asset. Asi el asset de prueba y
 * un archivo del telefono no duplican la logica de carga.
 */
internal sealed class ModelSource {
    /** Texto corto para mensajes y diagnostico. */
    abstract val label: String
    abstract val cacheKey: String

    /** GLB empaquetado en la app. */
    class Asset(val assetPath: String) : ModelSource() {
        override val label: String get() = assetPath
        override val cacheKey: String get() = "asset:$assetPath"
    }

    /** GLB elegido en el telefono (content:// o file://). */
    class Content(val uri: Uri, val displayName: String?) : ModelSource() {
        override val label: String get() = displayName?.takeIf { it.isNotBlank() } ?: uri.toString()
        override val cacheKey: String get() = "uri:$uri"
    }

    /**
     * Lee y valida el archivo. Se llama en el executor de IO, nunca en el hilo
     * de render.
     */
    fun prepare(context: Context, assets: FlutterAssets): ByteBuffer {
        val buffer = when (this) {
            is Asset -> assets.read(assetPath)
            is Content -> GlbUriReader.read(context, uri)
        }
        return when (val check = GlbValidation.validate(buffer)) {
            is GlbValidationResult.Valid -> buffer
            is GlbValidationResult.Invalid -> throw ModelLoadException(check.code, check.message)
        }
    }
}
