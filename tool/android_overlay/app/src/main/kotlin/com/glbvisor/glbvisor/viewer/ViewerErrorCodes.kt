package com.glbvisor.glbvisor.viewer

/**
 * Codigos de error estables que viajan a Dart. No cambiar sin actualizar
 * `lib/features/viewer/data/filament_channel.dart`.
 */
internal object ViewerErrorCodes {
    const val LOAD_FAILED = "load_failed"
    const val UNSUPPORTED_EXTENSION = "unsupported_extension"
    const val OUT_OF_MEMORY = "out_of_memory"
    const val ENGINE_ERROR = "engine_error"
    const val LOAD_CANCELLED = "load_cancelled"
    const val INVALID_ARGS = "invalid_args"
    const val PIECE_FAILED = "piece_failed"

    // Validacion del contenedor GLB y lectura del archivo.
    const val NOT_GLB = "not_glb"
    const val UNSUPPORTED_VERSION = "unsupported_version"
    const val TRUNCATED = "truncated"
    const val TOO_LARGE = "too_large"
    const val READ_FAILED = "read_failed"
    const val MODEL_INFO_FAILED = "model_info_failed"
    const val CAPTURE_FAILED = "capture_failed"
    const val THUMBNAIL_FAILED = "thumbnail_failed"
    const val APP_INFO_FAILED = "app_info_failed"
    const val REPOSITORY_FAILED = "repository_failed"
}
