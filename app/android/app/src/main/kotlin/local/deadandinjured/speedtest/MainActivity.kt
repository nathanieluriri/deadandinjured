package local.deadandinjured.speedtest

import android.app.ActivityManager
import android.content.Context
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.GLES20
import android.os.Build
import android.os.Bundle
import android.os.Debug
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "phone").setMethodCallHandler { call, result ->
            fun later(work: () -> Any?) {
                thread {
                    val answer = runCatching(work).getOrNull()
                    runOnUiThread { result.success(answer) }
                }
            }
            when (call.method) {
                "age" -> result.success(SystemClock.elapsedRealtime() - Process.getStartElapsedRealtime())
                "about" -> {
                    @Suppress("DEPRECATION")
                    val hz = windowManager.defaultDisplay.refreshRate.toDouble()
                    val auto = intent.getBooleanExtra("auto", false)
                    later { about(hz, auto) }
                }
                "memory" -> later { memory() }
                else -> result.notImplemented()
            }
        }
    }

    private fun about(hz: Double, auto: Boolean): Map<String, Any?> {
        val ram = ActivityManager.MemoryInfo()
        (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(ram)
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        return mapOf(
            "phone" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "android" to Build.VERSION.RELEASE,
            "ram" to ram.totalMem / 1e9,
            "cores" to Runtime.getRuntime().availableProcessors(),
            "bits" to if (Process.is64Bit()) 64 else 32,
            "hz" to hz,
            "gpu" to gpu(),
            "engine" to engine(),
            "saver" to power.isPowerSaveMode,
            "auto" to auto,
        )
    }

    // Megabytes, and how many of them are graphics.
    private fun memory(): Map<String, Any?> {
        val info = Debug.MemoryInfo()
        Debug.getMemoryInfo(info)
        fun mb(name: String) = (info.getMemoryStat(name)?.toDoubleOrNull() ?: 0.0) / 1024
        return mapOf("total" to mb("summary.total-pss"), "graphics" to mb("summary.graphics"))
    }

    private fun gpu(): String? {
        val display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        val version = IntArray(2)
        if (!EGL14.eglInitialize(display, version, 0, version, 1)) return null
        val want = intArrayOf(
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT, EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        EGL14.eglChooseConfig(display, want, 0, configs, 0, 1, IntArray(1), 0)
        val config = configs[0] ?: return null
        val context = EGL14.eglCreateContext(
            display, config, EGL14.EGL_NO_CONTEXT,
            intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0,
        )
        val surface = EGL14.eglCreatePbufferSurface(
            display, config, intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0,
        )
        EGL14.eglMakeCurrent(display, surface, surface, context)
        val name = GLES20.glGetString(GLES20.GL_RENDERER)
        EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
        EGL14.eglDestroySurface(display, surface)
        EGL14.eglDestroyContext(display, context)
        return name
    }

    // Flutter only says which graphics system it chose in its own log line.
    private fun engine(): String? {
        val log = ProcessBuilder("logcat", "-d", "-s", "flutter").redirectErrorStream(true).start()
        val line = log.inputStream.bufferedReader().useLines { all -> all.lastOrNull { "rendering backend" in it } }
        return line?.substringAfterLast('(')?.substringBefore(')')
    }
}
