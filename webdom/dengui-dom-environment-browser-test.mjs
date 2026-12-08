// Real-browser validation for web platform environment facts. The harness
// compiles the focused MoonBit fixture, runs it in headless Chrome, resizes the
// real viewport through CDP emulation, and reads the typed environment that
// crossed the production deng_platform_info channel.

import { spawn, spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import http from 'node:http';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const bundlePath = join(
  repoRoot,
  '_build',
  'js',
  'debug',
  'build',
  'fixtures',
  'webenvfacts',
  'webenvfacts.js',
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

function assert(condition, message) {
  if (!condition) fail(message);
}

function closeEnough(a, b, tolerance = 0.001) {
  return Math.abs(Number(a) - Number(b)) <= tolerance;
}

function wait(ms) {
  return new Promise(resolveWait => setTimeout(resolveWait, ms));
}

function findChrome() {
  const chrome = chromeCandidates.find(path => existsSync(path));
  if (!chrome) {
    fail('No Chrome/Chromium binary found; set CHROME_BIN to run the environment browser test.');
  }
  return chrome;
}

function buildFixture() {
  const result = spawnSync(
    'moon',
    ['build', '--target', 'js', '--deny-warn', 'fixtures/webenvfacts'],
    { cwd: repoRoot, encoding: 'utf8' },
  );
  if (result.status !== 0) {
    fail(`webenvfacts fixture build failed\n${result.stdout || ''}${result.stderr || ''}`);
  }
  if (!existsSync(bundlePath)) fail(`missing built fixture bundle at ${bundlePath}`);
}

function indexHtml() {
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, user-scalable=no">
<link rel="icon" href="data:,">
<title>dengui web environment facts test</title>
<style>
  html, body { margin: 0; height: 100%; overflow: hidden; background: #f5f5f7; }
  #app { position: fixed; inset: 0; display: flex; flex-direction: column; }
</style>
</head>
<body>
<div id="app"></div>
<script type="module" src="./dengui-dom.js"></script>
</body>
</html>`;
}

function serveFixture() {
  return http.createServer((request, response) => {
    if (request.url === '/dengui-dom.js') {
      response.setHeader('content-type', 'text/javascript; charset=utf-8');
      response.end(readFileSync(join(repoRoot, 'webdom', 'dengui-dom.js')));
    } else if (request.url === '/bundle.js') {
      response.setHeader('content-type', 'text/javascript; charset=utf-8');
      response.end(readFileSync(bundlePath));
    } else {
      response.setHeader('content-type', 'text/html; charset=utf-8');
      response.end(indexHtml());
    }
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
  if (!state || typeof state !== 'object') fail('webenvfacts did not expose a state object');
  return state;
}

async function waitForState(client, description, predicate, timeoutMs = 6000) {
  const deadline = Date.now() + timeoutMs;
  let state = await readState(client);
  while (Date.now() < deadline) {
    if (predicate(state)) return state;
    await wait(80);
    state = await readState(client);
  }
  fail(`timed out waiting for ${description}; last state: ${JSON.stringify(state)}`);
}

async function waitForExpression(client, description, expression, timeoutMs = 6000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (await evaluate(client, expression)) return;
    await wait(80);
  }
  fail(`timed out waiting for ${description}`);
}

function expectFactShape(state) {
  assert(state.os === 'web', `expected os web, got ${state.os}`);
  assert(state.shell_backend === 'semantic', `expected semantic backend, got ${state.shell_backend}`);
  assert(state.host === 'webdom', `expected webdom host, got ${state.host}`);
  assert(state.font_scale === 1, `font scale should keep the default, got ${state.font_scale}`);
  assert(state.horizontal_size_class === '', 'horizontal size class should remain empty');
  assert(state.vertical_size_class === '', 'vertical size class should remain empty');
  assert(state.keyboard_visible === false, 'keyboard visibility should remain the absent/default fact');
  assert(state.keyboard_bottom_inset === 0, 'keyboard inset should remain the absent/default fact');
  const raw = JSON.parse(state.platform_json);
  const keys = Object.keys(raw).sort();
  const expected = [
    'backend',
    'host',
    'lifecycle',
    'os',
    'reduce_motion',
    'safe_area_bottom',
    'safe_area_leading',
    'safe_area_top',
    'safe_area_trailing',
    'scale',
    'version',
    'viewport_height',
    'viewport_width',
  ];
  assert(
    JSON.stringify(keys) === JSON.stringify(expected),
    `unexpected raw web fact keys: ${JSON.stringify(keys)}`,
  );
  return raw;
}

async function main() {
  buildFixture();
  const chrome = findChrome();
  const server = serveFixture();
  const port = await listen(server);
  const profile = mkdtempSync(join(tmpdir(), 'dengui-env-chrome-'));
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
    await targetSocket.send('Page.navigate', {
      url: `http://127.0.0.1:${port}/index.html`,
    });

    const initial = await waitForState(
      targetSocket,
      'initial typed platform facts',
      state => closeEnough(state.viewport_width, 520) && closeEnough(state.viewport_height, 720),
    );
    assert(closeEnough(initial.scale, 1), `initial scale should be 1, got ${initial.scale}`);
    assert(initial.lifecycle === 'visible', `initial lifecycle should be visible, got ${initial.lifecycle}`);
    assert(initial.reduce_motion === false, 'initial reduce_motion should be false');
    const initialRaw = expectFactShape(initial);
    for (const key of ['safe_area_top', 'safe_area_bottom', 'safe_area_leading', 'safe_area_trailing']) {
      assert(closeEnough(initial[key], 0), `${key} should be zero in headless desktop Chrome`);
      assert(closeEnough(initialRaw[key], 0), `raw ${key} should be zero in headless desktop Chrome`);
    }
    await waitForExpression(
      targetSocket,
      'initial environment text render',
      `!!document.querySelector('[data-testid="webenvfacts.summary"]')`,
    );
    const initialText = await evaluate(
      targetSocket,
      `document.querySelector('[data-testid="webenvfacts.summary"]').textContent`,
    );

    await targetSocket.send('Emulation.setDeviceMetricsOverride', {
      width: 640,
      height: 500,
      deviceScaleFactor: 1,
      mobile: false,
    });
    const resized = await waitForState(
      targetSocket,
      'typed viewport resize facts',
      state => closeEnough(state.viewport_width, 640) && closeEnough(state.viewport_height, 500),
    );
    expectFactShape(resized);
    await waitForExpression(
      targetSocket,
      'resize invalidation re-render',
      `document.querySelector('[data-testid="webenvfacts.summary"]').textContent !== ${JSON.stringify(initialText)}`,
    );

    await targetSocket.send('Emulation.setDeviceMetricsOverride', {
      width: 640,
      height: 500,
      deviceScaleFactor: 2,
      mobile: false,
    });
    const scaled = await waitForState(
      targetSocket,
      'devicePixelRatio increase fact',
      state => closeEnough(state.scale, 2),
    );
    expectFactShape(scaled);

    await targetSocket.send('Emulation.setDeviceMetricsOverride', {
      width: 640,
      height: 500,
      deviceScaleFactor: 1,
      mobile: false,
    });
    const unscaled = await waitForState(
      targetSocket,
      'devicePixelRatio decrease fact',
      state => closeEnough(state.scale, 1),
    );
    expectFactShape(unscaled);

    await targetSocket.send('Emulation.setEmulatedMedia', {
      features: [{ name: 'prefers-reduced-motion', value: 'reduce' }],
    });
    const reducing = await waitForState(
      targetSocket,
      'reduce-motion emulation fact',
      state => state.reduce_motion === true,
    );
    expectFactShape(reducing);
    await waitForExpression(
      targetSocket,
      'reduce-motion invalidation re-render',
      `document.querySelector('[data-testid="webenvfacts.summary"]').textContent.includes('reduce_motion=true')`,
    );

    await targetSocket.send('Emulation.setEmulatedMedia', {
      features: [{ name: 'prefers-reduced-motion', value: 'no-preference' }],
    });
    const notReducing = await waitForState(
      targetSocket,
      'reduce-motion reset fact',
      state => state.reduce_motion === false,
    );
    expectFactShape(notReducing);

    // Headless Chrome still implements real tab visibility. Activate another
    // target and require the original page's visibilitychange fact to cross
    // the channel, then restore it so the final state is visible again.
    const blankCreated = await fetch(
      `http://127.0.0.1:${debugPort}/json/new?${encodeURIComponent('about:blank')}`,
      { method: 'PUT' },
    );
    if (!blankCreated.ok) fail(`CDP blank target creation failed with HTTP ${blankCreated.status}`);
    const blankTarget = await blankCreated.json();
    const activatedBlank = await fetch(
      `http://127.0.0.1:${debugPort}/json/activate/${blankTarget.id}`,
      { method: 'PUT' },
    );
    if (!activatedBlank.ok) fail(`CDP blank target activation failed with HTTP ${activatedBlank.status}`);
    const hidden = await waitForState(
      targetSocket,
      'hidden visibility lifecycle fact',
      state => state.lifecycle === 'hidden',
    );
    expectFactShape(hidden);
    const activatedOriginal = await fetch(
      `http://127.0.0.1:${debugPort}/json/activate/${target.id}`,
      { method: 'PUT' },
    );
    if (!activatedOriginal.ok) fail(`CDP original target activation failed with HTTP ${activatedOriginal.status}`);
    const visibleAgain = await waitForState(
      targetSocket,
      'visible lifecycle fact after target activation',
      state => state.lifecycle === 'visible',
    );
    expectFactShape(visibleAgain);

    console.log('dengui-dom environment browser validation passed');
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
      // Chrome can release profile files asynchronously; the temp directory is disposable.
    }
  }
}

main().catch(error => {
  console.error('dengui-dom environment browser validation failed');
  console.error(error && error.stack || error);
  process.exit(1);
});
