package com.kodify.moviedex

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import android.util.Rational
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** Adds video thumbnails and picture-in-picture (see media_platform.dart). */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var nowPlayingChannel: MethodChannel? = null
    private val worker = Executors.newSingleThreadExecutor()

    private val pipAvailable: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val playback = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "moviedex/now_playing")
        nowPlayingChannel = playback
        NowPlayingService.onCommand = { action, arguments -> playback.invokeMethod(action, arguments) }
        playback.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "update" -> {
                        val arguments = call.arguments as? Map<*, *>
                        if (arguments != null) NowPlayingService.update(applicationContext, arguments)
                        result.success(null)
                    }
                    "clear" -> {
                        val token = call.argument<Number>("token")?.toLong()
                        if (token != null) NowPlayingService.clear(applicationContext, token)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: RuntimeException) {
                result.error("now_playing", error.message, null)
            }
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "moviedex/media").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "thumbnail" -> {
                        val path = call.argument<String>("path")
                        val out = call.argument<String>("out")
                        if (path == null || out == null) {
                            result.success(false)
                        } else {
                            worker.execute {
                                val ok = runCatching { saveThumbnail(path, File(out)) }.getOrDefault(false)
                                runOnUiThread { result.success(ok) }
                            }
                        }
                    }
                    "instantTurn" -> {
                        // Players turn the screen behind a black cover of their own.
                        window.attributes = window.attributes.apply {
                            rotationAnimation = if (call.arguments == true) {
                                WindowManager.LayoutParams.ROTATION_ANIMATION_JUMPCUT
                            } else {
                                WindowManager.LayoutParams.ROTATION_ANIMATION_ROTATE
                            }
                        }
                        result.success(null)
                    }
                    "pipAvailable" -> result.success(pipAvailable)
                    "enterPip" -> result.success(
                        enterPip(call.argument<Int>("width") ?: 16, call.argument<Int>("height") ?: 9)
                    )
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        nowPlayingChannel?.setMethodCallHandler(null)
        nowPlayingChannel = null
        NowPlayingService.onCommand = null
        NowPlayingService.clear(applicationContext)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun saveThumbnail(path: String, out: File): Boolean {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val durationMs = retriever
                .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0
            // A little way in: the first frame is often black.
            val atUs = minOf(durationMs / 10, 60_000) * 1000
            val frame = retriever.getFrameAtTime(atUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return false
            val scale = 640f / maxOf(frame.width, frame.height, 640)
            val small = Bitmap.createScaledBitmap(
                frame,
                (frame.width * scale).toInt().coerceAtLeast(1),
                (frame.height * scale).toInt().coerceAtLeast(1),
                true
            )
            // Written under another name first, so a half-written file is never shown.
            val temp = File(out.path + ".tmp")
            temp.outputStream().use { small.compress(Bitmap.CompressFormat.JPEG, 82, it) }
            return temp.renameTo(out)
        } finally {
            retriever.release()
        }
    }

    private fun enterPip(width: Int, height: Int): Boolean {
        if (!pipAvailable || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        // Android rejects windows wider or taller than 2.39:1.
        val ratio = (width.toDouble() / height.coerceAtLeast(1)).coerceIn(0.42, 2.38)
        return runCatching {
            enterPictureInPictureMode(
                PictureInPictureParams.Builder()
                    .setAspectRatio(Rational((ratio * 1000).toInt(), 1000))
                    .build()
            )
        }.getOrDefault(false)
    }

    override fun onPictureInPictureModeChanged(active: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(active, newConfig)
        channel?.invokeMethod("pictureInPicture", active)
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
