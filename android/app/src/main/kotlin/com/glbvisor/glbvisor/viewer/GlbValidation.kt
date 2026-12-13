package com.glbvisor.glbvisor.viewer

import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale

/** Resultado de revisar la cabecera de un GLB antes de darlo a gltfio. */
internal sealed class GlbValidationResult {
    /** El archivo parece un GLB 2 valido. */
    object Valid : GlbValidationResult()

    /** El archivo no se puede cargar; el codigo viaja a Dart. */
    data class Invalid(val code: String, val message: String) : GlbValidationResult()
}

/**
 * Validacion pura del contenedor GLB (no usa clases de Android).
 *
 * Comprueba la cabecera (magic "glTF", version 2 y longitud coherente), que el
 * primer chunk sea el JSON y, si el chunk JSON es pequeno, si el modelo exige
 * extensiones que esta version de gltfio no entiende.
 */
internal object GlbValidation {
    /** Magic del contenedor: "glTF" en little endian. */
    const val MAGIC: Int = 0x46546C67
    const val VERSION: Int = 2

    /** Limite de seguridad: por encima no se intenta cargar. */
    const val MAX_FILE_BYTES: Long = 300L * 1024 * 1024

    private const val HEADER_BYTES = 12L
    private const val CHUNK_HEADER_BYTES = 8L
    private const val CHUNK_JSON = 0x4E4F534A

    /** Tope para leer el chunk JSON; mas grande se considera valido sin mirar dentro. */
    private const val MAX_JSON_BYTES = 4L * 1024 * 1024

    /**
     * Extensiones que gltfio 1.81 soporta (README de Filament v1.81.0). Draco
     * queda fuera: gltfio necesita un decodificador que esta app no registra.
     */
    private val SUPPORTED_EXTENSIONS: Set<String> = setOf(
        "KHR_lights_punctual",
        "KHR_materials_anisotropy",
        "KHR_materials_clearcoat",
        "KHR_materials_diffuse_transmission",
        "KHR_materials_dispersion",
        "KHR_materials_emissive_strength",
        "KHR_materials_ior",
        "KHR_materials_iridescence",
        "KHR_materials_pbrSpecularGlossiness",
        "KHR_materials_retroreflection",
        "KHR_materials_sheen",
        "KHR_materials_specular",
        "KHR_materials_transmission",
        "KHR_materials_unlit",
        "KHR_materials_variants",
        "KHR_materials_volume",
        "KHR_mesh_quantization",
        "KHR_texture_basisu",
        "KHR_texture_transform",
        "EXT_meshopt_compression",
    )

    private val REQUIRED_PATTERN = Regex(
        "\"extensionsRequired\"\\s*:\\s*\\[(.*?)]",
        RegexOption.DOT_MATCHES_ALL,
    )
    private val QUOTED_PATTERN = Regex("\"([^\"]+)\"")
    private val URI_PATTERN = Regex("\"uri\"\\s*:\\s*\"([^\"]*)\"")

    /** Error uniforme cuando el archivo no cabe en el limite. */
    fun tooLarge(sizeBytes: Long): GlbValidationResult.Invalid =
        GlbValidationResult.Invalid(
            ViewerErrorCodes.TOO_LARGE,
            "El archivo pesa ${megabytes(sizeBytes)} y el limite es " +
                "${megabytes(MAX_FILE_BYTES)}. Abre un modelo mas pequeno.",
        )

    /**
     * Revisa el buffer completo (posicion 0, limite = tamano del archivo).
     * No modifica la posicion ni el limite del buffer recibido.
     */
    fun validate(buffer: ByteBuffer): GlbValidationResult {
        val size = buffer.remaining().toLong()
        if (size > MAX_FILE_BYTES) return tooLarge(size)
        if (size < HEADER_BYTES) {
            return invalid(
                ViewerErrorCodes.TRUNCATED,
                "El archivo es demasiado pequeno para ser un GLB ($size bytes).",
            )
        }

        val view = buffer.duplicate().order(ByteOrder.LITTLE_ENDIAN)
        val base = view.position()
        fun u32(offset: Long): Long = view.getInt((base + offset).toInt()).toLong() and 0xFFFF_FFFFL

        val magic = u32(0)
        if (magic != MAGIC.toLong()) {
            return invalid(
                ViewerErrorCodes.NOT_GLB,
                "El archivo no es un modelo GLB: falta la firma 'glTF'.",
            )
        }

        val version = u32(4)
        if (version != VERSION.toLong()) {
            return invalid(
                ViewerErrorCodes.UNSUPPORTED_VERSION,
                "El archivo usa la version $version de GLB; solo se admite la version 2.",
            )
        }

        val declaredLength = u32(8)
        if (declaredLength != size) {
            return invalid(
                ViewerErrorCodes.TRUNCATED,
                "La cabecera declara $declaredLength bytes pero el archivo tiene $size: " +
                    "esta incompleto o danado.",
            )
        }

        if (size < HEADER_BYTES + CHUNK_HEADER_BYTES) {
            return invalid(
                ViewerErrorCodes.TRUNCATED,
                "El archivo no contiene ningun bloque de datos.",
            )
        }

        val chunkLength = u32(12)
        val chunkType = u32(16)
        if (chunkType != CHUNK_JSON.toLong()) {
            return invalid(
                ViewerErrorCodes.NOT_GLB,
                "El primer bloque del archivo no es el JSON de la escena; no es un GLB valido.",
            )
        }
        if (chunkLength > size - HEADER_BYTES - CHUNK_HEADER_BYTES) {
            return invalid(
                ViewerErrorCodes.TRUNCATED,
                "El bloque JSON dice tener $chunkLength bytes y el archivo se acaba antes.",
            )
        }
        if (chunkLength == 0L || chunkLength > MAX_JSON_BYTES) return GlbValidationResult.Valid

        val jsonOffset = base + HEADER_BYTES.toInt() + CHUNK_HEADER_BYTES.toInt()
        val json = readUtf8(buffer, jsonOffset, chunkLength.toInt())
            ?: return GlbValidationResult.Valid

        unsupportedExtension(json)?.let { return it }
        externalResource(json)?.let { return it }
        return GlbValidationResult.Valid
    }

    /** Primera extension requerida que gltfio no puede usar, si la hay. */
    private fun unsupportedExtension(json: String): GlbValidationResult.Invalid? {
        val block = REQUIRED_PATTERN.find(json) ?: return null
        for (match in QUOTED_PATTERN.findAll(block.groupValues[1])) {
            val name = match.groupValues[1]
            if (name !in SUPPORTED_EXTENSIONS) {
                return invalid(
                    ViewerErrorCodes.UNSUPPORTED_EXTENSION,
                    "El modelo necesita la extension '$name', que esta version del visor " +
                        "no admite. Exportalo sin esa extension.",
                )
            }
        }
        return null
    }

    /** Un GLB con recursos externos no se puede leer: los datos no van dentro. */
    private fun externalResource(json: String): GlbValidationResult.Invalid? {
        for (match in URI_PATTERN.findAll(json)) {
            val uri = match.groupValues[1]
            if (uri.isBlank() || uri.startsWith("data:")) continue
            return invalid(
                ViewerErrorCodes.LOAD_FAILED,
                "El modelo apunta a un archivo externo ('$uri') que no va dentro del .glb. " +
                    "Exportalo de nuevo con los recursos incluidos.",
            )
        }
        return null
    }

    private fun readUtf8(buffer: ByteBuffer, offset: Int, length: Int): String? = try {
        val view = buffer.duplicate()
        view.position(offset)
        val bytes = ByteArray(length)
        view.get(bytes)
        String(bytes, Charsets.UTF_8)
    } catch (_: Throwable) {
        null
    }

    private fun invalid(code: String, message: String) = GlbValidationResult.Invalid(code, message)

    private fun megabytes(bytes: Long): String =
        String.format(Locale.US, "%.1f MB", bytes / (1024.0 * 1024.0))
}
