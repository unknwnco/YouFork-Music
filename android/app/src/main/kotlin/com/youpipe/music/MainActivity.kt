package com.youpipe.music

import com.ryanheise.audioservice.AudioServiceActivity
import com.unknwnco.musicverse.overlay.PlaybackBubbleSession
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val bubble by lazy { PlaybackBubbleSession(applicationContext) }
    private val bubblePreferences by lazy { getSharedPreferences("musicverse_overlay", MODE_PRIVATE) }
    private var bubbleChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Googlevideo.attach(this)
        StreamExtractorChannel.register(flutterEngine.dartExecutor.binaryMessenger)
        PlaybackProxy.register(flutterEngine.dartExecutor.binaryMessenger)
        DownloadChannel.register(flutterEngine.dartExecutor.binaryMessenger)
        CookieChannel.register(flutterEngine.dartExecutor.binaryMessenger)
        AudioEffectsChannel.register(flutterEngine.dartExecutor.binaryMessenger)
        UpdateChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        LockScreenLauncher.register(this, flutterEngine.dartExecutor.binaryMessenger)
        CastChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
        bubbleChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "musicverse/overlay").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "state" -> result.success(
                        mapOf(
                            "enabled" to bubblePreferences.getBoolean("enabled", false),
                            "compact" to bubblePreferences.getBoolean("compact", false),
                            "permitted" to bubble.hasPermission(),
                        ),
                    )
                    "setEnabled" -> {
                        val enabled = call.arguments == true
                        bubblePreferences.edit().putBoolean("enabled", enabled).apply()
                        bubble.setEnabled(enabled)
                        if (enabled && !bubble.hasPermission()) startActivity(bubble.permissionIntent())
                        result.success(null)
                    }
                    "setCompact" -> {
                        val enabled = call.arguments == true
                        bubblePreferences.edit().putBoolean("compact", enabled).apply()
                        bubble.setCompactModeEnabled(enabled)
                        result.success(null)
                    }
                    "requestPermission" -> {
                        if (!bubble.hasPermission()) startActivity(bubble.permissionIntent())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        bubble.setAppVisible(true)
        bubble.setCompactModeEnabled(bubblePreferences.getBoolean("compact", false))
        bubble.setEnabled(bubblePreferences.getBoolean("enabled", false))
    }

    override fun onStop() {
        bubble.setAppVisible(false)
        super.onStop()
    }

    override fun onDestroy() {
        bubbleChannel?.setMethodCallHandler(null)
        bubble.close()
        LockScreenLauncher.unregister()
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        CastChannel.setForeground(true)
    }

    override fun onPause() {
        CastChannel.setForeground(false)
        super.onPause()
    }
}
