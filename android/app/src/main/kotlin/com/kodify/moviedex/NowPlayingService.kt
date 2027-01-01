package com.kodify.moviedex

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import java.net.URL
import java.util.concurrent.Executors

/** Publishes the Flutter video player's state to Android's media controls. */
class NowPlayingService : Service() {
    private lateinit var session: MediaSession
    private var displayed: Snapshot? = null
    private val handler = Handler(Looper.getMainLooper())
    private val artworkExecutor = Executors.newSingleThreadExecutor()
    private var artworkUrl: String? = null
    private var artwork: Bitmap? = null
    private val stopAfterPause = Runnable { stopSelf() }

    override fun onCreate() {
        super.onCreate()
        current = this
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "Video playback", NotificationManager.IMPORTANCE_LOW)
            )
        }
        session = MediaSession(this, "MovieDex").apply {
            setSessionActivity(openPlayer())
            setFlags(MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS)
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = dispatch("play")
                override fun onPause() = dispatch("pause")
                override fun onSeekTo(pos: Long) = dispatch("seek", pos)
                override fun onSkipToPrevious() = dispatch("previous")
                override fun onSkipToNext() = dispatch("next")
                override fun onStop() = endPlayback()
            }, handler)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (val action = intent?.action) {
            "stop" -> endPlayback()
            "play", "pause", "previous", "next" -> dispatch(action)
            else -> latest?.let(::publish) ?: stopSelf(startId)
        }
        return START_NOT_STICKY
    }

    private fun publish(snapshot: Snapshot) {
        val old = displayed
        val playing = snapshot.state != PlaybackState.STATE_PAUSED
        var actions = PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_PLAY or
            PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_STOP
        if (snapshot.duration > 0) actions = actions or PlaybackState.ACTION_SEEK_TO
        if (snapshot.previous) actions = actions or PlaybackState.ACTION_SKIP_TO_PREVIOUS
        if (snapshot.next) actions = actions or PlaybackState.ACTION_SKIP_TO_NEXT

        session.setPlaybackState(
            PlaybackState.Builder()
                .setActions(actions)
                .setState(snapshot.state, snapshot.position,
                    if (snapshot.state == PlaybackState.STATE_PLAYING) snapshot.speed else 0f,
                    SystemClock.elapsedRealtime())
                .build()
        )
        val metadataChanged = old == null || old.token != snapshot.token ||
            old.title != snapshot.title || old.subtitle != snapshot.subtitle ||
            old.duration != snapshot.duration || old.poster != snapshot.poster
        if (metadataChanged) {
            loadArtwork(snapshot)
            session.setMetadata(metadata(snapshot))
        }
        session.isActive = true
        val notificationChanged = old == null || metadataChanged ||
            (old.state != PlaybackState.STATE_PAUSED) != playing ||
            old.previous != snapshot.previous || old.next != snapshot.next
        if (notificationChanged) {
            try {
                if (old == null) startForeground(NOTIFICATION, notification(snapshot))
                else getSystemService(NotificationManager::class.java)
                    .notify(NOTIFICATION, notification(snapshot))
            } catch (error: RuntimeException) {
                Log.w("MovieDex", "Could not show playback notification", error)
                stopSelf()
                return
            }
        }
        if (old?.state != snapshot.state) {
            handler.removeCallbacks(stopAfterPause)
            if (!playing) handler.postDelayed(stopAfterPause, 10 * 60 * 1000L)
        }
        displayed = snapshot
    }

    @Suppress("DEPRECATION")
    private fun notification(snapshot: Snapshot): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            Notification.Builder(this)
        }
        val playing = snapshot.state != PlaybackState.STATE_PAUSED
        val count = 1 + (if (snapshot.previous) 1 else 0) + (if (snapshot.next) 1 else 0)
        builder.setSmallIcon(R.drawable.ic_stat_playback)
            .setContentTitle(snapshot.title)
            .setContentText(snapshot.subtitle)
            .setContentIntent(openPlayer())
            .setDeleteIntent(commandIntent("stop"))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setOngoing(playing)
            .setCategory(Notification.CATEGORY_TRANSPORT)
        artwork?.let(builder::setLargeIcon)
        builder.setStyle(
                Notification.MediaStyle()
                    .setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(*IntArray(count) { it })
        )
        if (snapshot.previous) {
            builder.addAction(android.R.drawable.ic_media_previous, "Previous", commandIntent("previous"))
        }
        if (playing) {
            builder.addAction(android.R.drawable.ic_media_pause, "Pause", commandIntent("pause"))
        } else {
            builder.addAction(android.R.drawable.ic_media_play, "Play", commandIntent("play"))
        }
        if (snapshot.next) {
            builder.addAction(android.R.drawable.ic_media_next, "Next", commandIntent("next"))
        }
        return builder.build()
    }

    private fun openPlayer(): PendingIntent = PendingIntent.getActivity(
        this,
        0,
        Intent(this, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        ),
        PendingIntent.FLAG_IMMUTABLE
    )

    private fun metadata(snapshot: Snapshot): MediaMetadata {
        val builder = MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, snapshot.title)
            .putString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE, snapshot.title)
            .putString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE, snapshot.subtitle)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, snapshot.duration)
        artwork?.let { bitmap ->
            builder.putBitmap(MediaMetadata.METADATA_KEY_ART, bitmap)
            builder.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, bitmap)
        }
        return builder.build()
    }

    private fun loadArtwork(snapshot: Snapshot) {
        val url = snapshot.poster?.takeIf { it.startsWith("https://") || it.startsWith("http://") }
        if (url == artworkUrl) return
        artworkUrl = url
        artwork = null
        if (url == null) return
        artworkExecutor.execute {
            val bitmap = runCatching {
                URL(url).openConnection().apply {
                    connectTimeout = 5000
                    readTimeout = 5000
                }.getInputStream().use(BitmapFactory::decodeStream)
            }.getOrNull() ?: return@execute
            handler.post {
                val currentSnapshot = displayed
                if (currentSnapshot?.token != snapshot.token || artworkUrl != url) return@post
                artwork = bitmap
                session.setMetadata(metadata(currentSnapshot))
                getSystemService(NotificationManager::class.java)
                    .notify(NOTIFICATION, notification(currentSnapshot))
            }
        }
    }

    private fun commandIntent(action: String): PendingIntent = PendingIntent.getService(
        this,
        0,
        Intent(this, NowPlayingService::class.java).setAction(action),
        PendingIntent.FLAG_IMMUTABLE
    )

    private fun dispatch(action: String, position: Long? = null) {
        val snapshot = latest ?: return
        if (action == "next" && !snapshot.next || action == "previous" && !snapshot.previous) return
        onCommand?.invoke(action, mapOf("token" to snapshot.token, "position" to position))
    }

    private fun endPlayback() {
        dispatch("stop")
        latest = null
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        session.release()
        if (current === this) {
            current = null
            latest = null
        }
        super.onDestroy()
    }

    private data class Snapshot(
        val token: Long,
        val title: String,
        val subtitle: String?,
        val poster: String?,
        val state: Int,
        val position: Long,
        val duration: Long,
        val speed: Float,
        val previous: Boolean,
        val next: Boolean,
    )

    companion object {
        private const val CHANNEL = "moviedex_video_playback"
        private const val NOTIFICATION = 4107
        private var current: NowPlayingService? = null
        private var latest: Snapshot? = null
        var onCommand: ((String, Map<String, Any?>) -> Unit)? = null

        fun update(context: Context, arguments: Map<*, *>) {
            val token = (arguments["token"] as? Number)?.toLong() ?: return
            val state = when (arguments["state"]) {
                "playing" -> PlaybackState.STATE_PLAYING
                "buffering" -> PlaybackState.STATE_BUFFERING
                else -> PlaybackState.STATE_PAUSED
            }
            // A paused update can refresh a live session, but cannot create one.
            if (state == PlaybackState.STATE_PAUSED && latest?.token != token) return
            val snapshot = Snapshot(
                token,
                arguments["title"] as? String ?: "MovieDex",
                arguments["subtitle"] as? String,
                arguments["poster"] as? String,
                state,
                (arguments["position"] as? Number)?.toLong() ?: 0,
                (arguments["duration"] as? Number)?.toLong() ?: 0,
                (arguments["speed"] as? Number)?.toFloat() ?: 1f,
                arguments["previous"] == true,
                arguments["next"] == true,
            )
            latest = snapshot
            val running = current
            if (running != null) {
                running.publish(snapshot)
            } else {
                try {
                    context.startService(Intent(context, NowPlayingService::class.java))
                } catch (error: RuntimeException) {
                    latest = null
                    throw error
                }
            }
        }

        fun clear(context: Context, token: Long? = null) {
            if (token != null && latest?.token != token) return
            latest = null
            current = null
            context.stopService(Intent(context, NowPlayingService::class.java))
        }
    }
}
