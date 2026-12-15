# Reglas R8/ProGuard de GLBVisor.
#
# Filament, gltfio y filament-utils usan JNI y nombres de clase desde C++.
# Sin estas reglas, un build con minificacion puede romper el motor 3D.

-keep class com.google.android.filament.** { *; }
-keep class com.google.android.filament.gltfio.** { *; }
-keep class com.google.android.filament.utils.** { *; }

# Preserva anotaciones y metadatos de Kotlin usados por el enlace y la
# introspeccion de clases.
-keepattributes *Annotation*,InnerClasses,EnclosingMethod
-keep class kotlin.Metadata { *; }

# Mantiene los metodos nativos y sus clases contenedoras.
-keepclasseswithmembernames class * {
    native <methods>;
}

# Punto de entrada del plugin local.
-keep class com.glbvisor.glbvisor.viewer.GlbVisorViewerPlugin { *; }
-keep class com.glbvisor.glbvisor.viewer.GlbVisorViewerPlugin$* { *; }
