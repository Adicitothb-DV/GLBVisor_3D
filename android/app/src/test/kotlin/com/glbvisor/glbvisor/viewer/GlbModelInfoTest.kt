package com.glbvisor.glbvisor.viewer

import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertEquals
import org.junit.Test

class GlbModelInfoTest {
    @Test
    fun countsMeshesPrimitivesAndTriangleModesFromSyntheticJson() {
        val json = """
            {
              "accessors":[
                {"count":6},{"count":4},{"count":4},{"count":4},
                {"count":8},{"count":5}
              ],
              "meshes":[{"primitives":[
                {"attributes":{"POSITION":1},"indices":0},
                {"attributes":{"POSITION":3},"indices":2,"mode":5},
                {"attributes":{"POSITION":4}},
                {"attributes":{"POSITION":5},"mode":1}
              ]}],
              "materials":[{}],
              "textures":[{}],
              "images":[{"bufferView":0,"mimeType":"image/png"}],
              "bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":24}],
              "animations":[{}],
              "nodes":[{},{}],
              "extensionsUsed":["KHR_materials_unlit"],
              "extensionsRequired":["KHR_mesh_quantization"]
            }
        """.trimIndent()

        val info = GlbModelInfoParser.parse(glb(json, pngHeader(4, 2)), "test.glb", 256L)

        assertEquals(1, info.meshes)
        assertEquals(4, info.primitives)
        assertEquals(6L, info.triangles)
        assertEquals(21L, info.vertices)
        assertEquals(1, info.materials)
        assertEquals(1, info.textures)
        assertEquals(listOf("4×2"), info.imageResolutions)
        assertEquals(32L, info.estimatedTextureBytes)
        assertEquals(1, info.animations)
        assertEquals(2, info.nodes)
        assertEquals(listOf("KHR_materials_unlit"), info.extensionsUsed)
        assertEquals(listOf("KHR_mesh_quantization"), info.extensionsRequired)
    }

    @Test
    fun accessorWithoutIndicesUsesPositionCountAndNonTriangleModesAddNoTriangles() {
        val json = """
            {
              "accessors":[{"count":7}],
              "meshes":[{"primitives":[
                {"attributes":{"POSITION":0}},
                {"attributes":{"POSITION":0},"mode":3},
                {"attributes":{"POSITION":0},"mode":0}
              ]}]
            }
        """.trimIndent()

        val info = GlbModelInfoParser.parse(glb(json), "plain.glb", 128L)

        assertEquals(3, info.primitives)
        assertEquals(21L, info.vertices)
        assertEquals(2L, info.triangles)
    }

    private fun glb(json: String, image: ByteArray = ByteArray(0)): ByteBuffer {
        val jsonBytes = json.toByteArray(Charsets.UTF_8)
        val paddedJsonLength = (jsonBytes.size + 3) and -4
        val binLength = if (image.isEmpty()) 0 else (image.size + 3) and -4
        val chunkCount = if (image.isEmpty()) 1 else 2
        val totalLength = 12 + chunkCount * 8 + paddedJsonLength + binLength
        return ByteBuffer.allocate(totalLength).order(ByteOrder.LITTLE_ENDIAN).apply {
            putInt(0x46546C67)
            putInt(2)
            putInt(totalLength)
            putInt(paddedJsonLength)
            putInt(0x4E4F534A)
            put(jsonBytes)
            repeat(paddedJsonLength - jsonBytes.size) { put(' '.code.toByte()) }
            if (image.isNotEmpty()) {
                putInt(binLength)
                putInt(0x004E4942)
                put(image)
                repeat(binLength - image.size) { put(0) }
            }
            rewind()
        }
    }

    private fun pngHeader(width: Int, height: Int): ByteArray = ByteArray(24).apply {
        this[0] = 0x89.toByte()
        this[1] = 0x50
        this[2] = 0x4E
        this[3] = 0x47
        this[4] = 0x0D
        this[5] = 0x0A
        this[6] = 0x1A
        this[7] = 0x0A
        putIntBe(16, width)
        putIntBe(20, height)
    }

    private fun ByteArray.putIntBe(offset: Int, value: Int) {
        this[offset] = (value ushr 24).toByte()
        this[offset + 1] = (value ushr 16).toByte()
        this[offset + 2] = (value ushr 8).toByte()
        this[offset + 3] = value.toByte()
    }
}
