package com.glbvisor.glbvisor.viewer

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Log

/**
 * Intentos de abrir un .glb: selector SAF, "Abrir con..." y permisos
 * persistentes. Todo lo que toca el sistema pasa por aqui.
 */
internal object FileIntentSupport {
    const val MIME_GLB = "model/gltf-binary"
    const val MIME_BINARY = "application/octet-stream"

    private const val TAG = "GlbVisor"

    /**
     * Selector del sistema. No se filtra solo por MIME porque muchos gestores
     * marcan un .glb como application/octet-stream: se valida el contenido al
     * leerlo.
     */
    fun openPickerIntent(): Intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
        addCategory(Intent.CATEGORY_OPENABLE)
        type = "*/*"
        putExtra(
            Intent.EXTRA_MIME_TYPES,
            arrayOf(MIME_GLB, MIME_BINARY),
        )
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
    }

    /** Uri de un ACTION_VIEW, o null si el intent no trae un archivo. */
    fun fileUriFrom(intent: Intent?): Uri? {
        if (intent == null) return null
        if (intent.action != Intent.ACTION_VIEW) return null
        val uri = intent.data ?: return null
        val scheme = uri.scheme?.lowercase()
        if (scheme != "content" && scheme != "file") return null
        return uri
    }

    /**
     * Datos para Dart. El tamano puede faltar: OpenableColumns.SIZE no es
     * obligatorio.
     */
    fun describe(context: Context, uri: Uri, persistable: Boolean): Map<String, Any?> {
        var name: String? = null
        var size: Long? = null
        val resolver = context.contentResolver
        try {
            resolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (nameIndex >= 0 && !cursor.isNull(nameIndex)) {
                        name = cursor.getString(nameIndex)
                    }
                    val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) {
                        val value = cursor.getLong(sizeIndex)
                        if (value >= 0) size = value
                    }
                }
            }
        } catch (error: Throwable) {
            Log.w(TAG, "No se pudieron leer los datos del archivo", error)
        }
        return mapOf(
            "uri" to uri.toString(),
            "name" to (name?.takeIf { it.isNotBlank() } ?: fallbackName(uri)),
            "sizeBytes" to size,
            "persistable" to persistable,
        )
    }

    /**
     * Intenta conservar el permiso de lectura despues de reiniciar. No siempre
     * es posible (ACTION_VIEW no lo concede); si falla se sigue sin permiso.
     */
    fun persist(context: Context, uri: Uri): Boolean {
        if (uri.scheme != "content") return false
        return try {
            context.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
            true
        } catch (error: SecurityException) {
            Log.i(TAG, "El proveedor no permite permiso persistente para $uri", error)
            false
        } catch (error: Throwable) {
            Log.w(TAG, "Fallo al conservar el permiso de $uri", error)
            false
        }
    }

    /**
     * Libera un permiso persistente concedido previamente. Ignora errores.
     */
    fun releasePersistable(context: Context, uri: Uri) {
        if (uri.scheme != "content") return
        try {
            context.contentResolver.releasePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (error: Throwable) {
            Log.i(TAG, "No se pudo liberar el permiso de $uri", error)
        }
    }

    /**
     * Comprobacion rapida de accesibilidad: abre el descriptor y lo cierra sin
     * leer contenido. Devuelve false si el archivo ya no esta disponible.
     */
    fun isAccessible(context: Context, uri: Uri): Boolean {
        return try {
            when (uri.scheme?.lowercase()) {
                "file" -> {
                    val path = uri.path ?: return false
                    java.io.File(path).canRead()
                }
                "content" -> {
                    val descriptor = context.contentResolver.openFileDescriptor(uri, "r")
                    if (descriptor == null) return false
                    try {
                        descriptor.close()
                    } catch (_: Throwable) {
                        // Ignorar.
                    }
                    true
                }
                else -> false
            }
        } catch (error: Throwable) {
            Log.i(TAG, "Archivo no disponible: $uri", error)
            false
        }
    }

    private fun fallbackName(uri: Uri): String {
        val last = uri.lastPathSegment?.substringAfterLast('/')
        return last?.takeIf { it.isNotBlank() } ?: "modelo.glb"
    }
}
