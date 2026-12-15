package com.glbvisor.glbvisor.viewer

/** Input captured from gltfio before the asset is normalized for display. */
internal data class PieceInput(
    val entity: Int,
    val parentEntity: Int,
    val name: String?,
    val hasGeometry: Boolean,
    val bounds: AxisAlignedBounds?,
)

internal data class Piece(
    val id: String,
    val entity: Int,
    val name: String,
    val parentId: String?,
    val depth: Int,
    val hasGeometry: Boolean,
    val visible: Boolean,
)

/**
 * Session-only piece tree and visibility state. It has no Android or Filament
 * dependencies so hierarchy and reversible operations can be tested on JVM.
 */
internal class PieceModel private constructor(
    private val inputsByEntity: Map<Int, PieceInput>,
    private val pieces: List<Piece>,
) {
    companion object {
        fun build(loadId: Long, inputs: List<PieceInput>): PieceModel {
            val inputByEntity = inputs.associateBy(PieceInput::entity)
            val renderableEntities = inputs.asSequence()
                .filter(PieceInput::hasGeometry)
                .map(PieceInput::entity)
                .toSet()
            val included = LinkedHashSet<Int>()

            for (entity in inputs.asSequence().map(PieceInput::entity)) {
                if (entity !in renderableEntities) continue
                var current = entity
                val visited = HashSet<Int>()
                while (visited.add(current)) {
                    if (current !in inputByEntity) break
                    included.add(current)
                    val parent = inputByEntity.getValue(current).parentEntity
                    if (parent !in inputByEntity) break
                    current = parent
                }
            }

            val childEntities = included.associateWith { mutableListOf<Int>() }
            for (entity in included) {
                val parent = inputByEntity.getValue(entity).parentEntity
                if (parent in included) childEntities.getValue(parent).add(entity)
            }

            val entityOrder = inputs.map(PieceInput::entity)
            childEntities.values.forEach { children ->
                children.sortBy(entityOrder::indexOf)
            }
            val roots = included.filter { entity ->
                inputByEntity.getValue(entity).parentEntity !in included
            }.sortedBy(entityOrder::indexOf)

            val usedNames = HashSet<String>()
            var unnamedIndex = 0
            fun uniqueName(input: PieceInput): String {
                val original = input.name?.trim()?.takeIf(String::isNotEmpty)
                    ?: "Pieza ${++unnamedIndex}"
                var candidate = original
                var suffix = 2
                while (!usedNames.add(candidate)) {
                    candidate = "$original (${suffix++})"
                }
                return candidate
            }

            val rows = mutableListOf<Piece>()
            val visited = HashSet<Int>()
            fun append(entity: Int, parentId: String?, depth: Int) {
                if (!visited.add(entity)) return
                val input = inputByEntity.getValue(entity)
                val id = "$loadId:$entity"
                val name = uniqueName(input)
                rows.add(
                    Piece(
                        id = id,
                        entity = entity,
                        name = name,
                        parentId = parentId,
                        depth = depth,
                        hasGeometry = input.hasGeometry,
                        visible = true,
                    ),
                )
                childEntities.getValue(entity).forEach { child ->
                    append(child, id, depth + 1)
                }
            }
            roots.forEach { append(it, null, 0) }
            included.filterNot(visited::contains).sortedBy(entityOrder::indexOf)
                .forEach { append(it, null, 0) }
            return PieceModel(inputByEntity, rows)
        }
    }

    private val pieceById = pieces.associateBy(Piece::id)
    private val idByEntity = pieces.associate { it.entity to it.id }
    private val childrenById = pieces.groupBy(Piece::parentId)
    private val visibleByEntity = pieces.asSequence()
        .filter(Piece::hasGeometry)
        .associate { it.entity to true }
        .toMutableMap()
    private var isolationSnapshot: Map<Int, Boolean>? = null
    private var isolatedPieceId: String? = null

    val geometricPieceCount: Int
        get() = visibleByEntity.size

    val visibleGeometryCount: Int
        get() = visibleByEntity.values.count { it }

    val hasHiddenPieces: Boolean
        get() = visibleGeometryCount < geometricPieceCount

    val isIsolated: Boolean
        get() = isolationSnapshot != null

    val isolatedId: String?
        get() = isolatedPieceId

    fun allPieces(): List<Piece> {
        val subtreeVisibility = HashMap<String, Boolean>(pieces.size)
        pieces.asReversed().forEach { piece ->
            val ownVisible = !piece.hasGeometry || visibleByEntity[piece.entity] == true
            val descendantsVisible = childrenById[piece.id].orEmpty()
                .all { subtreeVisibility[it.id] == true }
            subtreeVisibility[piece.id] = ownVisible && descendantsVisible
        }
        return pieces.map { piece ->
            piece.copy(visible = subtreeVisibility[piece.id] == true)
        }
    }

    fun findPiece(id: String): Piece? = pieceById[id]?.let { piece ->
        piece.copy(visible = isVisible(id))
    }

    fun pieceIdForEntity(entity: Int): String? = idByEntity[entity]

    fun boundsFor(id: String): AxisAlignedBounds? {
        if (id !in pieceById) return null
        return ModelBounds.union(
            geometryEntities(id).mapNotNull { entity ->
                inputsByEntity[entity]?.bounds
            },
        )
    }

    fun geometryEntityIdsFor(id: String): List<Int> =
        if (id in pieceById) geometryEntities(id) else emptyList()

    fun isVisible(id: String): Boolean {
        if (id !in pieceById) return false
        val geometry = geometryEntities(id)
        return geometry.isNotEmpty() && geometry.all { visibleByEntity[it] == true }
    }

    fun visibilityByEntity(): Map<Int, Boolean> = visibleByEntity.toMap()

    /** Applies visibility to the piece and all geometric descendants. */
    fun setVisible(id: String, visible: Boolean): Boolean {
        if (id !in pieceById) return false
        val entities = geometryEntities(id)
        if (entities.isEmpty()) return false
        entities.forEach { visibleByEntity[it] = visible }
        return true
    }

    /**
     * Shows the selected subtree and hides everything else. Re-isolating a
     * different row keeps the original snapshot until isolation is cleared.
     */
    fun isolate(id: String): Boolean {
        if (id !in pieceById) return false
        val target = geometryEntities(id)
        if (target.isEmpty()) return false
        if (isolationSnapshot == null) isolationSnapshot = visibleByEntity.toMap()
        val selected = target.toSet()
        visibleByEntity.keys.forEach { entity ->
            visibleByEntity[entity] = entity in selected
        }
        isolatedPieceId = id
        return true
    }

    fun clearIsolation(): Boolean {
        val snapshot = isolationSnapshot ?: return false
        visibleByEntity.putAll(snapshot)
        isolationSnapshot = null
        isolatedPieceId = null
        return true
    }

    fun reset() {
        visibleByEntity.keys.forEach { visibleByEntity[it] = true }
        isolationSnapshot = null
        isolatedPieceId = null
    }

    private fun geometryEntities(id: String): List<Int> {
        val result = mutableListOf<Int>()
        val pending = ArrayDeque<String>().apply { add(id) }
        while (pending.isNotEmpty()) {
            val current = pending.removeFirst()
            val piece = pieceById[current] ?: continue
            if (piece.hasGeometry) result.add(piece.entity)
            childrenById[current].orEmpty().forEach { pending.add(it.id) }
        }
        return result
    }
}

/** Retains the first pose while focus moves between different pieces. */
internal class PieceCameraState {
    private var originalPose: CameraController.Pose? = null

    val isFocused: Boolean
        get() = originalPose != null

    fun focusFrom(current: CameraController.Pose): CameraController.Pose {
        return originalPose ?: current.also { originalPose = it }
    }

    fun takeRestorePose(): CameraController.Pose? {
        val pose = originalPose
        originalPose = null
        return pose
    }
}
