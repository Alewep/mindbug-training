package fr.alewep.mindbug_training

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.*
import kotlin.random.Random

/** Short original synthesized sound effects, preloaded locally. No network or audio assets required. */
class MainActivity : FlutterActivity() {
    private val sounds = mutableMapOf<String, AudioTrack>()
    private val rate = 22050

    private fun createSound(kind: String): AudioTrack {
        val duration = when (kind) {
            "attack" -> 0.19
            "combat" -> 0.24
            "damage" -> 0.23
            "destroy" -> 0.30
            "mindbug" -> 0.26
            "shield" -> 0.20
            "finish" -> 0.35
            else -> 0.12
        }
        val count = (rate * duration).toInt()
        val random = Random(kind.hashCode())
        var low = 0.0
        val samples = ShortArray(count) { i ->
            val t = i.toDouble() / rate
            val x = t / duration
            val noise = random.nextDouble(-1.0, 1.0)
            low = 0.76 * low + 0.24 * noise
            val env = sin(PI * x).coerceAtLeast(0.0)
            val decay = exp(-t * 18.0)
            val value = when (kind) {
                "attack" -> (noise - low) * env * 0.33 + low * env * 0.25
                "combat" -> (0.50 * sin(2 * PI * (95 * t - 90 * t * t)) + 0.35 * noise + 0.15 * sin(2 * PI * 780 * t)) * decay
                "damage" -> (0.62 * sin(2 * PI * (78 * t - 60 * t * t)) + 0.22 * low) * decay
                "destroy" -> (noise * 0.28 + low * 0.55 + 0.14 * sin(2 * PI * (170 * t - 100 * t * t))) * (1 - x).pow(2)
                "shield" -> (sin(2 * PI * 620 * t) + 0.3 * sin(2 * PI * 930 * t)) * decay * 0.26
                "mindbug" -> sin(2 * PI * (270 * t + 720 * t * t)) * env * 0.29
                "finish" -> (sin(2 * PI * 392 * t) + sin(2 * PI * 523 * t)) * env * 0.18
                "play", "discard" -> noise * decay * 0.28
                "block" -> low * decay * 0.42
                else -> sin(2 * PI * 570 * t) * env * 0.15
            }
            // Tiny attack/release envelope avoids clicks at sample boundaries.
            val edge = min(1.0, min(i / 44.0, (count - 1 - i) / 88.0)).coerceAtLeast(0.0)
            (value * edge * 23000).coerceIn(-32767.0,32767.0).toInt().toShort()
        }
        val track = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
            .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(samples.size * 2).build()
        try {
            check(track.write(samples,0,samples.size) == samples.size)
            track.setVolume(0.70f)
            return track
        } catch (e: Exception) {
            track.release()
            throw e
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AppUpdater(this).register(flutterEngine.dartExecutor.binaryMessenger)
        // Preload the attack, collision and destruction sounds before the first game.
        for (kind in listOf("attack","combat","damage","destroy","mindbug","shield","play","discard","block","finish","effect")) {
            try { sounds[kind] = createSound(kind) } catch (_: Exception) { /* Audio is optional. */ }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mindbug_training/battle_audio")
            .setMethodCallHandler { call, result ->
                if (call.method != "play") { result.notImplemented(); return@setMethodCallHandler }
                try {
                    val kind = call.argument<String>("kind") ?: "effect"
                    // Quiet turn transitions; let the actual impact and destruction stand out.
                    if (kind != "turn") {
                        val track = sounds[kind] ?: sounds["effect"]
                        if (track != null) {
                            track.stop()
                            track.reloadStaticData()
                            track.play()
                        }
                    }
                } catch (_: Exception) { /* Audio never interrupts the rules. */ }
                result.success(null)
            }
    }
    override fun onDestroy() {
        for (track in sounds.values) { try { track.release() } catch (_: Exception) {} }
        sounds.clear()
        super.onDestroy()
    }
}
