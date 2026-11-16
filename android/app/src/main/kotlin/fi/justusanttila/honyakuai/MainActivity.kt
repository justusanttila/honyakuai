package fi.justusanttila.honyakuai

import android.content.Context
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Runs HonyakuAI on one Flutter engine that outlives the activity.
 *
 * A translation run lives in Dart. By default the engine belongs to this
 * activity, so when Android destroys the activity in the background (to
 * save memory, or with "Don't keep activities") the run would stop with
 * it, even while the background work service keeps the process alive.
 * The engine is kept in [FlutterEngineCache] instead; a new activity
 * attaches to the running engine and finds the run where it is.
 *
 * The full view reader can also take the volume buttons to turn pages.
 * Flutter never sees them, so they are caught here while Dart asks for
 * them (lib/core/platform/volume_keys.dart) and the volume stays as it is.
 */
class MainActivity : FlutterActivity() {
    private var volumeChannel: MethodChannel? = null

    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE_ID)?.let { return it }
        val engine = FlutterEngine(context.applicationContext)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault(),
        )
        cache.put(ENGINE_ID, engine)
        return engine
    }

    // The engine stays when the activity goes; the process ending ends it.
    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VOLUME_CHANNEL,
        )
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setEnabled" -> {
                    volumeKeysTaken = call.arguments == true
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        volumeChannel = channel
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        volumeChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val direction = when (event.keyCode) {
            KeyEvent.KEYCODE_VOLUME_DOWN -> 1
            KeyEvent.KEYCODE_VOLUME_UP -> -1
            else -> 0
        }
        val channel = volumeChannel
        if (direction != 0 && volumeKeysTaken && channel != null) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                channel.invokeMethod("press", direction)
            }
            // Down, repeats and up are all kept from the system.
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    private companion object {
        const val ENGINE_ID = "honyakuai_main"
        const val VOLUME_CHANNEL = "honyakuai/volume_keys"

        // Kept with the engine rather than the activity: a new activity
        // attached to the running engine still knows the reader holds them.
        var volumeKeysTaken = false
    }
}
