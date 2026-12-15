package com.glbvisor.glbvisor.viewer

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.nio.ByteBuffer
import java.nio.ByteOrder

internal data class GlbModelInfo(
    val name: String,
    val fileSizeBytes: Long,
    val triangles: Long,
    val vertices: Long,
    val meshes: Int,
    val primitives: Int,
    val materials: Int,
    val textures: Int,
    val imageResolutions: List<String>,
    val animations: Int,
    val nodes: Int,
    val extensionsUsed: List<String>,
    val extensionsRequired: List<String>,
    val estimatedTextureBytes: Long,
    val unknownImageSizes: Int,
) {
    fun toMap(): Map<String, Any> = mapOf(
        "name" to name,
        "fileSizeBytes" to fileSizeBytes,
        "triangles" to triangles,
        "vertices" to vertices,
        "meshes" to meshes,
        "primitives" to primitives,
        "materials" to materials,
        "textures" to textures,
        "imageResolutions" to imageResolutions,
        "animations" to animations,
        "nodes" to nodes,
        "extensionsUsed" to extensionsUsed,
        "extensionsRequired" to extensionsRequired,
        "estimatedTextureBytes" to estimatedTextureBytes,
        "unknownImageSizes" to unknownImageSizes,
    )
}

/**
 * Lee solo el chunk JSON al heap. El BIN permanece en el buffer original.
 * Conteos derivables del JSON se calculan aquí; los límites evitan que un GLB
 * con una cabecera corrupta reserve memoria arbitraria.
 */
internal object GlbModelInfoParser {
    private const val HEADER_BYTES = 12
    private const val CHUNK_HEADER_BYTES = 8
    private const val CHUNK_JSON = 0x4E4F534A
    private const val CHUNK_BIN = 0x004E4942
    private const val MAX_JSON_BYTES = 4 * 1024 * 1024
    private const val MAX_IMAGE_HEADER_BYTES = 128 * 1024
    private const val MODE_TRIANGLES = 4
    private const val MODE_TRIANGLE_STRIP = 5
    private const val MODE_TRIANGLE_FAN = 6

    @Throws(JSONException::class, IllegalArgumentException::class)
    fun parse(buffer: ByteBuffer, name: String, fileSizeBytes: Long): GlbModelInfo {
        val glb = buffer.duplicate().order(ByteOrder.LITTLE_ENDIAN)
        val base = glb.position()
        val size = glb.remaining()
        require(size >= HEADER_BYTES + CHUNK_HEADER_BYTES) { "GLB incompleto." }
        require(unsignedInt(glb, base) == GlbValidation.MAGIC.toLong()) { "No es un GLB." }
        require(unsignedInt(glb, base + 4) == GlbValidation.VERSION.toLong()) {
            "Version GLB no admitida."
        }
        require(unsignedInt(glb, base + 8) == size.toLong()) { "Longitud GLB incoherente." }

        val jsonLength = unsignedInt(glb, base + HEADER_BYTES).checkedInt()
        val jsonType = unsignedInt(glb, base + HEADER_BYTES + 4)
        require(jsonType == CHUNK_JSON.toLong()) { "El primer chunk no es JSON." }
        require(jsonLength in 1..MAX_JSON_BYTES) { "El chunk JSON supera el limite." }
        val jsonStart = base + HEADER_BYTES + CHUNK_HEADER_BYTES
        require(jsonLength <= size - HEADER_BYTES - CHUNK_HEADER_BYTES) {
            "Chunk JSON truncado."
        }

        val jsonBytes = ByteArray(jsonLength)
        glb.position(jsonStart)
        glb.get(jsonBytes)
        val root = JSONObject(String(jsonBytes, Charsets.UTF_8).trimEnd(' ', '\u0000'))
        val accessors = root.optJSONArray("accessors") ?: JSONArray()
        val meshesArray = root.optJSONArray("meshes") ?: JSONArray()
        var triangleCount = 0L
        var vertexCount = 0L
        var primitiveCount = 0

        for (meshIndex in 0 until meshesArray.length()) {
            val primitives = meshesArray.optJSONObject(meshIndex)?.optJSONArray("primitives")
                ?: continue
            for (primitiveIndex in 0 until primitives.length()) {
                val primitive = primitives.optJSONObject(primitiveIndex) ?: continue
                primitiveCount++
                val attributes = primitive.optJSONObject("attributes")
                val positionAccessor = attributes?.optInt("POSITION", -1) ?: -1
                val positionCount = accessorCount(accessors, positionAccessor)
                vertexCount = saturatedAdd(vertexCount, positionCount.toLong())

                val indexAccessor = primitive.optInt("indices", -1)
                val elementCount = if (indexAccessor >= 0) {
                    accessorCount(accessors, indexAccessor)
                } else {
                    positionCount
                }
                val mode = primitive.optInt("mode", MODE_TRIANGLES)
                val triangles = when (mode) {
                    MODE_TRIANGLES -> elementCount / 3
                    MODE_TRIANGLE_STRIP, MODE_TRIANGLE_FAN -> (elementCount - 2).coerceAtLeast(0)
                    else -> 0
                }
                triangleCount = saturatedAdd(triangleCount, triangles.toLong())
            }
        }

        val binStart = findBinStart(glb, base, size, jsonStart + jsonLength)
        val bufferViews = root.optJSONArray("bufferViews") ?: JSONArray()
        val imageArray = root.optJSONArray("images") ?: JSONArray()
        val resolutionList = mutableListOf<String>()
        val parsedImageSources = mutableSetOf<Int>()
        var estimatedBytes = 0L
        var unknownSizes = 0
        for (imageIndex in 0 until imageArray.length()) {
            val image = imageArray.optJSONObject(imageIndex) ?: continue
            val viewIndex = image.optInt("bufferView", -1)
            if (viewIndex < 0 || !parsedImageSources.add(viewIndex)) continue
            val bufferView = bufferViews.optJSONObject(viewIndex)
            if (bufferView == null || binStart < 0) {
                unknownSizes++
                continue
            }
            val viewOffset = bufferView.optInt("byteOffset", 0)
            val viewLength = bufferView.optInt("byteLength", 0)
            val header = imageHeader(glb, base, size, binStart, viewOffset, viewLength)
            val dimensions = header?.let(::imageDimensions)
            if (dimensions == null) {
                unknownSizes++
            } else {
                resolutionList.add("${dimensions.first}×${dimensions.second}")
                val pixels = dimensions.first.toLong() * dimensions.second.toLong()
                val bytes = if (pixels > Long.MAX_VALUE / 4L) {
                    Long.MAX_VALUE
                } else {
                    pixels * 4L
                }
                estimatedBytes = saturatedAdd(estimatedBytes, bytes)
            }
        }

        return GlbModelInfo(
            name = name,
            fileSizeBytes = fileSizeBytes,
            triangles = triangleCount,
            vertices = vertexCount,
            meshes = meshesArray.length(),
            primitives = primitiveCount,
            materials = root.optJSONArray("materials")?.length() ?: 0,
            textures = root.optJSONArray("textures")?.length() ?: 0,
            imageResolutions = resolutionList,
            animations = root.optJSONArray("animations")?.length() ?: 0,
            nodes = root.optJSONArray("nodes")?.length() ?: 0,
            extensionsUsed = stringArray(root.optJSONArray("extensionsUsed")),
            extensionsRequired = stringArray(root.optJSONArray("extensionsRequired")),
            estimatedTextureBytes = estimatedBytes,
            unknownImageSizes = unknownSizes,
        )
    }

    private fun findBinStart(
        buffer: ByteBuffer,
        base: Int,
        size: Int,
        firstChunkEnd: Int,
    ): Int {
        var offset = firstChunkEnd
        while (offset <= base + size - CHUNK_HEADER_BYTES) {
            val length = unsignedInt(buffer, offset).checkedInt()
            val type = unsignedInt(buffer, offset + 4)
            val contentStart = offset + CHUNK_HEADER_BYTES
            if (length > base + size - contentStart) return -1
            if (type == CHUNK_BIN.toLong()) return contentStart
            offset = contentStart + length
        }
        return -1
    }

    private fun imageHeader(
        buffer: ByteBuffer,
        base: Int,
        size: Int,
        binStart: Int,
        viewOffset: Int,
        viewLength: Int,
    ): ByteArray? {
        if (viewOffset < 0 || viewLength <= 0 || binStart < base) return null
        val start = binStart.toLong() + viewOffset
        val end = start + viewLength
        if (start < base || end > base.toLong() + size) return null
        val length = minOf(viewLength, MAX_IMAGE_HEADER_BYTES)
        return ByteArray(length).also { bytes ->
            val duplicate = buffer.duplicate()
            duplicate.position(start.toInt())
            duplicate.get(bytes)
        }
    }

    private fun imageDimensions(bytes: ByteArray): Pair<Int, Int>? =
        pngDimensions(bytes) ?: jpegDimensions(bytes)

    private fun pngDimensions(bytes: ByteArray): Pair<Int, Int>? {
        if (bytes.size < 24 ||
            bytes[0] != 0x89.toByte() ||
            bytes[1] != 0x50.toByte() ||
            bytes[2] != 0x4E.toByte() ||
            bytes[3] != 0x47.toByte() ||
            bytes[4] != 0x0D.toByte() ||
            bytes[5] != 0x0A.toByte() ||
            bytes[6] != 0x1A.toByte() ||
            bytes[7] != 0x0A.toByte()
        ) return null
        val width = bigEndianInt(bytes, 16)
        val height = bigEndianInt(bytes, 20)
        return validDimensions(width, height)
    }

    private fun jpegDimensions(bytes: ByteArray): Pair<Int, Int>? {
        if (bytes.size < 4 || bytes[0] != 0xFF.toByte() || bytes[1] != 0xD8.toByte()) {
            return null
        }
        var offset = 2
        while (offset + 3 < bytes.size) {
            if (bytes[offset] != 0xFF.toByte()) {
                offset++
                continue
            }
            while (offset < bytes.size && bytes[offset] == 0xFF.toByte()) offset++
            if (offset >= bytes.size) return null
            val marker = bytes[offset++].toInt() and 0xFF
            if (marker == 0xD9 || marker == 0xDA) return null
            if (marker == 0x01 || marker in 0xD0..0xD7) continue
            if (offset + 1 >= bytes.size) return null
            val segmentLength = unsignedShort(bytes, offset)
            if (segmentLength < 2 || offset + segmentLength > bytes.size) return null
            if (marker in setOf(0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF)) {
                if (segmentLength < 7) return null
                val height = unsignedShort(bytes, offset + 3)
                val width = unsignedShort(bytes, offset + 5)
                return validDimensions(width, height)
            }
            offset += segmentLength
        }
        return null
    }

    private fun validDimensions(width: Int, height: Int): Pair<Int, Int>? =
        if (width > 0 && height > 0) width to height else null

    private fun accessorCount(accessors: JSONArray, index: Int): Int {
        if (index < 0) return 0
        val count = accessors.optJSONObject(index)?.optLong("count", 0L) ?: return 0
        return count.coerceIn(0L, Int.MAX_VALUE.toLong()).toInt()
    }

    private fun stringArray(array: JSONArray?): List<String> {
        if (array == null) return emptyList()
        return buildList {
            for (index in 0 until array.length()) {
                val value = array.optString(index).takeIf { it.isNotBlank() } ?: continue
                add(value)
            }
        }
    }

    private fun unsignedInt(buffer: ByteBuffer, offset: Int): Long =
        buffer.getInt(offset).toLong() and 0xFFFF_FFFFL

    private fun unsignedShort(bytes: ByteArray, offset: Int): Int =
        ((bytes[offset].toInt() and 0xFF) shl 8) or (bytes[offset + 1].toInt() and 0xFF)

    private fun bigEndianInt(bytes: ByteArray, offset: Int): Int =
        ((bytes[offset].toInt() and 0xFF) shl 24) or
            ((bytes[offset + 1].toInt() and 0xFF) shl 16) or
            ((bytes[offset + 2].toInt() and 0xFF) shl 8) or
            (bytes[offset + 3].toInt() and 0xFF)

    private fun Long.checkedInt(): Int {
        require(this in 0..Int.MAX_VALUE.toLong()) { "Longitud de chunk invalida." }
        return toInt()
    }

    private fun saturatedAdd(first: Long, second: Long): Long =
        if (second > Long.MAX_VALUE - first) Long.MAX_VALUE else first + second
}
