package com.xchangehub.xchangehub

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val authChanges = com.google.firebase.auth.FirebaseAuth.AuthStateListener { HubPush.sync(applicationContext) }
    override fun onResume() {
        super.onResume()
        if (com.google.firebase.FirebaseApp.getApps(this).isNotEmpty()) HubPush.sync(applicationContext)
    }
    override fun onDestroy() {
        if (com.google.firebase.FirebaseApp.getApps(this).isNotEmpty())
            com.google.firebase.auth.FirebaseAuth.getInstance().removeAuthStateListener(authChanges)
        super.onDestroy()
    }
    private var track: AudioTrack? = null
    private fun stopPlayback() {
        track?.release()
        track = null
    }

    override fun onPause() {
        stopPlayback()
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (com.google.firebase.FirebaseApp.getApps(this).isNotEmpty())
            com.google.firebase.auth.FirebaseAuth.getInstance().addAuthStateListener(authChanges)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "xchangehub/push")
            .setMethodCallHandler { call, result ->
                if (call.method == "sync") {
                    HubPush.sync(applicationContext)
                    result.success(null)
                } else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "xchangehub/evidence")
            .setMethodCallHandler { call, result ->
                stopPlayback()
                if (call.method == "stop") {
                    result.success(null)
                } else if (call.method == "play") {
                    val bytes = call.arguments as? ByteArray
                    if (bytes == null || bytes.size !in 2..96000 || bytes.size % 2 != 0) {
                        result.error("invalid", "Invalid audio", null)
                    } else try {
                        val output = AudioTrack.Builder()
                            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                            .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).setSampleRate(16000).build())
                            .setBufferSizeInBytes(bytes.size).setTransferMode(AudioTrack.MODE_STATIC).build()
                        track = output
                        check(output.write(bytes, 0, bytes.size) == bytes.size)
                        output.play()
                        Handler(Looper.getMainLooper()).postDelayed({
                            if (track === output) stopPlayback()
                        }, 3300L)
                        result.success(null)
                    } catch (e: RuntimeException) {
                        stopPlayback()
                        result.error("playback", "Audio unavailable", null)
                    } finally {
                        bytes.fill(0)
                    }
                } else result.notImplemented()
            }
    }
}
