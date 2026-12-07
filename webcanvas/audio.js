// dengui web audio service v0.
//
// Contract: an app exports deng_audio_intent() -> JSON and
// deng_audio_position(position). The intent is desired transport state; this
// service reconciles real audio against it. AudioContext.currentTime is the
// authoritative clock — MoonBit never advances playback by itself, it only
// mirrors positions pushed through deng_audio_position.
//
// The demo has no recorded assets, so the web reference service renders a
// small procedural synth arrangement keyed by the opaque track id. That is a
// host implementation detail; the transport contract does not prescribe how
// a host produces sound.

const PRESETS = {
  1: {
    root: 220.0,
    bpm: 112,
    wave: 'triangle',
    melody: [0, null, 3, null, 5, null, 7, null, 10, null, 7, null, 5, null, 3, null],
    bass: [0, -5, -3, -5],
  },
  2: {
    root: 261.625565,
    bpm: 96,
    wave: 'sine',
    melody: [0, null, 4, null, 7, null, 9, null, 7, null, 4, null, 2, null, 4, null],
    bass: [0, -7, -5, -7],
  },
  3: {
    root: 174.614116,
    bpm: 124,
    wave: 'square',
    melody: [0, null, 2, null, 3, null, 7, null, 8, null, 7, null, 3, null, 2, null],
    bass: [0, -2, -4, -7],
  },
};

function presetFor(track) {
  if (PRESETS[track]) return PRESETS[track];
  const n = Number.isFinite(track) ? Math.abs(Math.trunc(track)) : 0;
  const roots = [196.0, 220.0, 233.08188, 246.941651];
  return {
    root: roots[n % roots.length],
    bpm: 104 + (n % 3) * 8,
    wave: n % 2 === 0 ? 'triangle' : 'sine',
    melody: [0, null, 3, null, 7, null, 10, null, 7, null, 5, null, 3, null],
    bass: [0, -5, -7, -5],
  };
}

function semitone(root, offset) {
  return root * Math.pow(2, offset / 12);
}

export function createAudioService(api, repaint) {
  if (
    typeof api.deng_audio_intent !== 'function' ||
    typeof api.deng_audio_position !== 'function'
  ) {
    return null;
  }

  let ctx = null;
  let master = null;
  const voices = new Set();
  const transport = {
    track: 0,
    playing: false,
    position: 0,
    positionRevision: -1,
    duration: 0,
    startPosition: 0,
    startClock: 0,
    stepIndex: 0,
    stepDuration: 0.25,
    preset: null,
  };
  let lastSent = -1;

  function intent() {
    try {
      const parsed = JSON.parse(api.deng_audio_intent());
      if (
        typeof parsed.track !== 'number' ||
        typeof parsed.playing !== 'boolean' ||
        typeof parsed.position !== 'number' ||
        typeof parsed.position_revision !== 'number' ||
        typeof parsed.duration !== 'number'
      ) {
        return null;
      }
      return parsed;
    } catch (_) {
      return null;
    }
  }

  function ensureContext() {
    if (ctx) return true;
    const AudioContextCtor = window.AudioContext || window.webkitAudioContext;
    if (!AudioContextCtor) return false;
    ctx = new AudioContextCtor();
    master = ctx.createGain();
    master.gain.value = 0.22;
    master.connect(ctx.destination);
    return true;
  }

  function position() {
    if (!transport.playing || !ctx) return transport.position;
    const elapsed = Math.max(0, ctx.currentTime - transport.startClock);
    return Math.min(
      transport.duration,
      transport.startPosition + elapsed,
    );
  }

  function stopVoices() {
    if (!ctx) {
      voices.clear();
      return;
    }
    const stopAt = ctx.currentTime + 0.03;
    for (const osc of voices) {
      try {
        osc.stop(stopAt);
      } catch (_) {
        // Already stopped voices are harmless; the ended hook will release them.
      }
    }
    voices.clear();
  }

  function scheduleNote(freq, time, duration, type, volume) {
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, time);
    gain.gain.setValueAtTime(0.0001, time);
    gain.gain.exponentialRampToValueAtTime(volume, time + 0.018);
    gain.gain.exponentialRampToValueAtTime(0.0001, time + duration);
    osc.connect(gain);
    gain.connect(master);
    osc.start(time);
    osc.stop(time + duration + 0.04);
    voices.add(osc);
    osc.onended = () => {
      voices.delete(osc);
      try {
        osc.disconnect();
        gain.disconnect();
      } catch (_) {
        // Disconnect is best-effort cleanup.
      }
    };
  }

  function scheduleStep(step, time) {
    const preset = transport.preset;
    const stepInBar = step % 16;
    const melodyOffset = preset.melody[stepInBar];
    if (melodyOffset !== null) {
      scheduleNote(
        semitone(preset.root, melodyOffset + 12),
        time,
        transport.stepDuration * 0.82,
        preset.wave,
        preset.wave === 'square' ? 0.055 : 0.12,
      );
    }
    if (stepInBar % 4 === 0) {
      const bassOffset = preset.bass[Math.floor(step / 4) % preset.bass.length];
      scheduleNote(
        semitone(preset.root / 2, bassOffset),
        time,
        transport.stepDuration * 1.7,
        'sine',
        0.11,
      );
    }
    if (stepInBar % 8 === 4 && melodyOffset !== null) {
      scheduleNote(
        semitone(preset.root, melodyOffset + 19),
        time,
        transport.stepDuration * 0.55,
        'triangle',
        0.04,
      );
    }
  }

  function scheduleAhead() {
    if (!transport.playing || !ctx || !transport.preset) return;
    const horizon = ctx.currentTime + 0.18;
    for (;;) {
      const songTime = transport.stepIndex * transport.stepDuration;
      if (songTime >= transport.duration) return;
      const audioTime = transport.startClock + (songTime - transport.startPosition);
      if (audioTime > horizon) return;
      if (audioTime >= ctx.currentTime - 0.05) {
        scheduleStep(transport.stepIndex, Math.max(audioTime, ctx.currentTime));
      }
      transport.stepIndex += 1;
    }
  }

  function start(track, startPosition, duration, positionRevision) {
    if (!ensureContext()) return;
    const preset = presetFor(track);
    stopVoices();
    transport.track = track;
    transport.playing = true;
    transport.position = startPosition;
    transport.positionRevision = positionRevision;
    transport.duration = duration;
    transport.startPosition = startPosition;
    transport.startClock = ctx.currentTime + 0.04;
    transport.stepDuration = 60 / preset.bpm / 2;
    transport.stepIndex = Math.max(
      0,
      Math.ceil((startPosition - 0.0001) / transport.stepDuration),
    );
    transport.preset = preset;
  }

  function pause() {
    const at = position();
    stopVoices();
    transport.playing = false;
    transport.position = at;
    transport.startPosition = at;
    return at;
  }

  function adoptPaused(next) {
    stopVoices();
    transport.track = next.track;
    transport.playing = false;
    transport.position = next.position;
    transport.positionRevision = next.position_revision;
    transport.startPosition = next.position;
    transport.duration = next.duration;
  }

  function sendPosition(value, force = false) {
    if (!force && Math.abs(value - lastSent) < 0.05) return;
    lastSent = value;
    api.deng_audio_position(value);
    repaint();
  }

  function finish() {
    stopVoices();
    transport.playing = false;
    transport.position = transport.duration;
    transport.startPosition = transport.duration;
    sendPosition(transport.duration, true);
  }

  function tick() {
    if (!ctx || !transport.playing) return;
    scheduleAhead();
    const current = position();
    if (current >= transport.duration) {
      finish();
    } else {
      sendPosition(current);
    }
  }

  function sync() {
    const next = intent();
    if (!next) return;

    if (next.playing) {
      if (!ensureContext()) return;
      if (ctx.state === 'suspended') {
        ctx.resume().catch(() => {});
      }
    }

    const trackChanged = next.track !== transport.track;
    const positionReset = next.position_revision !== transport.positionRevision;
    if (trackChanged || positionReset) {
      if (next.playing) {
        start(next.track, next.position, next.duration, next.position_revision);
      } else {
        adoptPaused(next);
      }
      return;
    }

    transport.duration = next.duration;

    if (next.playing && !transport.playing) {
      start(next.track, next.position, next.duration, next.position_revision);
      return;
    }
    if (!next.playing && transport.playing) {
      const at = pause();
      sendPosition(at, true);
      return;
    }
  }

  setInterval(tick, 80);

  sync();

  const service = {
    sync,
    state() {
      return {
        context: ctx ? ctx.state : 'uncreated',
        track: transport.track,
        playing: transport.playing,
        position: position(),
        positionRevision: transport.positionRevision,
        duration: transport.duration,
        voices: voices.size,
      };
    },
  };
  globalThis.dengui_audio_debug = service.state;
  return service;
}
