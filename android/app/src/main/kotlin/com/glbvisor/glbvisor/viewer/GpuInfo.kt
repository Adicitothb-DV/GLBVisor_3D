package com.glbvisor.glbvisor.viewer

import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES20
import android.util.Log

/**
 * Nombre real de la GPU y version de OpenGL ES, leidos de un contexto EGL
 * temporal. Sirve para saber si el ubershader de gltfio falla en esa GPU.
 *
 * Nunca se lanza una excepcion hacia afuera: si el contexto temporal no se
 * puede crear, devuelve "no disponible".
 */
internal object GpuInfo {
    private const val TAG = "GlbVisor"
    private const val EGL_OPENGL_ES3_BIT_KHR = 0x0040

    fun describe(): String {
        var display: EGLDisplay = EGL14.EGL_NO_DISPLAY
        var context: EGLContext = EGL14.EGL_NO_CONTEXT
        var surface: EGLSurface = EGL14.EGL_NO_SURFACE
        try {
            display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            if (display == EGL14.EGL_NO_DISPLAY) return "GPU: EGL sin pantalla"

            val version = IntArray(2)
            if (!EGL14.eglInitialize(display, version, 0, version, 1)) {
                return "GPU: eglInitialize fallo (0x${Integer.toHexString(EGL14.eglGetError())})"
            }

            val configs = arrayOfNulls<EGLConfig>(1)
            val configCount = IntArray(1)
            val attributes = intArrayOf(
                EGL14.EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT_KHR,
                EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT,
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_NONE,
            )
            if (!EGL14.eglChooseConfig(display, attributes, 0, configs, 0, 1, configCount, 0) ||
                configCount[0] == 0
            ) {
                return "GPU: sin config EGL ES3"
            }
            val config = configs[0] ?: return "GPU: sin config EGL ES3"

            val contextAttributes = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE)
            context = EGL14.eglCreateContext(
                display,
                config,
                EGL14.EGL_NO_CONTEXT,
                contextAttributes,
                0,
            )
            if (context == EGL14.EGL_NO_CONTEXT) return "GPU: eglCreateContext fallo"

            val surfaceAttributes = intArrayOf(
                EGL14.EGL_WIDTH, 1,
                EGL14.EGL_HEIGHT, 1,
                EGL14.EGL_NONE,
            )
            surface = EGL14.eglCreatePbufferSurface(display, config, surfaceAttributes, 0)
            if (surface == EGL14.EGL_NO_SURFACE) return "GPU: pbuffer fallo"

            if (!EGL14.eglMakeCurrent(display, surface, surface, context)) {
                return "GPU: eglMakeCurrent fallo"
            }
            val renderer = GLES20.glGetString(GLES20.GL_RENDERER) ?: "—"
            val glVersion = GLES20.glGetString(GLES20.GL_VERSION) ?: "—"
            return "$renderer · $glVersion"
        } catch (error: Throwable) {
            Log.w(TAG, "No se pudo leer la GPU", error)
            return "GPU: ${error.javaClass.simpleName}: ${error.message ?: "sin mensaje"}"
        } finally {
            try {
                if (display != EGL14.EGL_NO_DISPLAY) {
                    EGL14.eglMakeCurrent(
                        display,
                        EGL14.EGL_NO_SURFACE,
                        EGL14.EGL_NO_SURFACE,
                        EGL14.EGL_NO_CONTEXT,
                    )
                    if (surface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, surface)
                    if (context != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, context)
                    EGL14.eglTerminate(display)
                }
            } catch (_: Throwable) {
                // Limpieza best effort.
            }
        }
    }
}
