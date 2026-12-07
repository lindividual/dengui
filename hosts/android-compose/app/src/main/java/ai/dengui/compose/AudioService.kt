package ai.dengui.compose

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Process
import android.util.Log
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sign
import org.json.JSONObject

// dengui Android audio service v0 — same contract as webcanvas/audio.js and
// hosts/apple/AudioService.swift: the app exports deng_audio_intent() ->
// JSON (desired transport) and deng_audio_position(position) (authoritative
// mirror input). The host owns the clock — here System.nanoTime. MoonBit
// never advances playback by itself.
//
// Sound production is the same procedural synth arrangement as the other
// hosts, evaluated analytically: every voice is a pure function of song
// position, so arbitrary time ranges render into PCM chunks written into a
// streaming AudioTrack with a small lookahead.
class DengAudioService(private val core: DengCore) {

    private enum class Wave { SINE, TRIANGLE, SQUARE }

    private data class Preset(
        val root: Double,
        val bpm: Double,
        val wave: Wave,
        val melody: List<Double?>, // 16 steps, null = rest
        val bass: List<Double>,
    )

    private data class Intent(
        val track: Int,
        val playing: Boolean,
        val position: Double,
        val positionRevision: Int,
        val duration: Double,
    )

    private val sampleRate = 44100
    private val chunkFrames = 2205 // 0.05s per chunk
    private val chunkSeconds = chunkFrames.toDouble() / sampleRate

    // Transport mirror, confined to the service thread.
    private var track = 0
    private var playing = false
    private var frozenPosition = 0.0
    private var positionRevision = -1
    private var duration = 0.0
    private var startPosition = 0.0
    private var startClockNanos = 0L
    private var renderedSongEnd = 0.0
    private var preset = presetFor(0)
    private var stepDur = 0.25
    private var lastSent = -1.0

    private var audioTrack: AudioTrack? = null
    private val writeBuffer = FloatArray(chunkFrames)

    @Volatile
    private var running = true
    private val wakeMonitor = Object()

    private val thread = Thread({
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        run()
    }, "deng-audio")

    fun start() {
        thread.start()
    }

    fun nudge() {
        synchronized(wakeMonitor) { wakeMonitor.notify() }
    }

    fun stop() {
        running = false
        nudge()
    }

    // MARK: intent parsing

    private fun parseIntent(json: String): Intent? {
        if (json.isEmpty()) return null
        return try {
            val obj = JSONObject(json)
            Intent(
                track = obj.getInt("track"),
                playing = obj.getBoolean("playing"),
                position = obj.getDouble("position"),
                positionRevision = obj.getInt("position_revision"),
                duration = obj.getDouble("duration"),
            )
        } catch (_: Exception) {
            null
        }
    }

    // MARK: synth (mirrors webcanvas/audio.js)

    private fun presetFor(id: Int): Preset {
        return when (id) {
            1 -> Preset(
                220.0, 112.0, Wave.TRIANGLE,
                listOf(0.0, null, 3.0, null, 5.0, null, 7.0, null, 10.0, null, 7.0, null, 5.0, null, 3.0, null),
                listOf(0.0, -5.0, -3.0, -5.0),
            )
            2 -> Preset(
                261.625565, 96.0, Wave.SINE,
                listOf(0.0, null, 4.0, null, 7.0, null, 9.0, null, 7.0, null, 4.0, null, 2.0, null, 4.0, null),
                listOf(0.0, -7.0, -5.0, -7.0),
            )
            3 -> Preset(
                174.614116, 124.0, Wave.SQUARE,
                listOf(0.0, null, 2.0, null, 3.0, null, 7.0, null, 8.0, null, 7.0, null, 3.0, null, 2.0, null),
                listOf(0.0, -2.0, -4.0, -7.0),
            )
            else -> {
                val n = abs(id)
                val roots = listOf(196.0, 220.0, 233.08188, 246.941651)
                Preset(
                    roots[n % roots.size], (104 + (n % 3) * 8).toDouble(),
                    if (n % 2 == 0) Wave.TRIANGLE else Wave.SINE,
                    listOf(0.0, null, 3.0, null, 7.0, null, 10.0, null, 7.0, null, 5.0, null, 3.0, null),
                    listOf(0.0, -5.0, -7.0, -5.0),
                )
            }
        }
    }

    private fun semitone(root: Double, offset: Double) = root * 2.0.pow(offset / 12.0)

    private fun oscillator(wave: Wave, phase: Double): Double = when (wave) {
        Wave.SINE -> sin(phase)
        Wave.SQUARE -> sign(sin(phase))
        Wave.TRIANGLE -> (2.0 / Math.PI) * kotlin.math.asin(sin(phase))
    }

    private fun voiceSample(wave: Wave, freq: Double, dt: Double, dur: Double, volume: Double): Double {
        if (dt < 0 || dt >= dur) return 0.0
        val attack = min(1.0, dt / 0.018)
        val decay = exp(-5.0 * dt / dur)
        return volume * attack * decay * oscillator(wave, 2.0 * Math.PI * freq * dt)
    }

    // The mixed amplitude at an absolute song position, master gain included.
    private fun mixSample(songPos: Double): Double {
        if (songPos < 0) return 0.0
        val step = floor(songPos / stepDur)
        var sample = 0.0

        val melodyIndex = step.toInt() % 16
        preset.melody.getOrNull(melodyIndex)?.let { offset ->
            val dt = songPos - step * stepDur
            val volume = if (preset.wave == Wave.SQUARE) 0.055 else 0.12
            sample += voiceSample(preset.wave, semitone(preset.root, offset + 12), dt, stepDur * 0.82, volume)
        }

        val bassStep = floor(step / 4) * 4
        val bassOffset = preset.bass[(bassStep / 4).toInt() % preset.bass.size]
        sample += voiceSample(Wave.SINE, semitone(preset.root / 2, bassOffset), songPos - bassStep * stepDur, stepDur * 1.7, 0.11)

        val stepInBar = step.toInt() % 16
        val harmonyOffset = (stepInBar % 8 - 4 + 8) % 8
        val harmonyStep = step - harmonyOffset
        if (harmonyStep >= 0) {
            preset.melody.getOrNull(harmonyStep.toInt() % 16)?.let { melodyOff ->
                val dt = songPos - harmonyStep * stepDur
                sample += voiceSample(Wave.TRIANGLE, semitone(preset.root, melodyOff + 19), dt, stepDur * 0.55, 0.04)
            }
        }

        return sample * 0.22
    }

    // MARK: transport

    private fun nowNanos() = System.nanoTime()

    private fun position(): Double {
        if (!playing) return frozenPosition
        val elapsed = maxOf(0.0, (nowNanos() - startClockNanos) / 1e9)
        return min(duration, startPosition + elapsed)
    }

    private fun ensureTrack(): Boolean {
        if (audioTrack != null) return true
        val minBuffer = AudioTrack.getMinBufferSize(sampleRate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_FLOAT)
        val bufferBytes = maxOf(minBuffer, sampleRate / 2 * 4) // at least ~0.5s
        val track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(sampleRate)
                    .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(bufferBytes)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
        if (track.state != AudioTrack.STATE_INITIALIZED) {
            Log.w("DengAudio", "AudioTrack init failed")
            track.release()
            return false
        }
        audioTrack = track
        return true
    }

    // Hard reset of the queued audio: positions re-anchor and chunks render
    // fresh from the new transport. Every transition funnels here, so there
    // is exactly one playback-state code path.
    private fun restartPlayback(at: Double, intent: Intent) {
        if (!ensureTrack()) return
        val track = audioTrack ?: return
        preset = presetFor(intent.track)
        stepDur = 60.0 / preset.bpm / 2.0
        if (track.playState == AudioTrack.PLAYSTATE_PLAYING) track.pause()
        track.flush()
        this.track = intent.track
        duration = intent.duration
        positionRevision = intent.positionRevision
        startPosition = at
        startClockNanos = nowNanos() + 80_000_000L // 80ms scheduling lead
        renderedSongEnd = at
        frozenPosition = at
        playing = true
        track.play()
    }

    private fun pausePlayback(): Double {
        val at = position()
        audioTrack?.let { track ->
            if (track.playState == AudioTrack.PLAYSTATE_PLAYING) track.pause()
            track.flush()
        }
        playing = false
        frozenPosition = at
        startPosition = at
        return at
    }

    private fun adoptPaused(intent: Intent) {
        audioTrack?.let { track ->
            if (track.playState == AudioTrack.PLAYSTATE_PLAYING) track.pause()
            track.flush()
        }
        track = intent.track
        playing = false
        frozenPosition = intent.position
        startPosition = intent.position
        positionRevision = intent.positionRevision
        duration = intent.duration
    }

    private fun sendPosition(value: Double, force: Boolean = false) {
        if (!force && abs(value - lastSent) < 0.05) return
        lastSent = value
        core.postAudioPosition(value)
    }

    private fun finish() {
        audioTrack?.let { track ->
            if (track.playState == AudioTrack.PLAYSTATE_PLAYING) track.pause()
            track.flush()
        }
        playing = false
        frozenPosition = duration
        startPosition = duration
        sendPosition(duration, force = true)
    }

    // Render and write whatever fits up to the lookahead horizon. Writes are
    // non-blocking: nothing here may ever stall the reconcile loop.
    private fun scheduleAhead() {
        if (!playing) return
        val track = audioTrack ?: return
        val horizon = position() + 0.3
        var framesWrittenThisTick = 0
        while (renderedSongEnd < min(horizon, duration) && framesWrittenThisTick < sampleRate / 2) {
            for (frame in 0 until chunkFrames) {
                writeBuffer[frame] = mixSample(renderedSongEnd + frame.toDouble() / sampleRate).toFloat()
            }
            val written = track.write(writeBuffer, 0, chunkFrames, AudioTrack.WRITE_NON_BLOCKING)
            if (written <= 0) return // buffer full or error; next tick retries
            if (written < chunkFrames) {
                // Partial writes are dropped rather than re-queued: a torn
                // 50ms chunk once per buffer-full transition is inaudible
                // next to the simplicity of a chunk-aligned stream.
                Log.w("DengAudio", "partial chunk write: $written")
            }
            renderedSongEnd += chunkSeconds
            framesWrittenThisTick += chunkFrames
        }
    }

    private fun sync() {
        val intent = parseIntent(core.audioIntent()) ?: return

        val trackChanged = intent.track != track
        val positionReset = intent.positionRevision != positionRevision
        if (trackChanged || positionReset) {
            if (intent.playing) {
                restartPlayback(intent.position, intent)
            } else {
                adoptPaused(intent)
            }
            return
        }

        duration = intent.duration

        if (intent.playing && !playing) {
            restartPlayback(intent.position, intent)
        } else if (!intent.playing && playing) {
            val at = pausePlayback()
            sendPosition(at, force = true)
        }
    }

    private fun run() {
        // The first probe doubles as feature detection: an empty intent means
        // this demo exports no audio contract and the service retires.
        if (parseIntent(core.audioIntent()) == null) {
            Log.i("DengAudio", "no audio contract; service disabled")
            return
        }
        while (running) {
            if (playing) {
                scheduleAhead()
                val current = position()
                if (current >= duration) {
                    finish()
                } else {
                    sendPosition(current)
                }
            }
            sync()
            synchronized(wakeMonitor) {
                try {
                    wakeMonitor.wait(40)
                } catch (_: InterruptedException) {
                    return
                }
            }
        }
    }
}
