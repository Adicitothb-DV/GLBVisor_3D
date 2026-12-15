# Wireframe en Filament 1.81.2

## Resultado de la investigación

- `DebugRegistry` es un registro de propiedades de diagnóstico nombradas y registradas por Filament; su API nativa no define un modo genérico de dibujar polígonos como líneas. `Engine.java` del binding Android tampoco expone un `getDebugRegistry()`.
- `gltfio::FilamentAsset::getWireframe()` sí existe en la API C++, pero su documentación lo describe como un renderable perezoso de cajas delimitadoras de la jerarquía, no como las aristas de los triángulos. La implementación recorre cada renderable y genera 8 vértices y 24 índices de líneas por caja. `FilamentAsset.java` no expone ese método.
- No se encontró una opción de wireframe en los bindings Android de `View` ni un índice de aristas glTF que gltfio exponga para reutilizar sin procesar la geometría. Crear una visualización de aristas requeriría construir buffers/malla adicionales o derivar topología; no es una ruta directa y ligera suficientemente fiable para este prompt.
- El binding Android de Filament 1.81.2 sí expone `MaterialInstance.duplicate`, `MaterialInstance.setParameter`, `Material.hasParameter`, `FilamentInstance.getMaterialInstances` y `RenderableManager.setMaterialInstanceAt`. El proveedor gltfio incluido con Filament usa índices `baseColorIndex`, `normalIndex`, `metallicRoughnessIndex`, `aoIndex` y `emissiveIndex` para los mapas PBR, y provee índices opcionales para extensiones.

## Decisión de implementación

Se ofrece «Sin texturas (arcilla)» en vez de «Wireframe». Para cada primitiva se duplica su instancia de material, se fuerza un color base gris, se desactivan los índices de mapas disponibles y se neutralizan metalicidad, rugosidad y emisión cuando el material expone esos parámetros. «Normal» vuelve a asociar las instancias originales y destruye las copias; no se recarga ni se duplica la geometría. Las copias también se liberan al reemplazar o destruir el asset.

## Fuentes de Filament

- [FilamentAsset.h (v1.81.2)](https://github.com/google/filament/blob/v1.81.2/libs/gltfio/include/gltfio/FilamentAsset.h)
- [Wireframe.cpp (v1.81.2)](https://github.com/google/filament/blob/v1.81.2/libs/gltfio/src/Wireframe.cpp)
- [DebugRegistry.h (v1.81.2)](https://github.com/google/filament/blob/v1.81.2/filament/include/filament/DebugRegistry.h)
- [View.java (v1.81.2)](https://github.com/google/filament/blob/v1.81.2/android/filament-android/src/main/java/com/google/android/filament/View.java)
- [FilamentAsset.java (v1.81.2)](https://github.com/google/filament/blob/v1.81.2/android/gltfio-android/src/main/java/com/google/android/filament/gltfio/FilamentAsset.java)
- [MaterialInstance.java (v1.81.2)](https://github.com/google/filament/blob/v1.81.2/android/filament-android/src/main/java/com/google/android/filament/MaterialInstance.java)
- [RenderableManager.java (v1.81.2)](https://github.com/google/filament/blob/v1.81.2/android/filament-android/src/main/java/com/google/android/filament/RenderableManager.java)
- [UbershaderProvider.cpp (v1.81.2)](https://github.com/google/filament/blob/v1.81.2/libs/gltfio/src/UbershaderProvider.cpp)
