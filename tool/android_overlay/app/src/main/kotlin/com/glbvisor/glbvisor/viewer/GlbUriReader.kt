package com.glbvisor.glbvisor.viewer

import android.content.Context
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel

/**
 * Lee un .glb de un content:// o file:// sin pasar los bytes por el
 * MethodChannel.
 *
 * Si el proveedor entrega un archivo real con tamano conocido se mapea con
 * FileChannel.map: el archivo no se copia al heap. Si no (stream, proveedor
 * remoto), se copia a un ByteBuffer directo leyendo por bloques.
 */
internal object GlbUriReader {
    private const val BLOCK_BYTES = 64 * 1024

    fun read(context: Context, uri: Uri): ByteBuffer {
        val scheme = uri.scheme?.lowercase()
        if (scheme == "file") {
            val path = uri.path ?: throw ModelLoadException(
                ViewerErrorCodes.READ_FAILED,
                "La ruta del archivo esta vacia.",
            )
            return readFile(File(path))
        }
        val descriptor = try {
            context.contentResolver.openFileDescriptor(uri, "r")
        } catch (error: Throwable) {
            throw ModelLoadException(
                ViewerErrorCodes.READ_FAILED,
                "No se pudo abrir el archivo: ${describe(error)}",
            )
        } ?: throw ModelLoadException(
            ViewerErrorCodes.READ_FAILED,
            "El sistema no entrego el archivo seleccionado.",
        )
        return readDescriptor(descriptor)
    }

    private fun readFile(file: File): ByteBuffer {
        if (!file.isFile) {
            throw ModelLoadException(
                ViewerErrorCodes.READ_FAILED,
                "El archivo ya no existe o no es accesible.",
            )
        }
        val size = file.length()
        if (size > GlbValidation.MAX_FILE_BYTES) throw tooLarge(size)
        return try {
            FileInputStream(file).use { input -> open(input, size) }
        } catch (error: ModelLoadException) {
            throw error
        } catch (error: OutOfMemoryError) {
            throw outOfMemory()
        } catch (error: Throwable) {
            throw ModelLoadException(
                ViewerErrorCodes.READ_FAILED,
                "No se pudo leer el archivo: ${describe(error)}",
            )
        }
    }

    private fun readDescriptor(descriptor: ParcelFileDescriptor): ByteBuffer {
        val size = descriptor.statSize
        if (size > GlbValidation.MAX_FILE_BYTES) {
            try {
                descriptor.close()
            } catch (_: Throwable) {
                // Ignorar.
            }
            throw tooLarge(size)
        }
        // AutoCloseInputStream cierra el descriptor al terminar. Cerrar el
        // archivo no invalida el mapeo ya hecho: mmap sigue valido.
        val input = ParcelFileDescriptor.AutoCloseInputStream(descriptor)
        return try {
            open(input, size)
        } catch (error: ModelLoadException) {
            throw error
        } catch (error: OutOfMemoryError) {
            throw outOfMemory()
        } catch (error: Throwable) {
            throw ModelLoadException(
                ViewerErrorCodes.READ_FAILED,
                "No se pudo leer el archivo: ${describe(error)}",
            )
        } finally {
            try {
                input.close()
            } catch (_: Throwable) {
                // Ignorar: el descriptor puede estar ya cerrado.
            }
        }
    }

    /** Intenta mapear; si no se puede, copia por bloques. */
    private fun open(input: InputStream, size: Long): ByteBuffer {
        if (size > 0) {
            mapped(input, size)?.let { return it }
        }
        return copy(input)
    }

    private fun mapped(input: InputStream, size: Long): ByteBuffer? {
        val channel = (input as? FileInputStream)?.channel ?: return null
        return try {
            val buffer = channel.map(FileChannel.MapMode.READ_ONLY, 0, size)
            if (buffer.capacity().toLong() != size) return null
            buffer.order(ByteOrder.nativeOrder())
        } catch (_: IOException) {
            null
        } catch (_: UnsupportedOperationException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    /**
     * Respaldo para streams y proveedores sin tamano fiable: lee por bloques y
     * arma un ByteBuffer directo. Corta si se pasa del limite.
     */
    private fun copy(input: InputStream): ByteBuffer {
        val block = ByteArray(BLOCK_BYTES)
        var direct = ByteBuffer.allocateDirect(BLOCK_BYTES).order(ByteOrder.nativeOrder())
        var total = 0L
        while (true) {
            val read = input.read(block)
            if (read < 0) break
            if (read == 0) continue
            total += read
            if (total > GlbValidation.MAX_FILE_BYTES) throw tooLarge(total)
            if (direct.remaining() < read) {
                val required = direct.position() + read
                val capacity = maxOf(direct.capacity().toLong() * 2L, required.toLong())
                    .coerceAtMost(GlbValidation.MAX_FILE_BYTES)
                    .toInt()
                val expanded = ByteBuffer.allocateDirect(capacity).order(ByteOrder.nativeOrder())
                direct.flip()
                expanded.put(direct)
                direct = expanded
            }
            direct.put(block, 0, read)
        }
        if (total == 0L) {
            throw ModelLoadException(
                ViewerErrorCodes.TRUNCATED,
                "El archivo esta vacio.",
            )
        }
        direct.flip()
        return direct
    }

    private fun tooLarge(size: Long): ModelLoadException {
        val failure = GlbValidation.tooLarge(size)
        return ModelLoadException(failure.code, failure.message)
    }

    private fun outOfMemory(): ModelLoadException = ModelLoadException(
        ViewerErrorCodes.OUT_OF_MEMORY,
        "No hay memoria suficiente para abrir el archivo.",
    )

    private fun describe(error: Throwable): String =
        "${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
}
