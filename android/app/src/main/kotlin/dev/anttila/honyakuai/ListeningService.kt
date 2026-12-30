package dev.anttila.honyakuai

import android.Manifest
import android.app.ActivityManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import android.view.KeyEvent
import android.view.ViewConfiguration
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

/**
 * Reading aloud in Android's own player: in the notification drawer, on the
 * lock screen, on a watch, and with the buttons of headphones.
 *
 * The voice itself lives in Dart (lib/features/listening). Dart says what is
 * being read (lib/features/listening/data/phone_player.dart), and each
 * button pressed is sent back to it.
 */
object ListeningPlayer {
    private const val CHANNEL = "honyakuai/listening"
    private const val COVER_SIZE = 640
    const val TAG = "Listening"

    /** What the player shows, or null when nothing is read. */
    data class Shown(
        val title: String,
        val book: String,
        val playing: Boolean,
        val nextChapter: Boolean,
        /** Milliseconds into the chapter and its length, or -1 before they are known. */
        val at: Long,
        val length: Long,
        /** Whether the voice speaks just now, and the bar moves with it. */
        val moving: Boolean,
        /** Whether three presses of the headphones ask a question while paused. */
        val asks: Boolean,
        /** Whether a question is being asked, or its answer is on its way. */
        val asking: Boolean,
    )

    var shown: Shown? = null
        private set
    var cover: Bitmap? = null
        private set
    var service: ListeningService? = null

    private var channel: MethodChannel? = null

    /** Counts the covers asked for; only the latest is shown. */
    private var covers = 0
    private val main = Handler(Looper.getMainLooper())

    /** Called once for the engine, which outlives the activity. */
    fun attach(context: Context, messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "show" -> {
                        shown = Shown(
                            title = call.argument<String>("title").orEmpty(),
                            book = call.argument<String>("book").orEmpty(),
                            playing = call.argument<Boolean>("playing") == true,
                            nextChapter = call.argument<Boolean>("nextChapter") == true,
                            at = call.argument<Number>("at")?.toLong() ?: -1L,
                            length = call.argument<Number>("length")?.toLong() ?: -1L,
                            moving = call.argument<Boolean>("moving") == true,
                            asks = call.argument<Boolean>("asks") == true,
                            asking = call.argument<Boolean>("asking") == true,
                        )
                        try {
                            show(context)
                            result.success(null)
                        } catch (e: IllegalStateException) {
                            // Android refused the service: the app is out of view.
                            Log.w(TAG, "The player could not be shown", e)
                            result.error("refused", e.message, null)
                        }
                    }
                    "cover" -> {
                        setCover(context, call.arguments as? ByteArray)
                        result.success(null)
                    }
                    "chime" -> {
                        chime(context)
                        result.success(null)
                    }
                    "hide" -> {
                        shown = null
                        covers++
                        cover = null
                        service?.finish()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /**
     * Two short rising notes: the microphone is on. A Bluetooth headset that
     * lends its microphone plays only what belongs to a call.
     */
    private fun chime(context: Context) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        @Suppress("DEPRECATION")
        val inHeadset = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val type = audio.communicationDevice?.type
            type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || type == AudioDeviceInfo.TYPE_BLE_HEADSET
        } else {
            audio.isBluetoothScoOn
        }
        val notes = chimeNotes()
        try {
            val track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(
                            if (inHeadset) {
                                AudioAttributes.USAGE_VOICE_COMMUNICATION
                            } else {
                                AudioAttributes.USAGE_MEDIA
                            },
                        )
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(CHIME_RATE)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(notes.size * 2)
                .build()
            track.write(notes, 0, notes.size)
            track.play()
            main.postDelayed({ track.release() }, 1500)
        } catch (e: RuntimeException) {
            // The question can be asked without it.
            Log.w(TAG, "The chime could not be played", e)
        }
    }

    private fun chimeNotes(): ShortArray {
        // The headset may swallow the first moment.
        val silence = CHIME_RATE / 10
        val length = CHIME_RATE * 12 / 100
        val fade = CHIME_RATE / 100
        val notes = ShortArray(silence + length * 2)
        for ((index, pitch) in listOf(659.25, 987.77).withIndex()) {
            for (i in 0 until length) {
                val edge = min(1.0, min(i, length - i) / fade.toDouble())
                val wave = sin(2 * PI * pitch * i / CHIME_RATE)
                notes[silence + index * length + i] = (wave * edge * 9000).toInt().toShort()
            }
        }
        return notes
    }

    private const val CHIME_RATE = 16000

    private fun show(context: Context) {
        val running = service
        if (running != null) {
            running.update()
            return
        }
        val intent = Intent(context, ListeningService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(intent)
        } else {
            context.startService(intent)
        }
    }

    /**
     * The book's cover, or the app's own picture for a book without one.
     * Android colours the player after it.
     */
    private fun setCover(context: Context, bytes: ByteArray?) {
        val asked = ++covers
        cover = null
        Thread {
            val bitmap = bytes?.let(::decode)
                ?: BitmapFactory.decodeResource(context.resources, R.drawable.listening_cover)
            main.post {
                // Another book may have come meanwhile.
                if (asked != covers) return@post
                cover = bitmap
                service?.update()
            }
        }.start()
    }

    /** Small enough to be handed to the system with every update. */
    private fun decode(bytes: ByteArray): Bitmap? {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, size)
        var step = 1
        while (minOf(size.outWidth, size.outHeight) / (step * 2) >= COVER_SIZE) step *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = step }
        val whole = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options) ?: return null
        val longest = maxOf(whole.width, whole.height)
        val most = COVER_SIZE * 2
        if (longest <= most) return whole
        return Bitmap.createScaledBitmap(
            whole,
            maxOf(1, whole.width * most / longest),
            maxOf(1, whole.height * most / longest),
            true,
        )
    }

    /** Tells Dart that a button was pressed, or that Android wants quiet. */
    fun press(command: String, argument: Any? = null) {
        channel?.invokeMethod(command, argument)
    }
}

/**
 * Keeps the app reading while it is out of view or the screen is off, and
 * holds the player's session.
 *
 * It pauses the voice for a call, a navigation prompt or another app's
 * audio, and goes on after the short ones. It also pauses when headphones
 * are pulled out.
 *
 * It can hear a question too (lib/features/dictation), also with the screen
 * off. Android allows that only to a service that said so while the app was
 * in view and allowed to use the microphone.
 */
class ListeningService : Service() {
    private lateinit var session: MediaSession
    private lateinit var audio: AudioManager
    private lateinit var wakeLock: PowerManager.WakeLock
    private val handler = Handler(Looper.getMainLooper())

    private var inForeground = false
    private var wasPlaying = false
    private var hasFocus = false

    /** What the player and its notification show, without where the voice is. */
    private var described: List<Any?>? = null

    /** Whether the voice goes on by itself once the other audio is over. */
    private var goesOnAfter = false

    /** Presses of the headphones' one button that may not be all yet. */
    private var presses = 0
    private val pressesOver = Runnable {
        val count = presses
        presses = 0
        if (count == 1) {
            pressed(if (ListeningPlayer.shown?.playing == true) PAUSE else PLAY)
        } else if (count == 2 && asks) {
            pressed(PREVIOUS)
        }
    }

    /** Whether three presses ask a question: not while the voice reads. */
    private val asks: Boolean
        get() = ListeningPlayer.shown?.let { it.asks && !it.playing } == true

    /** Whether Android lets the microphone hear with the screen off. */
    private var hears = false

    /** Whether a Bluetooth headset lends its microphone. */
    private var headsetHears = false

    /**
     * Many headsets take the microphone for a phone call: pressed then, they
     * hang up instead of sending the press.
     */
    private val headsetMicrophone = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.getIntExtra(AudioManager.EXTRA_SCO_AUDIO_STATE, -1)) {
                AudioManager.SCO_AUDIO_STATE_CONNECTED -> headsetHears = true
                AudioManager.SCO_AUDIO_STATE_DISCONNECTED -> {
                    val hungUp = headsetHears && ListeningPlayer.shown?.asking == true
                    headsetHears = false
                    if (hungUp) ListeningPlayer.press(ASKED)
                }
            }
        }
    }

    /** Paused for long, the player goes; the reader still has its place. */
    private val giveUp = Runnable { finish() }

    private val focusChanged = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_GAIN -> if (goesOnAfter) {
                goesOnAfter = false
                ListeningPlayer.press("play")
            }
            // Speech under other speech can't be followed, so it pauses
            // where music would only get quieter.
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK,
            -> if (wasPlaying) {
                goesOnAfter = true
                ListeningPlayer.press("pause")
            }
            AudioManager.AUDIOFOCUS_LOSS -> {
                hasFocus = false
                goesOnAfter = false
                ListeningPlayer.press("pause")
            }
        }
    }

    private val focusRequest by lazy {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            null
        } else {
            AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                .setWillPauseWhenDucked(true)
                .setOnAudioFocusChangeListener(focusChanged, handler)
                .build()
        }
    }

    private val unplugged = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action != AudioManager.ACTION_AUDIO_BECOMING_NOISY) return
            goesOnAfter = false
            ListeningPlayer.press("pause")
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        wakeLock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "honyakuai:listening")
            .apply { setReferenceCounted(false) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL,
                "Reading aloud",
                NotificationManager.IMPORTANCE_LOW,
            )
            channel.description = "The player while a book is read aloud."
            channel.setShowBadge(false)
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
        session = MediaSession(this, "honyakuai").apply {
            setCallback(
                object : MediaSession.Callback() {
                    override fun onPlay() = pressed(PLAY)
                    override fun onPause() = pressed(PAUSE)
                    override fun onStop() = pressed(STOP)
                    override fun onSkipToPrevious() = pressed(PREVIOUS)
                    override fun onSkipToNext() = pressed(PREVIOUS)
                    override fun onMediaButtonEvent(intent: Intent): Boolean =
                        headphones(intent) || super.onMediaButtonEvent(intent)
                    override fun onSeekTo(pos: Long) {
                        goesOnAfter = false
                        ListeningPlayer.press(SEEK, pos)
                    }
                    override fun onCustomAction(action: String, extras: Bundle?) =
                        pressed(action)
                },
                handler,
            )
            setSessionActivity(openApp())
            isActive = true
        }
        registerReceiver(
            unplugged,
            IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY),
        )
        registerReceiver(
            headsetMicrophone,
            IntentFilter(AudioManager.ACTION_SCO_AUDIO_STATE_UPDATED),
        )
        ListeningPlayer.service = this
        // The voice may only be made ready, and never played.
        handler.postDelayed(giveUp, PAUSED_FOR_MS)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Android ends the app if a service started this way doesn't come to
        // the foreground, even one that is no longer wanted.
        update()
        val action = intent?.action
        if (action != null) pressed(action)
        if (ListeningPlayer.shown == null) finish()
        return START_NOT_STICKY
    }

    /**
     * The buttons of headphones. Whichever way they skip, they go a sentence
     * back: what was just missed is what one wants to hear again without
     * taking the phone out. Android would pass a skip on only with its own
     * skip buttons in the player, where the round arrows are.
     *
     * A single button plays and pauses, and pressed twice it goes back too.
     *
     * While the voice is paused, three presses ask a question. Headphones that
     * count themselves send two as a skip on and three as a skip back.
     */
    private fun headphones(intent: Intent): Boolean {
        @Suppress("DEPRECATION")
        val sent: KeyEvent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_KEY_EVENT, KeyEvent::class.java)
        } else {
            intent.getParcelableExtra<KeyEvent>(Intent.EXTRA_KEY_EVENT)
        }
        val event = sent ?: return false
        val isPress = event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0
        when (event.keyCode) {
            KeyEvent.KEYCODE_MEDIA_NEXT,
            KeyEvent.KEYCODE_MEDIA_FAST_FORWARD,
            -> if (isPress) pressed(PREVIOUS)
            KeyEvent.KEYCODE_MEDIA_PREVIOUS,
            KeyEvent.KEYCODE_MEDIA_REWIND,
            -> if (isPress) if (asks) ask() else pressed(PREVIOUS)
            KeyEvent.KEYCODE_HEADSETHOOK,
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
            -> if (isPress) {
                handler.removeCallbacks(pressesOver)
                presses++
                // Only where a third means something does the second wait.
                if (presses == 2 && !asks) pressed(PREVIOUS)
                if (presses == 3 && asks) ask()
                handler.postDelayed(
                    pressesOver,
                    ViewConfiguration.getDoubleTapTimeout().toLong(),
                )
            }
            else -> return false
        }
        return true
    }

    private fun ask() {
        // Until Dart says that a question is being asked.
        wakeLock.acquire(10_000L)
        // Nor does the player go in the middle of it.
        handler.removeCallbacks(giveUp)
        handler.postDelayed(giveUp, PAUSED_FOR_MS)
        pressed(ASK)
    }

    private fun pressed(command: String) {
        goesOnAfter = false
        ListeningPlayer.press(command)
    }

    /** Shows what Dart said last. */
    fun update() {
        val shown = ListeningPlayer.shown
        val playing = shown?.playing == true
        val cover = ListeningPlayer.cover
        session.setPlaybackState(playbackState(shown))
        // Each sentence moves the bar; the rest changes seldom, and the cover
        // is large to hand over.
        val describes = listOf(
            shown?.title,
            shown?.book,
            shown?.length,
            shown?.nextChapter,
            playing,
            cover,
        )
        if (!inForeground || describes != described || (!hears && mayHear())) {
            described = describes
            describe(shown, playing, cover)
        }
        if (playing != wasPlaying) playingChanged(playing)
        if (playing || shown?.asking == true) {
            wakeLock.acquire()
        } else if (wakeLock.isHeld) {
            wakeLock.release()
        }
    }

    private fun describe(shown: ListeningPlayer.Shown?, playing: Boolean, cover: Bitmap?) {
        session.setMetadata(
            MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, shown?.title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, shown?.book)
                .putString(MediaMetadata.METADATA_KEY_ALBUM, shown?.book)
                .putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, cover)
                .putLong(MediaMetadata.METADATA_KEY_DURATION, shown?.length ?: -1L)
                .build(),
        )
        val notification = notification(shown, playing, cover)
        if (!hears && mayHear() && startHearing(notification)) {
            inForeground = true
            hears = true
            ListeningPlayer.press(MICROPHONE, true)
        } else if (inForeground) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                .notify(NOTIFICATION, notification)
        } else {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
                )
            } else {
                startForeground(NOTIFICATION, notification)
            }
            inForeground = true
        }
    }

    /**
     * Whether the service can ask to hear with the screen off later: the user
     * lets the app use the microphone, and the app is in view. Out of view
     * Android refuses it, or before Android 14 gives only silence.
     */
    private fun mayHear(): Boolean {
        if (ListeningPlayer.shown?.asks != true) return false
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        val process = ActivityManager.RunningAppProcessInfo()
        ActivityManager.getMyMemoryState(process)
        return process.importance ==
            ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
    }

    /** Only while a question is asked is the microphone really on. */
    private fun startHearing(notification: Notification): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            startForeground(
                NOTIFICATION,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
            )
        } else {
            startForeground(NOTIFICATION, notification)
        }
        true
    } catch (e: RuntimeException) {
        Log.w(ListeningPlayer.TAG, "The microphone is only there in view", e)
        false
    }

    private fun playingChanged(playing: Boolean) {
        wasPlaying = playing
        handler.removeCallbacks(giveUp)
        if (playing) {
            goesOnAfter = false
            // During a call Android doesn't give it.
            if (!takeFocus()) ListeningPlayer.press("pause")
        } else {
            // Kept while it waits for its turn, or it wouldn't hear of it.
            if (!goesOnAfter) leaveFocus()
            handler.postDelayed(giveUp, PAUSED_FOR_MS)
        }
    }

    @Suppress("DEPRECATION")
    private fun takeFocus(): Boolean {
        if (hasFocus) return true
        val request = focusRequest
        val answer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && request != null) {
            audio.requestAudioFocus(request)
        } else {
            audio.requestAudioFocus(
                focusChanged,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN,
            )
        }
        hasFocus = answer == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        return hasFocus
    }

    @Suppress("DEPRECATION")
    private fun leaveFocus() {
        if (!hasFocus) return
        hasFocus = false
        val request = focusRequest
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && request != null) {
            audio.abandonAudioFocusRequest(request)
        } else {
            audio.abandonAudioFocus(focusChanged)
        }
    }

    /**
     * From Android 13 on the player's buttons come from here: a sentence
     * back and on beside play, and the chapters outside them. The first two
     * take the places of Android's own skip buttons, which would show other
     * icons, as long as those aren't among the actions.
     */
    private fun playbackState(shown: ListeningPlayer.Shown?): PlaybackState =
        PlaybackState.Builder()
            .setActions(
                PlaybackState.ACTION_PLAY or
                    PlaybackState.ACTION_PAUSE or
                    PlaybackState.ACTION_PLAY_PAUSE or
                    PlaybackState.ACTION_STOP or
                    (if ((shown?.length ?: -1L) > 0) PlaybackState.ACTION_SEEK_TO else 0L),
            )
            .setState(
                if (shown?.playing == true) {
                    PlaybackState.STATE_PLAYING
                } else {
                    PlaybackState.STATE_PAUSED
                },
                // -1 stands for a position that isn't known.
                shown?.at ?: PlaybackState.PLAYBACK_POSITION_UNKNOWN,
                if (shown?.moving == true) 1f else 0f,
            )
            .addCustomAction(PREVIOUS, "Previous sentence", R.drawable.ic_previous_sentence)
            .addCustomAction(NEXT, "Next sentence", R.drawable.ic_next_sentence)
            .addCustomAction(
                PREVIOUS_CHAPTER,
                "Previous chapter",
                R.drawable.ic_previous_chapter,
            )
            .apply {
                if (shown?.nextChapter == true) {
                    addCustomAction(NEXT_CHAPTER, "Next chapter", R.drawable.ic_next_chapter)
                }
            }
            .build()

    /** Before Android 13 the buttons are the notification's own. */
    private fun notification(
        shown: ListeningPlayer.Shown?,
        playing: Boolean,
        cover: Bitmap?,
    ): Notification {
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        }
        builder
            .setSmallIcon(R.drawable.ic_stat_honyakuai)
            .setContentTitle(shown?.title)
            .setContentText(shown?.book)
            .setLargeIcon(cover)
            .setColor(CORAL)
            .setContentIntent(openApp())
            .setDeleteIntent(command(STOP))
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(false)
            .setOngoing(playing)
            .addAction(button(R.drawable.ic_previous_chapter, "Previous chapter", PREVIOUS_CHAPTER))
            .addAction(button(R.drawable.ic_previous_sentence, "Previous sentence", PREVIOUS))
            .addAction(
                if (playing) {
                    button(R.drawable.ic_pause, "Pause", PAUSE)
                } else {
                    button(R.drawable.ic_play, "Play", PLAY)
                },
            )
            .addAction(button(R.drawable.ic_next_sentence, "Next sentence", NEXT))
        if (shown?.nextChapter == true) {
            builder.addAction(button(R.drawable.ic_next_chapter, "Next chapter", NEXT_CHAPTER))
        }
        return builder
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(1, 2, 3),
            )
            .build()
    }

    private fun button(icon: Int, label: String, command: String): Notification.Action =
        Notification.Action.Builder(Icon.createWithResource(this, icon), label, command(command))
            .build()

    private fun command(command: String): PendingIntent = PendingIntent.getService(
        this,
        0,
        Intent(this, ListeningService::class.java).setAction(command),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** The same as the app's icon, so that it comes back as it was left. */
    private fun openApp(): PendingIntent? =
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(
                this,
                0,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

    /** The app was swiped away: the voice goes with it. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        if (MainActivity.replacedJustNow()) return
        ListeningPlayer.press(STOP)
        finish()
    }

    fun finish() {
        // Until it was in the foreground it may not stop; onStartCommand
        // calls this again.
        if (!inForeground) return
        inForeground = false
        if (ListeningPlayer.service === this) ListeningPlayer.service = null
        @Suppress("DEPRECATION")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        if (ListeningPlayer.service === this) ListeningPlayer.service = null
        handler.removeCallbacksAndMessages(null)
        unregisterReceiver(unplugged)
        unregisterReceiver(headsetMicrophone)
        if (hears) ListeningPlayer.press(MICROPHONE, false)
        leaveFocus()
        if (wakeLock.isHeld) wakeLock.release()
        session.isActive = false
        session.release()
        super.onDestroy()
    }

    private companion object {
        const val CHANNEL = "listening"
        const val NOTIFICATION = 7101
        const val PAUSED_FOR_MS = 30 * 60 * 1000L

        // As Dart knows them.
        const val PLAY = "play"
        const val PAUSE = "pause"
        const val STOP = "stop"
        const val PREVIOUS = "previous"
        const val NEXT = "next"
        const val PREVIOUS_CHAPTER = "previousChapter"
        const val NEXT_CHAPTER = "nextChapter"
        const val SEEK = "seek"
        const val ASK = "ask"
        const val ASKED = "asked"
        const val MICROPHONE = "microphone"

        /** The brush stroke of the app's icon. */
        const val CORAL = 0xFFFF5A3C.toInt()
    }
}
