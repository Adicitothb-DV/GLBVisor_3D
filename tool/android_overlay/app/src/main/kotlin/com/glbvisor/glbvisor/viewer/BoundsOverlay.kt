package com.glbvisor.glbvisor.viewer

import com.google.android.filament.Engine
import com.google.android.filament.IndexBuffer
import com.google.android.filament.Material
import com.google.android.filament.MaterialInstance
import com.google.android.filament.RenderableManager
import com.google.android.filament.Scene
import com.google.android.filament.VertexBuffer
import java.nio.ByteBuffer
import java.nio.ByteOrder

internal class BoundsOverlay(
    private val engine: Engine,
    private val scene: Scene,
    private val assets: FlutterAssets,
    private val accentColor: FloatArray? = null,
) {
    companion object {
        private const val MATERIAL_ASSET = "assets/materials/axis_bounds.filamat"
        private const val COMPONENTS_PER_VERTEX = 7
        private const val FLOAT_BYTES = Float.SIZE_BYTES
        private const val VERTEX_STRIDE = COMPONENTS_PER_VERTEX * FLOAT_BYTES
        private const val COLOR_OFFSET = 3 * FLOAT_BYTES
        private const val ALPHA = 0.85f
        private val RED = floatArrayOf(0.95f, 0.28f, 0.28f)
        private val GREEN = floatArrayOf(0.32f, 0.86f, 0.42f)
        private val BLUE = floatArrayOf(0.32f, 0.56f, 0.96f)
    }

    private var material: Material? = null
    private var materialInstance: MaterialInstance? = null
    private var entity = 0
    private var entityAddedToScene = false
    private var vertexBuffer: VertexBuffer? = null
    private var indexBuffer: IndexBuffer? = null

    val isVisible: Boolean
        get() = entityAddedToScene

    fun show(bounds: AxisAlignedBounds, rootEntity: Int) {
        hide()
        val rootTransform = engine.transformManager.getInstance(rootEntity)
        check(rootTransform != 0) { "El nodo raíz del modelo no tiene transform." }
        val instance = materialInstance ?: createMaterialInstance()
        val geometry = createGeometry(bounds)

        entity = engine.entityManager.create()
        try {
            engine.transformManager.create(entity, rootTransform)
            RenderableManager.Builder(1)
                .geometry(
                    0,
                    RenderableManager.PrimitiveType.LINES,
                    geometry.first,
                    geometry.second,
                )
                .material(0, instance)
                .priority(7)
                .culling(false)
                .castShadows(false)
                .receiveShadows(false)
                .build(engine, entity)
            scene.addEntities(intArrayOf(entity))
            entityAddedToScene = true
        } catch (error: Throwable) {
            destroyGeometry()
            throw error
        }
    }

    fun hide() {
        destroyGeometry()
    }

    fun destroy() {
        destroyGeometry()
        materialInstance?.let(engine::destroy)
        materialInstance = null
        material?.let(engine::destroy)
        material = null
    }

    private fun createMaterialInstance(): MaterialInstance {
        val loaded = material ?: Material.Builder()
            .payload(assets.read(MATERIAL_ASSET))
            .build(engine)
            .also { material = it }
        return loaded.createInstance().also { materialInstance = it }
    }

    private fun createGeometry(bounds: AxisAlignedBounds): Pair<VertexBuffer, IndexBuffer> {
        val edges = bounds.edges()
        val vertexCount = edges.size * 2
        val vertices = FloatArray(vertexCount * COMPONENTS_PER_VERTEX)
        val indices = ShortArray(vertexCount)
        var vertexOffset = 0
        var vertexIndex = 0

        for (edge in edges) {
            val color = accentColor ?: when (edge.axis) {
                BoundsAxis.X -> RED
                BoundsAxis.Y -> GREEN
                BoundsAxis.Z -> BLUE
            }
            for (point in listOf(edge.start, edge.end)) {
                vertices[vertexOffset++] = point.x
                vertices[vertexOffset++] = point.y
                vertices[vertexOffset++] = point.z
                vertices[vertexOffset++] = color[0] * ALPHA
                vertices[vertexOffset++] = color[1] * ALPHA
                vertices[vertexOffset++] = color[2] * ALPHA
                vertices[vertexOffset++] = ALPHA
                indices[vertexIndex] = vertexIndex.toShort()
                vertexIndex++
            }
        }

        val vertex = VertexBuffer.Builder()
            .bufferCount(1)
            .vertexCount(vertexCount)
            .attribute(
                VertexBuffer.VertexAttribute.POSITION,
                0,
                VertexBuffer.AttributeType.FLOAT3,
                0,
                VERTEX_STRIDE,
            )
            .attribute(
                VertexBuffer.VertexAttribute.COLOR,
                0,
                VertexBuffer.AttributeType.FLOAT4,
                COLOR_OFFSET,
                VERTEX_STRIDE,
            )
            .build(engine)
        vertexBuffer = vertex
        try {
            val index = IndexBuffer.Builder()
                .indexCount(vertexCount)
                .bufferType(IndexBuffer.Builder.IndexType.USHORT)
                .build(engine)
            indexBuffer = index

            val vertexData = ByteBuffer.allocateDirect(vertices.size * FLOAT_BYTES)
                .order(ByteOrder.nativeOrder())
                .asFloatBuffer()
                .apply {
                    put(vertices)
                    flip()
                }
            val indexData = ByteBuffer.allocateDirect(indices.size * Short.SIZE_BYTES)
                .order(ByteOrder.nativeOrder())
                .asShortBuffer()
                .apply {
                    put(indices)
                    flip()
                }
            vertex.setBufferAt(engine, 0, vertexData)
            index.setBuffer(engine, indexData)
            return vertex to index
        } catch (error: Throwable) {
            destroyGeometry()
            throw error
        }
    }

    private fun destroyGeometry() {
        if (entity != 0) {
            if (entityAddedToScene) scene.removeEntities(intArrayOf(entity))
            engine.destroyEntity(entity)
            entity = 0
            entityAddedToScene = false
        }
        vertexBuffer?.let(engine::destroy)
        vertexBuffer = null
        indexBuffer?.let(engine::destroy)
        indexBuffer = null
    }

}
