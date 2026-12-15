package com.glbvisor.glbvisor.viewer

import com.google.android.filament.Engine
import com.google.android.filament.EntityManager
import com.google.android.filament.MaterialInstance
import com.google.android.filament.Scene
import com.google.android.filament.gltfio.AssetLoader
import com.google.android.filament.gltfio.Animator
import com.google.android.filament.gltfio.FilamentAsset
import com.google.android.filament.gltfio.ResourceLoader
import com.google.android.filament.gltfio.UbershaderProvider
import java.nio.ByteBuffer

/** Error de carga con un codigo estable para Dart. */
internal class ModelLoadException(val code: String, override val message: String) : Exception(message)

/**
 * Datos del modelo para el panel de diagnostico. Las cajas estan en el espacio
 * del nodo raiz del asset, que es donde se aplica la escala de encuadre.
 */
internal data class ModelStats(
    val entities: Int = 0,
    val renderables: Int = 0,
    val sceneEntities: Int = 0,
    val boxBefore: String? = null,
    val boxAfter: String? = null,
    val bounds: AxisAlignedBounds? = null,
    val transformApplied: Boolean = false,
    val loadProgress: Float = 0f,
    /** Datos por renderable: capa, culling, primitivas y material. */
    val renderableDetail: String? = null,
    /** Materiales que el motor tiene compilados. */
    val materialCount: Int = 0,
)

internal data class ModelAnimation(
    val index: Int,
    val name: String,
    val durationSeconds: Float,
)

/**
 * Carga un GLB con gltfio, normaliza su escala y libera el modelo anterior.
 *
 * Todas las llamadas (excepto la lectura del archivo) deben ocurrir en el hilo
 * de render: gltfio y Filament no son seguros entre hilos.
 */
internal class ModelLoader(private val engine: Engine, private val scene: Scene) {
    private data class ClayMaterialBinding(
        val renderableInstance: Int,
        val primitiveIndex: Int,
        val original: MaterialInstance,
        val clay: MaterialInstance,
    )

    private val materialProvider = UbershaderProvider(engine)
    private val assetLoader = AssetLoader(engine, materialProvider, EntityManager.get())
    private val resourceLoader = ResourceLoader(engine)

    private var asset: FilamentAsset? = null
    private var animator: Animator? = null
    private var animations: List<ModelAnimation> = emptyList()
    private var sourceBuffer: ByteBuffer? = null
    private var sourceDataReleased = true
    private var loading = false
    private var resourceLoadStarted = false
    private var stats = ModelStats()
    private var clayMaterialBindings: List<ClayMaterialBinding>? = null
    private var pieces: PieceModel? = null
    private var pieceLoadId = 0L

    val isLoading: Boolean
        get() = loading

    val modelStats: ModelStats
        get() = stats

    val rootEntity: Int?
        get() = asset?.root

    val modelAnimations: List<ModelAnimation>
        get() = animations

    val modelAnimator: Animator?
        get() = animator

    val pieceModel: PieceModel?
        get() = pieces

    /**
     * Crea el asset y arranca la carga asincrona de buffers y texturas.
     * No bloquea: el progreso se consulta en [updateLoad].
     */
    fun beginLoad(buffer: ByteBuffer) {
        destroyCurrent()
        stats = ModelStats()
        val created = try {
            assetLoader.createAsset(buffer)
        } catch (error: OutOfMemoryError) {
            throw ModelLoadException(
                ViewerErrorCodes.OUT_OF_MEMORY,
                "No hay memoria suficiente para cargar el modelo.",
            )
        } ?: throw ModelLoadException(
            ViewerErrorCodes.LOAD_FAILED,
            "El archivo no es un GLB valido o usa una funcion no soportada.",
        )

        asset = created
        sourceBuffer = buffer
        scene.addEntities(created.entities)
        stats = stats.copy(
            entities = created.entities.size,
            renderables = created.renderableEntities.size,
            sceneEntities = scene.entityCount,
        )

        val started = try {
            resourceLoader.asyncBeginLoad(created)
        } catch (error: OutOfMemoryError) {
            try {
                resourceLoader.asyncCancelLoad()
                resourceLoadStarted = true
            } catch (_: Throwable) {
                // El motor se destruye igualmente abajo.
            }
            destroyCurrent()
            throw ModelLoadException(
                ViewerErrorCodes.OUT_OF_MEMORY,
                "No hay memoria suficiente para cargar el modelo.",
            )
        } catch (error: Throwable) {
            try {
                resourceLoader.asyncCancelLoad()
                resourceLoadStarted = true
            } catch (_: Throwable) {
                // El asset se destruye igualmente abajo.
            }
            destroyCurrent()
            throw error
        }
        if (!started) {
            try {
                resourceLoader.asyncCancelLoad()
                resourceLoadStarted = true
            } catch (_: Throwable) {
                // El asset se destruye igualmente abajo.
            }
            destroyCurrent()
            throw ModelLoadException(
                ViewerErrorCodes.LOAD_FAILED,
                "El GLB referencia recursos que no se pueden cargar.",
            )
        }
        sourceDataReleased = false
        resourceLoadStarted = true
        loading = true
    }

    /**
     * Avanza la carga asincrona. Devuelve true cuando el modelo ya esta listo.
     * Si algo falla, lanza [ModelLoadException].
     */
    fun updateLoad(): Boolean {
        if (!loading) return false
        resourceLoader.asyncUpdateLoad()
        val progress = resourceLoader.asyncGetLoadProgress()
        if (progress > stats.loadProgress) stats = stats.copy(loadProgress = progress)
        if (progress < 1f) return false

        loading = false
        val current = asset ?: throw ModelLoadException(
            ViewerErrorCodes.LOAD_FAILED,
            "El modelo se libero durante la carga.",
        )
        val currentAnimator: Animator
        val discoveredAnimations: List<ModelAnimation>
        try {
            currentAnimator = current.instance.animator
            val animationCount = currentAnimator.animationCount
            val collected = ArrayList<ModelAnimation>(animationCount)
            for (index in 0 until animationCount) {
                val duration = currentAnimator.getAnimationDuration(index)
                if (!duration.isFinite() || duration < 0f) {
                    throw ModelLoadException(
                        ViewerErrorCodes.LOAD_FAILED,
                        "La duración de la animación ${index + 1} no es válida.",
                    )
                }
                val animationName: String? = currentAnimator.getAnimationName(index)
                collected.add(
                    ModelAnimation(
                        index = index,
                        name = animationName?.takeIf(String::isNotBlank)
                            ?: "Animación ${index + 1}",
                        durationSeconds = duration,
                    ),
                )
            }
            discoveredAnimations = collected
        } catch (error: Throwable) {
            destroyCurrent()
            throw error
        }
        animator = currentAnimator
        animations = discoveredAnimations
        // Primero se sueltan los datos de origen, despues se mide el modelo.
        current.releaseSourceData()
        sourceBuffer = null
        sourceDataReleased = true
        resourceLoader.evictResourceData()
        resourceLoadStarted = false
        stats = stats.copy(
            loadProgress = 1f,
            entities = current.entities.size,
            renderables = current.renderableEntities.size,
            sceneEntities = scene.entityCount,
        )
        buildPieces(current)
        normalize(current)
        describeRenderables(current)
        return true
    }

    /**
     * Apaga o enciende el culling de todos los renderables del modelo.
     * Si el problema es de geometria, con culling apagado se veria la cara
     * interior; si no cambia nada, el problema no esta en el descarte. */
    fun setCullingEnabled(enabled: Boolean) {
        val current = asset ?: return
        val manager = engine.renderableManager
        for (entity in current.renderableEntities) {
            if (!manager.hasComponent(entity)) continue
            val instance = manager.getInstance(entity)
            if (instance == 0) continue
            manager.setCulling(instance, enabled)
        }
    }

    /**
     * Replaces material instances with neutral, map-free copies. The original
     * instances remain untouched so switching back does not reload the asset.
     */
    fun setClayMode(enabled: Boolean) {
        if (enabled) {
            if (clayMaterialBindings != null) return
            val current = asset ?: throw IllegalStateException("No hay un modelo listo.")
            val manager = engine.renderableManager
            val bindings = mutableListOf<ClayMaterialBinding>()
            try {
                for (entity in current.renderableEntities) {
                    if (!manager.hasComponent(entity)) continue
                    val renderable = manager.getInstance(entity)
                    if (renderable == 0) continue
                    for (primitiveIndex in 0 until manager.getPrimitiveCount(renderable)) {
                        val original = manager.getMaterialInstanceAt(renderable, primitiveIndex)
                        val material = original.material
                        check(material.hasParameter("baseColorFactor")) {
                            "El material no admite color base."
                        }
                        val clay = MaterialInstance.duplicate(original)
                        val binding = ClayMaterialBinding(
                            renderable,
                            primitiveIndex,
                            original,
                            clay,
                        )
                        bindings.add(binding)
                        clay.setParameter("baseColorFactor", 0.5f, 0.5f, 0.5f, 1f)
                        for (parameter in CLAY_TEXTURE_INDEX_PARAMETERS) {
                            if (material.hasParameter(parameter)) {
                                clay.setParameter(parameter, -1)
                            }
                        }
                        if (material.hasParameter("metallicFactor")) {
                            clay.setParameter("metallicFactor", 0f)
                        }
                        if (material.hasParameter("roughnessFactor")) {
                            clay.setParameter("roughnessFactor", 1f)
                        }
                        if (material.hasParameter("emissiveFactor")) {
                            clay.setParameter("emissiveFactor", 0f, 0f, 0f)
                        }
                        manager.setMaterialInstanceAt(renderable, primitiveIndex, clay)
                    }
                }
                check(bindings.isNotEmpty()) { "El modelo no contiene materiales editables." }
                clayMaterialBindings = bindings
            } catch (error: Throwable) {
                for (binding in bindings.asReversed()) {
                    manager.setMaterialInstanceAt(
                        binding.renderableInstance,
                        binding.primitiveIndex,
                        binding.original,
                    )
                    engine.destroyMaterialInstance(binding.clay)
                }
                throw error
            }
        } else {
            restoreClayMaterials()
        }
    }

    private fun restoreClayMaterials() {
        val bindings = clayMaterialBindings ?: return
        val manager = engine.renderableManager
        for (binding in bindings) {
            manager.setMaterialInstanceAt(
                binding.renderableInstance,
                binding.primitiveIndex,
                binding.original,
            )
        }
        for (binding in bindings) {
            engine.destroyMaterialInstance(binding.clay)
        }
        clayMaterialBindings = null
    }

    /**
     * Foto por renderable. "vis" del View no es fiable en esta version, asi que
     * se informa lo que si se puede comprobar: componente, capa, culling,
     * primitivas y nombre del material. */
    private fun describeRenderables(current: FilamentAsset) {
        val manager = engine.renderableManager
        val entities = current.renderableEntities
        val parts = entities.take(3).mapIndexed { index, entity ->
            if (!manager.hasComponent(entity)) {
                "$index:sin componente"
            } else {
                val instance = manager.getInstance(entity)
                if (instance == 0) {
                    "$index:sin instancia"
                } else {
                    val primitives = manager.getPrimitiveCount(instance)
                    val material = try {
                        manager.getMaterialInstanceAt(instance, 0)?.name ?: "?"
                    } catch (error: Throwable) {
                        "error"
                    }
                    "$index:capa 0x${Integer.toHexString(manager.getLayerMask(instance))} " +
                        "cull ${if (manager.isCullingEnabled(instance)) 1 else 0} " +
                        "prim $primitives mat $material"
                }
            }
        }
        val extra = if (entities.size > 3) " (+${entities.size - 3})" else ""
        stats = stats.copy(
            renderableDetail = if (parts.isEmpty()) "ninguno" else parts.joinToString(" · ") + extra,
            materialCount = try {
                engine.materialCount
            } catch (_: Throwable) {
                0
            },
        )
    }

    /** Libera el modelo actual (entidades, texturas y buffers de GPU). */
    fun destroyCurrent() {
        animator = null
        animations = emptyList()
        pieces = null
        val current = asset ?: return
        restoreClayMaterials()
        if (loading) {
            try {
                resourceLoader.asyncCancelLoad()
            } catch (_: Throwable) {
                // El asset se destruye igualmente abajo.
            }
            loading = false
        }
        if (resourceLoadStarted) {
            resourceLoader.evictResourceData()
            resourceLoadStarted = false
        }
        if (!sourceDataReleased) {
            current.releaseSourceData()
            sourceDataReleased = true
        }
        try {
            scene.removeEntities(current.entities)
        } catch (_: Throwable) {
            // La escena puede estar ya destruida.
        }
        assetLoader.destroyAsset(current)
        asset = null
        sourceBuffer = null
    }

    fun destroy() {
        destroyCurrent()
        resourceLoader.destroy()
        assetLoader.destroy()
        materialProvider.destroy()
    }

    /**
     * Escala y centra el modelo para que su esfera envolvente tenga radio 1.
     * Asi la camara y el near/far sirven para modelos diminutos o enormes.
     */
    private fun normalize(current: FilamentAsset) {
        val bounds = calculateBounds(current) ?: return
        val min = floatArrayOf(bounds.min.x, bounds.min.y, bounds.min.z)
        val max = floatArrayOf(bounds.max.x, bounds.max.y, bounds.max.z)
        stats = stats.copy(
            bounds = bounds,
            boxBefore = "min ${formatVec(min)} max ${formatVec(max)}",
        )

        val center = floatArrayOf(bounds.center.x, bounds.center.y, bounds.center.z)
        val half = bounds.halfExtent
        val matrix = ViewerFraming.modelMatrix(center, half) ?: return
        val scale = matrix[0]
        stats = stats.copy(
            boxAfter = "min ${formatVec(FloatArray(3) { (min[it] - center[it]) * scale })} " +
                "max ${formatVec(FloatArray(3) { (max[it] - center[it]) * scale })}",
        )

        val transforms = engine.transformManager
        var instance = transforms.getInstance(current.root)
        if (instance == 0) {
            transforms.create(current.root)
            instance = transforms.getInstance(current.root)
        }
        if (instance == 0) return
        transforms.setTransform(instance, matrix)
        stats = stats.copy(transformApplied = true)
    }

    private fun calculateBounds(current: FilamentAsset): AxisAlignedBounds? {
        val renderables = engine.renderableManager
        val transforms = engine.transformManager
        val nodeBounds = current.renderableEntities.asList().mapNotNull { entity ->
            if (!renderables.hasComponent(entity)) return@mapNotNull null
            val renderable = renderables.getInstance(entity)
            val transform = transforms.getInstance(entity)
            if (renderable == 0 || transform == 0) return@mapNotNull null

            val box = renderables.getAxisAlignedBoundingBox(renderable)
            ModelBounds.transform(
                min = box.getMin(FloatArray(3)),
                max = box.getMax(FloatArray(3)),
                worldTransform = transforms.getWorldTransform(transform, FloatArray(16)),
            )
        }
        return ModelBounds.union(nodeBounds)
    }

    private fun buildPieces(current: FilamentAsset) {
        val transforms = engine.transformManager
        val renderables = engine.renderableManager
        val geometryEntities = current.renderableEntities.toSet()
        val inputs = current.entities.map { entity ->
            val transformInstance = transforms.getInstance(entity)
            val parent = if (transformInstance == 0) {
                0
            } else {
                transforms.getParent(transformInstance)
            }
            val bounds = if (entity in geometryEntities && transformInstance != 0 &&
                renderables.hasComponent(entity)
            ) {
                val renderable = renderables.getInstance(entity)
                if (renderable == 0) {
                    null
                } else {
                    val box = renderables.getAxisAlignedBoundingBox(renderable)
                    ModelBounds.transform(
                        min = box.getMin(FloatArray(3)),
                        max = box.getMax(FloatArray(3)),
                        worldTransform = transforms.getWorldTransform(
                            transformInstance,
                            FloatArray(16),
                        ),
                    )
                }
            } else {
                null
            }
            PieceInput(
                entity = entity,
                parentEntity = parent,
                name = current.getName(entity),
                hasGeometry = entity in geometryEntities,
                bounds = bounds,
            )
        }
        pieces = PieceModel.build(++pieceLoadId, inputs)
    }

    private companion object {
        val CLAY_TEXTURE_INDEX_PARAMETERS = arrayOf(
            "baseColorIndex",
            "normalIndex",
            "metallicRoughnessIndex",
            "aoIndex",
            "emissiveIndex",
            "clearCoatIndex",
            "clearCoatRoughnessIndex",
            "clearCoatNormalIndex",
            "sheenColorIndex",
            "sheenRoughnessIndex",
            "volumeThicknessIndex",
            "transmissionIndex",
            "specularIndex",
            "specularColorIndex",
        )
    }
}
