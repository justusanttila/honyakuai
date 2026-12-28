package dev.anttila.honyakuai

import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.KeyEvent
import android.view.View
import android.view.WindowInsets
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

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
 *
 * Flutter can also miss the keyboard closing: its keyboard animation sync
 * holds back inset updates while an animation runs, and when that
 * animation is cut short (the app going to the background, the keyboard
 * closed mid-animation) the closed state never reaches Dart. The page then
 * keeps a blank keyboard-sized space at the bottom until a restart. So
 * after every inset change, and when the app comes back, the activity
 * checks again once things settle and hands the real insets to Flutter
 * whenever the keyboard is hidden.
 *
 * Only one activity at a time may show the engine. Tapping the background
 * work notification starts the launcher intent in a new task (the activity
 * has no task affinity), so a second activity opens and takes the engine
 * over while the first stays behind with nothing to draw. Swiping back
 * from the new one then left the old one on screen, black. So a new
 * activity finishes any older one once it has the engine.
 */
class MainActivity : FlutterActivity() {
    private var volumeChannel: MethodChannel? = null
    private val keyboardCheck = Runnable { syncHiddenKeyboard() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val older = current?.get()
        if (older != null && older !== this && !older.isFinishing) {
            // Its own task goes with it, so recents keep one HonyakuAI.
            replacedAt = SystemClock.elapsedRealtime()
            if (older.taskId == taskId) older.finish() else older.finishAndRemoveTask()
        }
        current = WeakReference(this)
        // The content frame sees every inset change before the Flutter view,
        // even the ones Flutter's keyboard sync holds back.
        findViewById<View>(android.R.id.content)
            ?.setOnApplyWindowInsetsListener { view, insets ->
                scheduleKeyboardCheck()
                view.onApplyWindowInsets(insets)
            }
    }

    override fun onResume() {
        super.onResume()
        scheduleKeyboardCheck()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) scheduleKeyboardCheck()
    }

    override fun onDestroy() {
        window.decorView.removeCallbacks(keyboardCheck)
        if (current?.get() === this) current = null
        super.onDestroy()
    }

    /** Checks once the keyboard animation (about 300 ms) has had time to end. */
    private fun scheduleKeyboardCheck() {
        val decor = window.decorView
        decor.removeCallbacks(keyboardCheck)
        decor.postDelayed(keyboardCheck, KEYBOARD_SETTLE_MS)
    }

    /**
     * While the keyboard is hidden, gives Flutter the window's real insets.
     * When Flutter already has them this changes nothing; when it still
     * holds a keyboard that is gone, the blank space goes away.
     */
    private fun syncHiddenKeyboard() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val view = findViewById<FlutterView>(FLUTTER_VIEW_ID) ?: return
        val insets = view.rootWindowInsets ?: return
        if (insets.isVisible(WindowInsets.Type.ime())) return
        // Straight to the view: Flutter's own listener may still be holding
        // updates back for an animation that never finished.
        view.onApplyWindowInsets(insets)
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE_ID)?.let { return it }
        val engine = FlutterEngine(context.applicationContext)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault(),
        )
        ListeningPlayer.attach(
            context.applicationContext,
            engine.dartExecutor.binaryMessenger,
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

    companion object {
        /**
         * Whether a new activity has just taken over from an older one,
         * whose task Android then reports as swiped away.
         */
        fun replacedJustNow(): Boolean =
            replacedAt > 0 && SystemClock.elapsedRealtime() - replacedAt < 3000L

        private var replacedAt = 0L

        private const val ENGINE_ID = "honyakuai_main"
        private const val VOLUME_CHANNEL = "honyakuai/volume_keys"
        private const val KEYBOARD_SETTLE_MS = 600L

        // Kept with the engine rather than the activity: a new activity
        // attached to the running engine still knows the reader holds them.
        private var volumeKeysTaken = false

        // The activity that has the engine now.
        private var current: WeakReference<MainActivity>? = null
    }
}
