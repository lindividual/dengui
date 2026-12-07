import test from 'node:test';
import assert from 'node:assert/strict';
import { createAudioService } from './audio.js';

function audioHarness(initialIntent) {
  const previousWindow = globalThis.window;
  const previousSetInterval = globalThis.setInterval;
  const previousClearInterval = globalThis.clearInterval;
  let timerTick = null;
  let intent = initialIntent;
  const positions = [];
  let repaints = 0;

  class Param {
    constructor(value = 0) {
      this.value = value;
    }
    setValueAtTime() {}
    exponentialRampToValueAtTime() {}
  }

  class FakeOscillator {
    constructor() {
      this.frequency = new Param();
      this.type = 'sine';
    }
    connect() {}
    disconnect() {}
    start(time) {
      this.startedAt = time;
    }
    stop(time) {
      this.stoppedAt = time;
      if (this.onended) queueMicrotask(() => this.onended());
    }
  }

  class FakeGain {
    constructor() {
      this.gain = new Param();
    }
    connect() {}
    disconnect() {}
  }

  class FakeAudioContext {
    static instances = [];
    constructor() {
      this.currentTime = 0;
      this.state = 'suspended';
      this.destination = {};
      FakeAudioContext.instances.push(this);
    }
    createOscillator() {
      return new FakeOscillator();
    }
    createGain() {
      return new FakeGain();
    }
    resume() {
      this.state = 'running';
      return Promise.resolve();
    }
  }

  globalThis.window = { AudioContext: FakeAudioContext };
  globalThis.setInterval = fn => {
    timerTick = fn;
    return 1;
  };
  globalThis.clearInterval = () => {};

  const service = createAudioService(
    {
      deng_audio_intent: () => JSON.stringify(intent),
      deng_audio_position: position => positions.push(position),
    },
    () => {
      repaints += 1;
    },
  );

  return {
    service,
    positions,
    get repaints() {
      return repaints;
    },
    context() {
      return FakeAudioContext.instances.at(-1);
    },
    tick() {
      timerTick();
    },
    setIntent(next) {
      intent = next;
    },
    cleanup() {
      globalThis.window = previousWindow;
      globalThis.setInterval = previousSetInterval;
      globalThis.clearInterval = previousClearInterval;
    },
  };
}

test('audio service is absent without the entry contract', () => {
  assert.equal(createAudioService({}, () => {}), null);
});

test('host clock drives mirrored positions and pause keeps the host position', () => {
  const h = audioHarness({
    track: 1,
    playing: false,
    position: 0,
    position_revision: 0,
    duration: 30,
  });
  try {
    assert.equal(h.service.state().context, 'uncreated');

    h.setIntent({
      track: 1,
      playing: true,
      position: 0,
      position_revision: 0,
      duration: 30,
    });
    h.service.sync();
    assert.equal(h.service.state().playing, true);
    h.tick();
    assert.ok(h.service.state().voices > 0, 'scheduler did not produce audible voices');

    h.context().currentTime = 1.0;
    h.tick();
    const hostPosition = h.service.state().position;
    assert.ok(hostPosition > 0.8 && hostPosition < 1.0, `bad host position ${hostPosition}`);
    assert.ok(Math.abs(h.positions.at(-1) - hostPosition) < 0.001);

    h.setIntent({
      track: 1,
      playing: false,
      position: 0.5,
      position_revision: 0,
      duration: 30,
    });
    h.service.sync();
    const paused = h.service.state();
    assert.equal(paused.playing, false);
    assert.ok(Math.abs(paused.position - hostPosition) < 0.05,
      `pause snapped back to stale mirror: ${hostPosition} -> ${paused.position}`);
    assert.ok(Math.abs(h.positions.at(-1) - paused.position) < 0.001);
  } finally {
    h.cleanup();
  }
});

test('position revision applies explicit resets and host detects track end', () => {
  const h = audioHarness({
    track: 1,
    playing: true,
    position: 10,
    position_revision: 0,
    duration: 30,
  });
  try {
    h.service.sync();
    h.setIntent({
      track: 1,
      playing: true,
      position: 0,
      position_revision: 1,
      duration: 30,
    });
    h.service.sync();
    assert.equal(h.service.state().positionRevision, 1);
    assert.equal(h.service.state().position, 0);

    h.context().currentTime = 31.0;
    h.tick();
    assert.equal(h.service.state().playing, false);
    assert.equal(h.service.state().position, 30);
    assert.equal(h.positions.at(-1), 30);
    assert.ok(h.repaints > 0);
  } finally {
    h.cleanup();
  }
});
