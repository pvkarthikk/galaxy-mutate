package com.pvkarthikk.galaxy_mutate

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/**
 * Zero-asset polyphonic procedural PCM synthesizer for Aegis Hive SFX.
 *
 * Generates short retro-sci-fi 16-bit mono waveforms (22,050 Hz) in memory and
 * plays them on a bounded background thread pool via Android [AudioTrack].
 */
class ProceduralSfxPlayer {
    private val sampleRate = 22050
    private val maxVoices = 8
    private val activeVoices = AtomicInteger(0)
    private val executor = Executors.newFixedThreadPool(4) { runnable ->
        Thread(runnable, "aegis-sfx").apply { isDaemon = true }
    }

    fun play(id: String, pitch: Double, volume: Double) {
        if (activeVoices.get() >= maxVoices) {
            return
        }
        val safePitch = pitch.coerceIn(0.5, 2.0)
        val safeVolume = volume.coerceIn(0.05, 1.0)
        activeVoices.incrementAndGet()
        executor.execute {
            try {
                val samples = synthesize(id, safePitch, safeVolume)
                playPcm(samples)
            } catch (_: Throwable) {
                // Never crash combat on transient audio device errors.
            } finally {
                activeVoices.decrementAndGet()
            }
        }
    }

    fun release() {
        executor.shutdownNow()
    }

    private fun playPcm(samples: ShortArray) {
        if (samples.isEmpty()) return
        val byteLen = samples.size * 2
        val minBuf = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        ).coerceAtLeast(byteLen)
        val track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(sampleRate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build(),
            )
            .setBufferSizeInBytes(max(byteLen, minBuf))
            .setTransferMode(AudioTrack.MODE_STATIC)
            .build()
        try {
            track.write(samples, 0, samples.size)
            track.play()
            val durationMs = ((samples.size * 1000L) / sampleRate) + 18L
            Thread.sleep(durationMs)
        } finally {
            try {
                track.stop()
            } catch (_: Throwable) {
            }
            track.release()
        }
    }

    private fun synthesize(id: String, pitch: Double, volume: Double): ShortArray {
        return when (id) {
            "guardianFire" -> sweep(0.055, 680.0 * pitch, 240.0 * pitch, 0.24 * volume, Wave.TRIANGLE)
            "turretFireKinetic" -> thumpNoise(0.065, 210.0 * pitch, 72.0 * pitch, 0.34 * volume, noiseMix = 0.42)
            "turretFireThermal" -> thumpNoise(0.095, 310.0 * pitch, 110.0 * pitch, 0.30 * volume, noiseMix = 0.55)
            "turretFireElectric" -> sweep(0.075, 1320.0 * pitch, 420.0 * pitch, 0.26 * volume, Wave.SAW)
            "turretFireEnergy" -> sweep(0.085, 860.0 * pitch, 1180.0 * pitch, 0.24 * volume, Wave.SINE)
            "turretFireSwarm" -> sweep(0.075, 420.0 * pitch, 640.0 * pitch, 0.24 * volume, Wave.TRIANGLE)
            "hitTick" -> sweep(0.032, 520.0 * pitch, 290.0 * pitch, 0.16 * volume, Wave.TRIANGLE)
            "critHit" -> chordSweep(
                durationSec = 0.105,
                freqs = doubleArrayOf(880.0 * pitch, 1320.0 * pitch),
                endScale = 1.18,
                gain = 0.36 * volume,
            )
            "weaknessHit" -> chordSweep(
                durationSec = 0.095,
                freqs = doubleArrayOf(740.0 * pitch, 1110.0 * pitch),
                endScale = 1.25,
                gain = 0.32 * volume,
            )
            "resistedHit" -> sweep(0.045, 260.0 * pitch, 195.0 * pitch, 0.18 * volume, Wave.SQUARE)
            "enemyKill" -> thumpNoise(0.10, 360.0 * pitch, 95.0 * pitch, 0.34 * volume, noiseMix = 0.38)
            "bossKill" -> bossExplosion(0.42, pitch, 0.55 * volume)
            "elementReaction" -> chordSweep(
                durationSec = 0.17,
                freqs = doubleArrayOf(440.0 * pitch, 660.0 * pitch, 990.0 * pitch),
                endScale = 0.72,
                gain = 0.40 * volume,
            )
            "fusionTrigger" -> chordSweep(
                durationSec = 0.14,
                freqs = doubleArrayOf(587.3 * pitch, 880.0 * pitch),
                endScale = 1.12,
                gain = 0.34 * volume,
            )
            "fusionUnlock" -> arpeggio(
                notes = doubleArrayOf(523.25, 659.25, 783.99, 1046.5),
                stepSec = 0.055,
                pitch = pitch,
                gain = 0.42 * volume,
            )
            "domeShieldHit" -> sweep(0.11, 520.0 * pitch, 190.0 * pitch, 0.34 * volume, Wave.SINE)
            "domeHullHit" -> thumpNoise(0.16, 150.0 * pitch, 48.0 * pitch, 0.50 * volume, noiseMix = 0.45)
            "domeBreach" -> bossExplosion(0.48, pitch * 0.75, 0.58 * volume)
            "overdriveUlt" -> arpeggio(
                notes = doubleArrayOf(440.0, 554.37, 659.25, 880.0),
                stepSec = 0.045,
                pitch = pitch,
                gain = 0.44 * volume,
            )
            "orbitalUlt" -> chordSweep(
                durationSec = 0.30,
                freqs = doubleArrayOf(330.0 * pitch, 495.0 * pitch, 660.0 * pitch),
                endScale = 1.35,
                gain = 0.46 * volume,
            )
            "levelUp" -> arpeggio(
                notes = doubleArrayOf(493.88, 587.33, 739.99, 987.77),
                stepSec = 0.048,
                pitch = pitch,
                gain = 0.38 * volume,
            )
            "cardPick" -> chordSweep(
                durationSec = 0.095,
                freqs = doubleArrayOf(659.25 * pitch, 987.77 * pitch),
                endScale = 1.05,
                gain = 0.34 * volume,
            )
            "turretUpgrade" -> arpeggio(
                notes = doubleArrayOf(523.25, 783.99, 1046.5),
                stepSec = 0.042,
                pitch = pitch,
                gain = 0.36 * volume,
            )
            "focusLock" -> sweep(0.042, 720.0 * pitch, 1080.0 * pitch, 0.22 * volume, Wave.SINE)
            "waveIncoming" -> chordSweep(
                durationSec = 0.20,
                freqs = doubleArrayOf(311.13 * pitch, 466.16 * pitch),
                endScale = 1.15,
                gain = 0.34 * volume,
            )
            "victory" -> arpeggio(
                notes = doubleArrayOf(523.25, 659.25, 783.99, 1046.5, 1318.5),
                stepSec = 0.065,
                pitch = pitch,
                gain = 0.44 * volume,
            )
            else -> sweep(0.032, 640.0 * pitch, 480.0 * pitch, 0.20 * volume, Wave.SINE)
        }
    }

    private enum class Wave { SINE, TRIANGLE, SAW, SQUARE }

    private fun oscillator(phase: Double, wave: Wave): Double {
        val norm = (phase / (2.0 * PI)) % 1.0
        val p = if (norm < 0.0) norm + 1.0 else norm
        return when (wave) {
            Wave.SINE -> sin(phase)
            Wave.TRIANGLE -> 4.0 * kotlin.math.abs(p - 0.5) - 1.0
            Wave.SAW -> 2.0 * p - 1.0
            Wave.SQUARE -> if (p < 0.5) 0.7 else -0.7
        }
    }

    private fun sweep(
        durationSec: Double,
        startHz: Double,
        endHz: Double,
        gain: Double,
        wave: Wave,
    ): ShortArray {
        val count = (sampleRate * durationSec).toInt().coerceAtLeast(1)
        val out = ShortArray(count)
        var phase = 0.0
        for (i in 0 until count) {
            val t = i.toDouble() / count
            val freq = startHz + (endHz - startHz) * t
            phase += (2.0 * PI * freq) / sampleRate
            val env = min(1.0, i / 45.0) * exp(-4.8 * t)
            val s = oscillator(phase, wave) * env * gain
            out[i] = (s.coerceIn(-1.0, 1.0) * Short.MAX_VALUE).toInt().toShort()
        }
        return out
    }

    private fun thumpNoise(
        durationSec: Double,
        startHz: Double,
        endHz: Double,
        gain: Double,
        noiseMix: Double,
    ): ShortArray {
        val count = (sampleRate * durationSec).toInt().coerceAtLeast(1)
        val out = ShortArray(count)
        val rng = Random(count * 31)
        var phase = 0.0
        for (i in 0 until count) {
            val t = i.toDouble() / count
            val freq = startHz + (endHz - startHz) * t * t
            phase += (2.0 * PI * freq) / sampleRate
            val env = min(1.0, i / 30.0) * exp(-5.2 * t)
            val tone = sin(phase) * (1.0 - noiseMix)
            val noise = (rng.nextDouble() * 2.0 - 1.0) * noiseMix * exp(-3.0 * t)
            val s = (tone + noise) * env * gain
            out[i] = (s.coerceIn(-1.0, 1.0) * Short.MAX_VALUE).toInt().toShort()
        }
        return out
    }

    private fun chordSweep(
        durationSec: Double,
        freqs: DoubleArray,
        endScale: Double,
        gain: Double,
    ): ShortArray {
        val count = (sampleRate * durationSec).toInt().coerceAtLeast(1)
        val out = ShortArray(count)
        val phases = DoubleArray(freqs.size)
        val invN = 1.0 / freqs.size
        for (i in 0 until count) {
            val t = i.toDouble() / count
            val env = min(1.0, i / 55.0) * exp(-4.0 * t)
            var sum = 0.0
            for (k in freqs.indices) {
                val freq = freqs[k] * (1.0 + (endScale - 1.0) * t)
                phases[k] += (2.0 * PI * freq) / sampleRate
                sum += sin(phases[k])
            }
            val s = sum * invN * env * gain
            out[i] = (s.coerceIn(-1.0, 1.0) * Short.MAX_VALUE).toInt().toShort()
        }
        return out
    }

    private fun arpeggio(
        notes: DoubleArray,
        stepSec: Double,
        pitch: Double,
        gain: Double,
    ): ShortArray {
        val stepSamples = (sampleRate * stepSec).toInt().coerceAtLeast(1)
        val tailSamples = (sampleRate * 0.09).toInt()
        val total = notes.size * stepSamples + tailSamples
        val out = ShortArray(total)
        for (n in notes.indices) {
            val start = n * stepSamples
            val len = stepSamples + tailSamples
            val freq = notes[n] * pitch
            var phase = 0.0
            for (i in 0 until len) {
                val idx = start + i
                if (idx >= total) break
                val t = i.toDouble() / len
                phase += (2.0 * PI * freq) / sampleRate
                val env = min(1.0, i / 35.0) * exp(-4.2 * t)
                val add = (sin(phase) * 0.72 + oscillator(phase * 2.0, Wave.TRIANGLE) * 0.28) * env * gain
                val prev = out[idx].toDouble() / Short.MAX_VALUE
                out[idx] = ((prev + add).coerceIn(-1.0, 1.0) * Short.MAX_VALUE).toInt().toShort()
            }
        }
        return out
    }

    private fun bossExplosion(durationSec: Double, pitch: Double, gain: Double): ShortArray {
        val count = (sampleRate * durationSec).toInt().coerceAtLeast(1)
        val out = ShortArray(count)
        val rng = Random(7919)
        var subPhase = 0.0
        var ringPhase = 0.0
        for (i in 0 until count) {
            val t = i.toDouble() / count
            val subFreq = (135.0 - 95.0 * t) * pitch
            val ringFreq = (480.0 - 340.0 * t) * pitch
            subPhase += (2.0 * PI * subFreq) / sampleRate
            ringPhase += (2.0 * PI * ringFreq) / sampleRate
            val env = min(1.0, i / 40.0) * exp(-3.4 * t)
            val sub = sin(subPhase) * 0.55
            val ring = oscillator(ringPhase, Wave.TRIANGLE) * 0.20 * exp(-2.5 * t)
            val noise = (rng.nextDouble() * 2.0 - 1.0) * 0.35 * exp(-2.8 * t)
            val s = (sub + ring + noise) * env * gain
            out[i] = (s.coerceIn(-1.0, 1.0) * Short.MAX_VALUE).toInt().toShort()
        }
        return out
    }
}
