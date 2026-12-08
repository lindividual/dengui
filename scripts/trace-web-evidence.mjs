// End-to-end web DOM trace evidence harness.
//
// This script deliberately uses Chrome's real input pipeline rather than
// synthesizing application messages. It installs capture-only DOM listeners
// before the app loads, drives pointer/wheel input through CDP, translates the
// observed DOM semantics into dengui semantic intents, and can hand the
// persistent trace to trace_tool for headless replay/final-state validation.

import { spawn, spawnSync } from 'node:child_process';
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import http from 'node:http';
import { tmpdir } from 'node:os';
import { dirname, join, normalize, relative, resolve, sep } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const defaultDist = join(repoRoot, 'dist', 'virtualprobe-dom');
const defaultRunOut = join(
  repoRoot,
  '_build',
  'trace-evidence',
  'virtualprobe-web-dom-real-input.trace.json',
);

const chromeCandidates = [
  process.env.CHROME_BIN,
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/usr/bin/google-chrome',
  '/usr/bin/google-chrome-stable',
  '/usr/bin/chromium',
  '/usr/bin/chromium-browser',
].filter(Boolean);

function fail(message) {
  throw new Error(message);
}

function wait(ms) {
  return new Promise(resolveWait => setTimeout(resolveWait, ms));
}

function findChrome() {
  const chrome = chromeCandidates.find(path => existsSync(path));
  if (!chrome) {
    fail('No Chrome/Chromium binary found; set CHROME_BIN to run web trace evidence.');
  }
  return chrome;
}

function contentType(pathname) {
  if (pathname.endsWith('.html')) return 'text/html; charset=utf-8';
  if (pathname.endsWith('.js')) return 'text/javascript; charset=utf-8';
  if (pathname.endsWith('.json')) return 'application/json; charset=utf-8';
  return 'text/plain; charset=utf-8';
}

function serveStatic(root) {
  const normalizedRoot = resolve(root);
  return http.createServer((request, response) => {
    const url = new URL(request.url || '/', 'http://127.0.0.1');
    const pathname = url.pathname === '/' ? '/index.html' : url.pathname;
    const file = resolve(join(normalizedRoot, normalize(pathname)));
    if (!file.startsWith(normalizedRoot + sep) && file !== normalizedRoot) {
      response.statusCode = 403;
      response.end('forbidden');
      return;
    }
    if (!existsSync(file)) {
      response.statusCode = 404;
      response.end('not found');
      return;
    }
    response.setHeader('content-type', contentType(file));
    response.end(readFileSync(file));
  });
}

async function listen(server) {
  await new Promise(resolveListen => server.listen(0, '127.0.0.1', resolveListen));
  return server.address().port;
}

async function openCdpSocket(wsUrl) {
  const socket = new WebSocket(wsUrl);
  await new Promise((resolveOpen, rejectOpen) => {
    socket.addEventListener('open', resolveOpen, { once: true });
    socket.addEventListener('error', rejectOpen, { once: true });
  });
  let nextId = 0;
  const pending = new Map();
  socket.addEventListener('message', event => {
    const message = JSON.parse(event.data);
    if (!message.id || !pending.has(message.id)) return;
    const { resolveCommand, rejectCommand } = pending.get(message.id);
    pending.delete(message.id);
    if (message.error) {
      rejectCommand(new Error(`${message.error.message}: ${message.error.data || ''}`));
    } else {
      resolveCommand(message.result || {});
    }
  });
  return {
    send(method, params = {}) {
      nextId += 1;
      const id = nextId;
      socket.send(JSON.stringify({ id, method, params }));
      return new Promise((resolveCommand, rejectCommand) => {
        const timer = setTimeout(() => {
          pending.delete(id);
          rejectCommand(new Error(`CDP ${method} timed out`));
        }, 8000);
        pending.set(id, {
          resolveCommand: value => {
            clearTimeout(timer);
            resolveCommand(value);
          },
          rejectCommand: error => {
            clearTimeout(timer);
            rejectCommand(error);
          },
        });
      });
    },
    close() {
      socket.close();
    },
  };
}

async function browserWebsocketUrl(processHandle, profile) {
  let stderr = '';
  processHandle.stderr.on('data', chunk => {
    stderr += chunk.toString();
  });
  const activePort = join(profile, 'DevToolsActivePort');
  const deadline = Date.now() + 10000;
  while (Date.now() < deadline) {
    if (existsSync(activePort)) {
      const lines = readFileSync(activePort, 'utf8').split(/\r?\n/);
      if (lines[0] && lines[1]) return `ws://127.0.0.1:${lines[0]}${lines[1]}`;
    }
    if (processHandle.exitCode !== null) {
      fail(`Chrome exited before DevTools startup (${processHandle.exitCode})\n${stderr}`);
    }
    await wait(100);
  }
  fail(`Chrome did not expose a DevTools websocket\n${stderr}`);
}

// This function is stringified and evaluated in the page before the app bundle
// loads. It must remain self-contained: no closure or Node references.
function installBrowserTraceCapture() {
  window.__dengTraceEvents = [];
  window.__dengTraceInstrumented = false;
  const record = event => {
    event.at = performance.now();
    window.__dengTraceEvents.push(event);
  };
  const instrument = () => {
    if (window.__dengTraceInstrumented) return;
    const hover = document.querySelector('[data-testid="probe.hover"]');
    const list = document.querySelector('[data-testid="probe.list"]');
    if (!hover || !list) return;
    window.__dengTraceInstrumented = true;
    record({ type: 'instrumented', height: list.clientHeight });
    window.__dengTraceResizeObserver = new ResizeObserver(() => {
      record({
        type: 'viewport',
        test_id: 'probe.list',
        height: list.clientHeight,
      });
    });
    window.__dengTraceResizeObserver.observe(list);
    hover.addEventListener('mouseenter', () => {
      record({ type: 'mouseenter', test_id: 'probe.hover' });
    });
    hover.addEventListener('mouseleave', () => {
      record({ type: 'mouseleave', test_id: 'probe.hover' });
    });
    list.addEventListener('wheel', event => {
      record({
        type: 'wheel',
        test_id: 'probe.list',
        x: event.clientX,
        y: event.clientY,
        dx: event.deltaX,
        dy: event.deltaY,
      });
    }, true);
    list.addEventListener('scroll', () => {
      record({
        type: 'scroll',
        test_id: 'probe.list',
        offset: list.scrollTop,
      });
    });
  };
  window.__dengTraceMutationObserver = new MutationObserver(instrument);
  const start = () => {
    if (document.documentElement) {
      window.__dengTraceMutationObserver.observe(document.documentElement, {
        childList: true,
        subtree: true,
      });
    }
    instrument();
  };
  if (document.documentElement) {
    start();
  } else {
    document.addEventListener('DOMContentLoaded', start, { once: true });
  }
}

async function evaluate(client, expression, awaitPromise = false) {
  const result = await client.send('Runtime.evaluate', {
    expression,
    returnByValue: true,
    awaitPromise,
  });
  if (result.exceptionDetails) {
    fail(`browser evaluation failed: ${JSON.stringify(result.exceptionDetails)}`);
  }
  return result.result ? result.result.value : undefined;
}

async function readState(client) {
  const state = await evaluate(
    client,
    "import('./bundle.js').then(m=>JSON.parse(m.deng_state()))",
    true,
  );
  if (!state || typeof state !== 'object') fail('virtualprobe did not expose a state object');
  return state;
}

async function waitForState(client, description, predicate, timeoutMs = 5000) {
  const deadline = Date.now() + timeoutMs;
  let state = await readState(client);
  while (Date.now() < deadline) {
    if (predicate(state)) return state;
    await wait(80);
    state = await readState(client);
  }
  fail(`timed out waiting for ${description}; last state: ${JSON.stringify(state)}`);
}

async function waitForExpression(client, description, expression, timeoutMs = 5000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (await evaluate(client, expression)) return;
    await wait(80);
  }
  fail(`timed out waiting for ${description}`);
}

async function readMetrics(client) {
  const metrics = await evaluate(client, `(() => {
    const h = document.querySelector('[data-testid="probe.hover"]');
    const l = document.querySelector('[data-testid="probe.list"]');
    if (!h || !l) return { missing: true };
    const hr = h.getBoundingClientRect();
    const lr = l.getBoundingClientRect();
    return {
      missing: false,
      hx: hr.x + hr.width / 2,
      hy: hr.y + hr.height / 2,
      lx: lr.x + lr.width / 2,
      ly: lr.y + lr.height / 2,
      clientHeight: l.clientHeight,
      scrollTop: l.scrollTop,
      innerWidth,
      innerHeight,
      userAgent: navigator.userAgent,
    };
  })()`);
  if (!metrics || metrics.missing) fail('virtualprobe DOM nodes missing during trace capture');
  return metrics;
}

async function mouse(client, type, x, y, extra = {}) {
  await client.send('Input.dispatchMouseEvent', {
    type,
    x,
    y,
    button: 'none',
    clickCount: 0,
    ...extra,
  });
}

function closeEnough(a, b, tolerance = 0.001) {
  return Math.abs(Number(a) - Number(b)) <= tolerance;
}

function eventsOfType(observedEvents, type) {
  return observedEvents.filter(event => event && event.type === type);
}

export function translateCapturedEvents(observedEvents) {
  const translated = [];
  observedEvents.forEach((event, index) => {
    if (!event || typeof event !== 'object') return;
    const base = {
      cmd: '',
      request: {},
      ok: true,
      source_capture_index: index,
    };
    if (event.type === 'viewport' && event.test_id === 'probe.list') {
      translated.push({
        ...base,
        cmd: 'ui_viewport',
        request: {
          cmd: 'ui_viewport',
          test_id: 'probe.list',
          height: event.height,
        },
      });
    } else if (event.type === 'mouseenter' && event.test_id === 'probe.hover') {
      translated.push({
        ...base,
        cmd: 'ui_hover',
        request: {
          cmd: 'ui_hover',
          test_id: 'probe.hover',
          hovered: true,
        },
      });
    } else if (event.type === 'mouseleave' && event.test_id === 'probe.hover') {
      translated.push({
        ...base,
        cmd: 'ui_hover',
        request: {
          cmd: 'ui_hover',
          test_id: 'probe.hover',
          hovered: false,
        },
      });
    } else if (event.type === 'wheel' && event.test_id === 'probe.list') {
      translated.push({
        ...base,
        cmd: 'wheel',
        request: {
          cmd: 'wheel',
          x: event.x,
          y: event.y,
          dx: event.dx,
          dy: event.dy,
        },
      });
    } else if (event.type === 'scroll' && event.test_id === 'probe.list') {
      translated.push({
        ...base,
        cmd: 'ui_scroll',
        request: {
          cmd: 'ui_scroll',
          test_id: 'probe.list',
          offset: event.offset,
        },
      });
    }
  });
  translated.forEach((event, index) => {
    event.seq = index + 1;
  });
  return translated;
}

export function validateCapturedSession(observedEvents, finalState, metrics, intermediate) {
  const viewports = eventsOfType(observedEvents, 'viewport');
  const scrolls = eventsOfType(observedEvents, 'scroll');
  const wheels = eventsOfType(observedEvents, 'wheel');
  const enters = eventsOfType(observedEvents, 'mouseenter');
  const leaves = eventsOfType(observedEvents, 'mouseleave');
  if (viewports.length === 0) fail('capture contains no real viewport measurement');
  if (wheels.length === 0) fail('capture contains no real DOM wheel input');
  if (scrolls.length === 0) fail('capture contains no real DOM scroll result');
  if (enters.length === 0 || leaves.length === 0) {
    fail('capture does not contain both real hover enter and leave DOM events');
  }
  if (!intermediate.hover_entered) {
    fail('real pointer input never set the virtualprobe model to hovered=true');
  }
  if (!intermediate.hover_left) {
    fail('real pointer input never returned the virtualprobe model to hovered=false');
  }
  if (finalState.viewport_events !== viewports.length) {
    fail(
      `captured viewport count ${viewports.length} does not explain model count ${finalState.viewport_events}`,
    );
  }
  if (finalState.scroll_events !== scrolls.length) {
    fail(
      `captured scroll count ${scrolls.length} does not explain model count ${finalState.scroll_events}`,
    );
  }
  const lastViewport = viewports[viewports.length - 1];
  const lastScroll = scrolls[scrolls.length - 1];
  if (!closeEnough(finalState.viewport_height, lastViewport.height)) {
    fail(
      `final model viewport ${finalState.viewport_height} does not match captured height ${lastViewport.height}`,
    );
  }
  if (!closeEnough(finalState.viewport_height, metrics.clientHeight)) {
    fail(
      `final model viewport ${finalState.viewport_height} does not match DOM clientHeight ${metrics.clientHeight}`,
    );
  }
  if (!closeEnough(finalState.scroll_offset, lastScroll.offset)) {
    fail(
      `final model scroll ${finalState.scroll_offset} does not match captured offset ${lastScroll.offset}`,
    );
  }
  if (!closeEnough(finalState.scroll_offset, metrics.scrollTop)) {
    fail(
      `final model scroll ${finalState.scroll_offset} does not match DOM scrollTop ${metrics.scrollTop}`,
    );
  }
  if (finalState.hovered !== false) {
    fail(`capture should end unhovered, got ${JSON.stringify(finalState)}`);
  }
}

export function buildTrace({
  observedEvents,
  finalState,
  metrics,
  outPath,
  capturedAt,
}) {
  const events = translateCapturedEvents(observedEvents);
  if (!events.some(event => event.cmd === 'ui_scroll')) {
    fail('translation produced no ui_scroll semantic intent');
  }
  if (!events.some(event => event.cmd === 'wheel')) {
    fail('translation did not preserve the raw wheel input as audit-only evidence');
  }
  const outputDisplayPath = outPath
    ? relative(repoRoot, outPath) || outPath
    : '<stdout/temp>';
  return {
    format: 'dengui-trace-v1',
    boundary: 'semantic_intent_only',
    app: 'virtualprobe',
    capture: {
      kind: 'web-dom-real-input',
      capture_format_version: 1,
      captured_at: capturedAt,
      captured_by: 'scripts/trace-web-evidence.mjs',
      recapture_command:
        `./scripts/build-dom.sh && node scripts/trace-web-evidence.mjs capture --out ${outputDisplayPath}`,
      host_input_path:
        'CDP Input.dispatchMouseEvent -> Chromium input pipeline -> DOM mouseenter/mouseleave/wheel/scroll listeners -> existing deng_ui_event host path',
      event_ok_meaning:
        'true means capture validation observed the corresponding production model effect through deng_state and DOM metrics; ui_* entries are explicit translations of observed host events, not literal debug-command responses recorded during capture',
      translation_policy: {
        viewport:
          'observed ResizeObserver clientHeight measurement on probe.list becomes ui_viewport',
        hover:
          'real mouseenter/mouseleave on probe.hover becomes ui_hover with an explicit boolean payload',
        scroll:
          'real scroll listener offset on probe.list becomes ui_scroll with that exact offset',
        wheel:
          'the raw DOM wheel event is preserved only as a non-replayable audit entry; replay never reconstructs coordinates as truth',
      },
      emulated_viewport: {
        width: 520,
        height: 720,
        device_scale_factor: 1,
      },
      browser_user_agent: metrics.userAgent,
      browser_viewport: {
        inner_width: metrics.innerWidth,
        inner_height: metrics.innerHeight,
      },
      observed_events: observedEvents,
      final_browser_state: finalState,
      final_dom_metrics: {
        clientHeight: metrics.clientHeight,
        scrollTop: metrics.scrollTop,
      },
    },
    events,
    headless_expect_state: {
      scroll_offset: finalState.scroll_offset,
      viewport_height: finalState.viewport_height,
      hovered: finalState.hovered,
      scroll_events: finalState.scroll_events,
      viewport_events: finalState.viewport_events,
    },
  };
}

async function captureSession({ dist }) {
  if (!existsSync(join(dist, 'index.html')) || !existsSync(join(dist, 'bundle.js'))) {
    fail(`missing ${dist}; build it first with ./scripts/build-dom.sh`);
  }
  const chrome = findChrome();
  const server = serveStatic(dist);
  const port = await listen(server);
  const profile = mkdtempSync(join(tmpdir(), 'dengui-trace-chrome-'));
  const browser = spawn(chrome, [
    '--headless=new',
    '--disable-gpu',
    '--disable-dev-shm-usage',
    '--no-sandbox',
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-component-update',
    '--remote-debugging-port=0',
    `--user-data-dir=${profile}`,
    'about:blank',
  ], { stdio: ['ignore', 'ignore', 'pipe'] });
  let targetSocket = null;
  try {
    const browserWs = await browserWebsocketUrl(browser, profile);
    const debugPort = new URL(browserWs).port;
    const created = await fetch(
      `http://127.0.0.1:${debugPort}/json/new?${encodeURIComponent('about:blank')}`,
      { method: 'PUT' },
    );
    if (!created.ok) fail(`CDP target creation failed with HTTP ${created.status}`);
    const target = await created.json();
    targetSocket = await openCdpSocket(target.webSocketDebuggerUrl);
    await targetSocket.send('Runtime.enable');
    await targetSocket.send('Page.enable');
    await targetSocket.send('Emulation.setDeviceMetricsOverride', {
      width: 520,
      height: 720,
      deviceScaleFactor: 1,
      mobile: false,
    });
    await targetSocket.send('Page.addScriptToEvaluateOnNewDocument', {
      source: `(${installBrowserTraceCapture.toString()})()`,
    });
    await targetSocket.send('Page.navigate', {
      url: `http://127.0.0.1:${port}/index.html`,
    });

    await waitForExpression(
      targetSocket,
      'pre-input trace instrumentation',
      'window.__dengTraceInstrumented === true',
    );
    const initial = await waitForState(
      targetSocket,
      'initial viewport fact',
      state => state.viewport_events >= 1,
    );
    const initialMetrics = await readMetrics(targetSocket);
    if (!closeEnough(initial.viewport_height, initialMetrics.clientHeight)) {
      fail(
        `initial model viewport ${initial.viewport_height} does not match DOM clientHeight ${initialMetrics.clientHeight}`,
      );
    }

    const intermediate = { hover_entered: false, hover_left: false };
    await mouse(targetSocket, 'mouseMoved', initialMetrics.hx, initialMetrics.hy);
    await waitForState(targetSocket, 'hover enter', state => state.hovered === true);
    intermediate.hover_entered = true;

    await mouse(targetSocket, 'mouseMoved', initialMetrics.lx, initialMetrics.ly);
    await waitForState(targetSocket, 'hover leave', state => state.hovered === false);
    intermediate.hover_left = true;

    await mouse(targetSocket, 'mouseWheel', initialMetrics.lx, initialMetrics.ly, {
      deltaX: 0,
      deltaY: 480,
    });
    await waitForState(
      targetSocket,
      'scroll input',
      state => state.scroll_offset > 0 && state.scroll_events >= 1,
    );
    // Let scroll rendering, any tail events, and the capture listeners settle.
    await wait(700);

    const finalState = await readState(targetSocket);
    const metrics = await readMetrics(targetSocket);
    const observedEvents = await evaluate(targetSocket, 'window.__dengTraceEvents');
    if (!Array.isArray(observedEvents)) fail('browser did not expose captured trace events');
    validateCapturedSession(observedEvents, finalState, metrics, intermediate);
    return {
      observedEvents,
      finalState,
      metrics,
      intermediate,
    };
  } finally {
    if (targetSocket) targetSocket.close();
    if (browser.exitCode === null) {
      browser.kill('SIGTERM');
      await Promise.race([
        new Promise(resolveExit => browser.once('exit', resolveExit)),
        wait(1500),
      ]);
    }
    if (browser.exitCode === null) browser.kill('SIGKILL');
    server.close();
    try {
      rmSync(profile, { recursive: true, force: true });
    } catch {
      // Chrome can release profile files asynchronously on macOS; the profile
      // is disposable and must not invalidate an otherwise successful capture.
    }
  }
}

export async function captureTrace({ dist = defaultDist, out }) {
  const session = await captureSession({ dist });
  const capturedAt = new Date().toISOString();
  const trace = buildTrace({
    observedEvents: session.observedEvents,
    finalState: session.finalState,
    metrics: session.metrics,
    outPath: out,
    capturedAt,
  });
  if (out) {
    mkdirSync(dirname(out), { recursive: true });
    writeFileSync(out, `${JSON.stringify(trace, null, 2)}\n`);
  }
  return trace;
}

function runTraceTool(tracePath) {
  for (const mode of ['check', 'replay-headless']) {
    const result = spawnSync(
      'moon',
      [
        'run',
        '-q',
        '--target',
        'native',
        'scripts/cmd/trace_tool',
        mode,
        '--file',
        tracePath,
      ],
      { cwd: repoRoot, stdio: 'inherit' },
    );
    if (result.error) throw result.error;
    if (result.status !== 0) {
      fail(`trace_tool ${mode} failed for ${tracePath}`);
    }
  }
}

function parseArgs(argv) {
  const mode = argv[2] || 'run';
  const options = { out: '', dist: defaultDist };
  for (let index = 3; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === '--out') {
      index += 1;
      if (!argv[index]) fail('--out requires a path');
      options.out = resolve(argv[index]);
    } else if (arg === '--dist') {
      index += 1;
      if (!argv[index]) fail('--dist requires a path');
      options.dist = resolve(argv[index]);
    } else if (arg === '--help' || arg === '-h') {
      options.help = true;
    } else {
      fail(`unknown argument ${arg}`);
    }
  }
  return { mode, options };
}

function usage() {
  console.log(`Usage:
  node scripts/trace-web-evidence.mjs capture --out fixtures/traces/virtualprobe-web-dom-real-input.trace.json [--dist dist/virtualprobe-dom]
  node scripts/trace-web-evidence.mjs run [--out _build/trace-evidence/virtualprobe-web-dom-real-input.trace.json] [--dist dist/virtualprobe-dom]

capture writes a persistent trace from a fresh real-browser input session.
run performs that capture and then validates it with trace_tool check and
trace_tool replay-headless, including final semantic state validation.`);
}

async function main() {
  const { mode, options } = parseArgs(process.argv);
  if (options.help) {
    usage();
    return;
  }
  if (mode === 'capture') {
    if (!options.out) fail('capture requires --out');
    const trace = await captureTrace({ dist: options.dist, out: options.out });
    console.log(
      `captured real web DOM input trace to ${options.out}: ` +
      `${trace.events.length} trace events (${trace.events.filter(event => event.cmd.startsWith('ui_')).length} semantic intents)`,
    );
    return;
  }
  if (mode === 'run') {
    const out = options.out || defaultRunOut;
    const trace = await captureTrace({ dist: options.dist, out });
    runTraceTool(out);
    console.log(
      `web trace evidence passed: fresh real-input capture at ${out}, ` +
      `${trace.events.filter(event => event.cmd.startsWith('ui_')).length} semantic intents replayed, final state matched`,
    );
    return;
  }
  usage();
  fail(`unsupported mode ${mode}; expected capture or run`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch(error => {
    console.error('web trace evidence failed');
    console.error(error && error.stack || error);
    process.exit(1);
  });
}
