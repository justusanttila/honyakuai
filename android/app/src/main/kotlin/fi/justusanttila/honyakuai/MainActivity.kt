package fi.justusanttila.honyakuai

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * Runs HonyakuAI on one Flutter engine that outlives the activity.
 *
 * A translation run lives in Dart. By default the engine belongs to this
 * activity, so when Android destroys the activity in the background (to
 * save memory, or with "Don't keep activities") the run would stop with
 * it, even while the background work service keeps the process alive.
 * The engine is kept in [FlutterEngineCache] instead; a new activity
 * attaches to the running engine and finds the run where it is.
 */
class MainActivity : FlutterActivity() {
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

    private companion object {
        const val ENGINE_ID = "honyakuai_main"
    }
}
