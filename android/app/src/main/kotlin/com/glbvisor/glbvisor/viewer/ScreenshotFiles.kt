package com.glbvisor.glbvisor.viewer

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.file.AtomicMoveNotSupportedException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest

internal object ScreenshotFiles {
    private const val MAX_PNG_BYTES = 64 * 1024 * 1024
    private val pngSignature = byteArrayOf(
        0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    )
    private val safeFileName = Regex("^[A-Za-z0-9_-][A-Za-z0-9._-]{0,115}\\.png$")

    fun saveScreenshot(context: Context, fileName: String, png: ByteArray): Map<String, Any?> {
        validatePng(fileName, png)
        val directory = File(context.cacheDir, "captures")
        if (!directory.exists() && !directory.mkdirs()) {
            throw IOException("No se pudo crear el directorio temporal de capturas.")
        }
        val cached = File(directory, fileName)
        writeAtomically(cached, png)

        var mediaUri: Uri? = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            mediaUri = saveToMediaStore(context, fileName, png)
        }
        return mapOf(
            "fileName" to fileName,
            "shareToken" to fileName,
            "savedToPictures" to (mediaUri != null),
            "mediaUri" to mediaUri?.toString(),
        )
    }

    fun saveThumbnail(context: Context, modelUri: String, png: ByteArray): String {
        require(modelUri.isNotBlank()) { "La URI del modelo está vacía." }
        validatePng("thumbnail.png", png)
        val directory = File(context.filesDir, "thumbs")
        if (!directory.exists() && !directory.mkdirs()) {
            throw IOException("No se pudo crear el directorio de miniaturas.")
        }
        val target = File(directory, "${sha256(modelUri)}.png")
        writeAtomically(target, png)
        return target.absolutePath
    }

    fun deleteThumbnail(context: Context, modelUri: String) {
        require(modelUri.isNotBlank()) { "La URI del modelo está vacía." }
        val target = File(File(context.filesDir, "thumbs"), "${sha256(modelUri)}.png")
        if (target.exists() && !target.delete()) {
            throw IOException("No se pudo borrar la miniatura del modelo.")
        }
    }

    fun thumbnailStats(context: Context): Map<String, Long> {
        val directory = File(context.filesDir, "thumbs")
        val thumbnails = directory.listFiles()?.filter { it.isFile }.orEmpty()
        return mapOf(
            "count" to thumbnails.size.toLong(),
            "bytes" to thumbnails.sumOf { it.length() },
        )
    }

    fun clearThumbnails(context: Context) {
        val directory = File(context.filesDir, "thumbs")
        directory.listFiles()?.forEach { file ->
            if (file.isFile && !file.delete()) {
                throw IOException("No se pudo borrar ${file.name}.")
            }
        }
    }

    fun shareScreenshot(activity: Activity, shareToken: String) {
        require(safeFileName.matches(shareToken)) { "El identificador de captura no es válido." }
        val directory = File(activity.cacheDir, "captures").canonicalFile
        val file = File(directory, shareToken).canonicalFile
        require(file.parentFile == directory && file.isFile) {
            "La captura temporal ya no está disponible."
        }
        val contentUri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.fileprovider",
            file,
        )
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, contentUri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activity.startActivity(
            Intent.createChooser(send, "Compartir captura").apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            },
        )
    }

    private fun saveToMediaStore(context: Context, fileName: String, png: ByteArray): Uri {
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
            put(MediaStore.MediaColumns.MIME_TYPE, "image/png")
            put(
                MediaStore.MediaColumns.RELATIVE_PATH,
                "${Environment.DIRECTORY_PICTURES}/GLBVisor",
            )
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("MediaStore no aceptó la captura.")
        try {
            resolver.openOutputStream(uri, "w")?.use { it.write(png) }
                ?: throw IOException("No se pudo abrir el destino de MediaStore.")
            val published = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            if (resolver.update(uri, published, null, null) <= 0) {
                throw IOException("No se pudo publicar la captura en Pictures/GLBVisor.")
            }
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
        return uri
    }

    private fun validatePng(fileName: String, png: ByteArray) {
        require(safeFileName.matches(fileName)) { "El nombre PNG no es válido." }
        require(png.size in (pngSignature.size + 1)..MAX_PNG_BYTES) {
            "El archivo PNG está vacío o supera el límite de captura."
        }
        require(png.copyOfRange(0, pngSignature.size).contentEquals(pngSignature)) {
            "Los datos recibidos no tienen una cabecera PNG válida."
        }
    }

    private fun writeAtomically(target: File, bytes: ByteArray) {
        val temporary = File(target.parentFile, "${target.name}.part")
        try {
            FileOutputStream(temporary).use { output ->
                output.write(bytes)
                output.fd.sync()
            }
            try {
                Files.move(
                    temporary.toPath(),
                    target.toPath(),
                    StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING,
                )
            } catch (_: AtomicMoveNotSupportedException) {
                Files.move(
                    temporary.toPath(),
                    target.toPath(),
                    StandardCopyOption.REPLACE_EXISTING,
                )
            }
        } catch (error: Exception) {
            temporary.delete()
            throw error
        }
    }

    private fun sha256(value: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(value.toByteArray(Charsets.UTF_8))
        return digest.joinToString(separator = "") { byte -> "%02x".format(byte) }
    }
}
