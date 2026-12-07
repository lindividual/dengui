import AVFoundation
import QuartzCore

// dengui Apple audio service v0 — shared by the macOS and iOS semantic hosts.
//
// Same contract as webcanvas/audio.js: the app exports deng_audio_intent()
// -> JSON (desired transport) and deng_audio_position(position) (authoritative
// mirror input). The host owns the clock — here CACurrentMediaTime in the
// mach timebase, which is exactly the domain AVAudioTime host times live in.
// MoonBit never advances playback by itself.
//
// Sound production is a host implementation detail. Like the web reference
// service this renders the same procedural synth arrangement, but instead of
// per-note oscillator nodes it evaluates the mix analytically: every voice
// is a pure function of song position (voices never overlap their own kind),
// so arbitrary time ranges can be rendered into PCM chunks and scheduled
// contiguously on a single AVAudioPlayerNode.

// MARK: - Synth model (mirrors webcanvas/audio.js presets)

private enum SynthWave {
  case sine, triangle, square
}

private struct SynthPreset {
  var root: Double
  var bpm: Double
  var wave: SynthWave
  var melody: [Double?]  // 16 steps, nil = rest
  var bass: [Double]
}

private func presetFor(_ track: Int) -> SynthPreset {
  switch track {
  case 1:
    return SynthPreset(
      root: 220.0, bpm: 112, wave: .triangle,
      melody: [0, nil, 3, nil, 5, nil, 7, nil, 10, nil, 7, nil, 5, nil, 3, nil],
      bass: [0, -5, -3, -5]
    )
  case 2:
    return SynthPreset(
      root: 261.625565, bpm: 96, wave: .sine,
      melody: [0, nil, 4, nil, 7, nil, 9, nil, 7, nil, 4, nil, 2, nil, 4, nil],
      bass: [0, -7, -5, -7]
    )
  case 3:
    return SynthPreset(
      root: 174.614116, bpm: 124, wave: .square,
      melody: [0, nil, 2, nil, 3, nil, 7, nil, 8, nil, 7, nil, 3, nil, 2, nil],
      bass: [0, -2, -4, -7]
    )
  default:
    let n = abs(track)
    let roots = [196.0, 220.0, 233.08188, 246.941651]
    return SynthPreset(
      root: roots[n % roots.count], bpm: Double(104 + (n % 3) * 8),
      wave: n % 2 == 0 ? .triangle : .sine,
      melody: [0, nil, 3, nil, 7, nil, 10, nil, 7, nil, 5, nil, 3, nil],
      bass: [0, -5, -7, -5]
    )
  }
}

private func semitone(_ root: Double, _ offset: Double) -> Double {
  root * pow(2.0, offset / 12.0)
}

private func oscillator(_ wave: SynthWave, _ phase: Double) -> Double {
  switch wave {
  case .sine:
    return sin(phase)
  case .square:
    return sin(phase) >= 0 ? 1.0 : -1.0
  case .triangle:
    return (2.0 / Double.pi) * asin(sin(phase))
  }
}

// One voice's contribution at dt seconds after its note start. The envelope
// approximates the web version's exponential ramps: fast attack, exponential
// decay to silence at the note end.
private func voiceSample(
  wave: SynthWave, freq: Double, dt: Double, dur: Double, volume: Double
) -> Double {
  if dt < 0 || dt >= dur { return 0 }
  let attack = min(1.0, dt / 0.018)
  let decay = exp(-5.0 * dt / dur)
  return volume * attack * decay * oscillator(wave, 2.0 * Double.pi * freq * dt)
}

// The mixed amplitude at an absolute song position, master gain included.
private func mixSample(preset: SynthPreset, songPos: Double, stepDur: Double) -> Double {
  if songPos < 0 { return 0 }
  let step = floor(songPos / stepDur)
  var sample = 0.0

  // Melody: one voice per step at most, duration 0.82 steps — only the
  // current step can still be sounding.
  let melodyIndex = Int(step) % 16
  if melodyIndex >= 0, let offset = preset.melody[melodyIndex] {
    let dt = songPos - step * stepDur
    let volume = preset.wave == .square ? 0.055 : 0.12
    sample += voiceSample(
      wave: preset.wave, freq: semitone(preset.root, offset + 12),
      dt: dt, dur: stepDur * 0.82, volume: volume
    )
  }

  // Bass: starts on every fourth step, rings 1.7 steps — only the most
  // recent multiple-of-four step can still be sounding.
  let bassStep = floor(step / 4) * 4
  let bassOffset = preset.bass[Int(bassStep / 4) % preset.bass.count]
  let bassDt = songPos - bassStep * stepDur
  sample += voiceSample(
    wave: .sine, freq: semitone(preset.root / 2, bassOffset),
    dt: bassDt, dur: stepDur * 1.7, volume: 0.11
  )

  // Harmony: starts on stepInBar 4 and 12, rings 0.55 steps.
  let stepInBar = Int(step) % 16
  let harmonyPhase = stepInBar % 8
  let harmonyStep = step - Double((harmonyPhase - 4 + 8) % 8)
  if harmonyStep >= 0 {
    let harmonyIndex = Int(harmonyStep) % 16
    if harmonyIndex >= 0, let melodyOff = preset.melody[harmonyIndex] {
      let dt = songPos - harmonyStep * stepDur
      sample += voiceSample(
        wave: .triangle, freq: semitone(preset.root, melodyOff + 19),
        dt: dt, dur: stepDur * 0.55, volume: 0.04
      )
    }
  }

  return sample * 0.22
}

// MARK: - Transport intent

private struct AudioIntent {
  var track: Int
  var playing: Bool
  var position: Double
  var positionRevision: Int
  var duration: Double

  static func parse(_ json: String) -> AudioIntent? {
    guard !json.isEmpty,
          let data = json.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let track = (obj["track"] as? NSNumber)?.intValue,
          let playing = obj["playing"] as? Bool,
          let position = (obj["position"] as? NSNumber)?.doubleValue,
          let revision = (obj["position_revision"] as? NSNumber)?.intValue,
          let duration = (obj["duration"] as? NSNumber)?.doubleValue else {
      return nil
    }
    return AudioIntent(
      track: track, playing: playing, position: position,
      positionRevision: revision, duration: duration
    )
  }
}

// Verbose transport logging for host-side debugging; off unless explicitly on.
private let audioDebugLog = ProcessInfo.processInfo.environment["DENGUI_AUDIO_DEBUG"] != nil

// MARK: - The service

// Main-thread confined: the reconcile timer, the AVAudioPlayerNode schedule
// and the FFI bridges all live on one thread. Chunk rendering is a few
// thousand multiply-adds per tick — far too cheap to need a render thread.
final class DengAudioService {
  private let readIntent: () -> String
  private let pushPosition: (Double) -> Void

  private let sampleRate = 44100.0
  private let chunkFrames = 4410  // 0.1s per chunk
  private var engine: AVAudioEngine?
  private var player: AVAudioPlayerNode?
  private var format: AVAudioFormat?

  private var timer: Timer?

  // Transport mirror. `playing` here is the host's actual playback state,
  // which only ever follows the intent; positions flow the other way.
  private var track = 0
  private var playing = false
  private var frozenPosition = 0.0
  private var positionRevision = -1
  private var duration = 0.0
  private var startPosition = 0.0
  private var startClock = 0.0  // CACurrentMediaTime timebase
  private var renderedSongEnd = 0.0
  private var preset = presetFor(0)
  private var stepDur = 0.25
  private var lastSent = -1.0

  init(readIntent: @escaping () -> String, pushPosition: @escaping (Double) -> Void) {
    self.readIntent = readIntent
    self.pushPosition = pushPosition
  }

  // True when the entry exports a non-empty, well-formed intent right now.
  // Hosts use this once at launch to decide whether the tick fallback
  // should be suppressed.
  static func contractPresent(readIntent: () -> String) -> Bool {
    AudioIntent.parse(readIntent()) != nil
  }

  func start() {
    timer?.invalidate()
    let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
      self?.tick()
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    sync()
  }

  func invalidate() {
    timer?.invalidate()
    timer = nil
  }

  // MARK: clock and transport

  private func now() -> Double {
    CACurrentMediaTime()
  }

  private func position() -> Double {
    guard playing else { return frozenPosition }
    let elapsed = max(0.0, now() - startClock)
    return min(duration, startPosition + elapsed)
  }

  private func ensureEngine() -> Bool {
    if engine != nil { return true }
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    let format = AVAudioFormat(
      commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false
    )
    guard let format else { return false }
    engine.attach(player)
    engine.connect(player, to: engine.mainMixerNode, format: format)
    #if os(iOS)
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default)
      try session.setActive(true)
    } catch {
      fputs("dengui audio: AVAudioSession setup failed: \(error)\n", stderr)
      return false
    }
    #endif
    do {
      try engine.start()
    } catch {
      fputs("dengui audio: engine start failed: \(error)\n", stderr)
      return false
    }
    self.engine = engine
    self.player = player
    self.format = format
    return true
  }

  private func startPlayback(at startPosition: Double, intent: AudioIntent) {
    if audioDebugLog { fputs("dengui-audio start at \(startPosition)\n", stderr) }
    guard ensureEngine(), let player else { return }
    preset = presetFor(intent.track)
    stepDur = 60.0 / preset.bpm / 2.0
    player.stop()
    track = intent.track
    duration = intent.duration
    positionRevision = intent.positionRevision
    self.startPosition = startPosition
    startClock = now() + 0.08
    renderedSongEnd = startPosition
    frozenPosition = startPosition
    playing = true
    player.play()
  }

  private func pausePlayback() -> Double {
    if audioDebugLog { fputs("dengui-audio pause\n", stderr) }
    let at = position()
    player?.stop()
    playing = false
    frozenPosition = at
    startPosition = at
    return at
  }

  private func adoptPaused(_ intent: AudioIntent) {
    player?.stop()
    track = intent.track
    playing = false
    frozenPosition = intent.position
    startPosition = intent.position
    positionRevision = intent.positionRevision
    duration = intent.duration
  }

  private func sendPosition(_ value: Double, force: Bool = false) {
    if !force && abs(value - lastSent) < 0.05 { return }
    lastSent = value
    if audioDebugLog { fputs("dengui-audio push \(value) force=\(force) playing=\(playing)\n", stderr) }
    pushPosition(value)
  }

  private func finish() {
    player?.stop()
    playing = false
    frozenPosition = duration
    startPosition = duration
    sendPosition(duration, force: true)
  }

  // MARK: chunk rendering

  private func renderChunk(from songStart: Double) -> AVAudioPCMBuffer? {
    guard let format,
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(chunkFrames)),
          let channel = buffer.floatChannelData else { return nil }
    buffer.frameLength = UInt32(chunkFrames)
    let out = channel[0]
    for frame in 0..<chunkFrames {
      let songPos = songStart + Double(frame) / sampleRate
      out[frame] = Float(mixSample(preset: preset, songPos: songPos, stepDur: stepDur))
    }
    return buffer
  }

  private func scheduleAhead() {
    guard playing, let player else { return }
    let horizon = position() + 0.30
    var scheduled = 0
    while renderedSongEnd < min(horizon, duration) && scheduled < 8 {
      guard let chunk = renderChunk(from: renderedSongEnd) else { return }
      let chunkClock = startClock + (renderedSongEnd - startPosition)
      let when = AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: chunkClock))
      player.scheduleBuffer(chunk, at: when, options: [], completionHandler: nil)
      renderedSongEnd += Double(chunkFrames) / sampleRate
      scheduled += 1
    }
  }

  // MARK: reconcile

  private func tick() {
    if playing {
      scheduleAhead()
      let current = position()
      if current >= duration {
        finish()
      } else {
        sendPosition(current)
      }
    }
    sync()
  }

  func sync() {
    guard let intent = AudioIntent.parse(readIntent()) else { return }

    let trackChanged = intent.track != track
    let positionReset = intent.positionRevision != positionRevision
    if trackChanged || positionReset {
      if intent.playing {
        startPlayback(at: intent.position, intent: intent)
      } else {
        adoptPaused(intent)
      }
      return
    }

    duration = intent.duration

    if intent.playing && !playing {
      startPlayback(at: intent.position, intent: intent)
    } else if !intent.playing && playing {
      let at = pausePlayback()
      sendPosition(at, force: true)
    }
  }
}
