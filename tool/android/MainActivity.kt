package fr.alewep.mindbug_training

import android.media.AudioManager
import android.media.ToneGenerator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var tones: ToneGenerator? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AppUpdater(this).register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mindbug_training/battle_audio")
            .setMethodCallHandler { call, result ->
                if (call.method != "play") { result.notImplemented(); return@setMethodCallHandler }
                try {
                    val kind = call.argument<String>("kind") ?: "turn"
                    val (tone, duration) = when (kind) {
                        "play", "discard" -> Pair(ToneGenerator.TONE_PROP_BEEP, 100)
                        "attack", "combat" -> Pair(ToneGenerator.TONE_DTMF_3, 140)
                        "block", "shield" -> Pair(ToneGenerator.TONE_PROP_ACK, 160)
                        "mindbug" -> Pair(ToneGenerator.TONE_PROP_BEEP2, 230)
                        "damage", "destroy" -> Pair(ToneGenerator.TONE_PROP_NACK, 220)
                        "token", "heal", "effect" -> Pair(ToneGenerator.TONE_DTMF_9, 120)
                        "finish" -> Pair(ToneGenerator.TONE_DTMF_6, 250)
                        else -> Pair(ToneGenerator.TONE_DTMF_2, 110)
                    }
                    val player = tones ?: ToneGenerator(AudioManager.STREAM_MUSIC, 45).also { tones = it }
                    player.stopTone()
                    player.startTone(tone, duration)
                    result.success(null)
                } catch (_: Exception) { result.success(null) }
            }
    }
    override fun onDestroy() {
        tones?.release()
        tones = null
        super.onDestroy()
    }
}
