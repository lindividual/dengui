// Real-browser raster validation for the DOM backend. The harness paints a
// deterministic rect/text/vector/clip payload into an actual canvas and checks
// pixels, while this runner drives Chrome/Chromium headless over HTTP.

import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import http from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const chromeCandidates = [
  process.env.CHROME_BIN,
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/usr/bin/google-chrome',
  '/usr/bin/google-chrome-stable',
  '/usr/bin/chromium',
  '/usr/bin/chromium-browser',
].filter(Boolean);

const chrome = chromeCandidates.find(path => existsSync(path));
if (!chrome) {
  console.error('No Chrome/Chromium binary found; set CHROME_BIN to run the browser raster test.');
  process.exit(1);
}

const harnessHtml = `<!doctype html>
<html><head><meta charset="utf-8"><title>dengui raster browser test</title></head>
<body><div id="app"></div><pre id="result">pending</pre>
<script src="/dengui-dom.js"></script>
<script>
function pixel(ctx, x, y) {
  return Array.from(ctx.getImageData(x, y, 1, 1).data);
}
function isColor(actual, expected) {
  return expected.every((value, index) => Math.abs(actual[index] - value) <= 2);
}
function finish(message) {
  document.getElementById('result').textContent = message;
  document.documentElement.setAttribute('data-raster-result', message);
}
function runRasterBrowserTest() {
  const red = -65536;
  const green = -16711936;
  const blue = -16776961;
  const black = -16777216;
  applyOps({
    ops: [{
      op: 'create', id: 1, parent: 0, index: 0, kind: 'raster', key: '',
      props: [
        { type: 'width', size: { type: 'px', value: 200 } },
        { type: 'height', size: { type: 'px', value: 200 } },
      ],
      text: '',
      raster: {
        viewport_width: 100,
        viewport_height: 50,
        commands: [
          { cmd: 'rect', x: 0, y: 0, w: 100, h: 50, color: red, radius: 0 },
          { cmd: 'clipPush', x: 0, y: 0, w: 50, h: 50 },
          { cmd: 'rect', x: 0, y: 0, w: 100, h: 50, color: green, radius: 0 },
          { cmd: 'clipPop' },
          {
            cmd: 'shape', x: 50, y: 0, w: 50, h: 25,
            path: 'M0 0h20v5h-20z', viewport_width: 20, viewport_height: 5, color: blue,
          },
          { cmd: 'text', x: 2, y: 30, text: 'Hi', size: 12, bold: false, color: black, maxW: 40 },
        ],
      },
      on: [],
    }, {
      op: 'create', id: 2, parent: 0, index: 1, kind: 'shape', key: '',
      props: [
        { type: 'width', size: { type: 'px', value: 130 } },
        { type: 'height', size: { type: 'px', value: 58 } },
        { type: 'shape-viewport', value: 24 },
        { type: 'shape-viewport-size', width: 65, height: 29 },
        { type: 'color', value: black },
      ],
      text: 'M0 0h65v29h-65z',
      raster: null,
      on: [],
    }],
  }, { deng_ui_event() {} });

  setTimeout(() => {
    try {
      const canvas = document.querySelector('canvas');
      if (!canvas) throw new Error('raster canvas was not created');
      const ctx = canvas.getContext('2d');
      const failures = [];
      const svg = document.querySelector('svg');
      if (!svg) {
        failures.push('semantic vector shape did not create an svg element');
      } else {
        if (svg.getAttribute('viewBox') !== '0 0 65 29') failures.push('semantic vector shape viewBox is not rectangular: ' + svg.getAttribute('viewBox'));
        const path = svg.querySelector('path');
        if (!path || path.getAttribute('d') !== 'M0 0h65v29h-65z') failures.push('semantic vector shape path was not mirrored');
        if (svg.style.width !== '130px' || svg.style.height !== '58px') failures.push('semantic vector shape size props were not applied');
      }
      const leftPixel = pixel(ctx, 20, 75);
      const rightPixel = pixel(ctx, 180, 95);
      const shapePixel = pixel(ctx, 150, 75);
      if (!isColor(leftPixel, [0, 255, 0, 255])) failures.push('clipped left rect is not green: ' + leftPixel);
      if (!isColor(rightPixel, [255, 0, 0, 255])) failures.push('clip leaked green into right side: ' + rightPixel);
      if (!isColor(shapePixel, [0, 0, 255, 255])) failures.push('rectangular vector shape is not aspect-fit/painted: ' + shapePixel);
      if (pixel(ctx, 100, 10)[3] !== 0) failures.push('raster viewport is not vertically centered with transparent letterbox');
      let textPixels = 0;
      for (let y = 108; y < 136; y++) {
        for (let x = 2; x < 90; x++) {
          const p = pixel(ctx, x, y);
          if (p[0] < 60 && p[1] < 60 && p[2] < 60 && p[3] > 100) textPixels += 1;
        }
      }
      if (textPixels === 0) failures.push('raster text produced no dark pixels');
      finish(failures.length === 0 ? 'RASTER_BROWSER_PASS' : 'RASTER_BROWSER_FAIL: ' + failures.join('; '));
    } catch (error) {
      finish('RASTER_BROWSER_FAIL: ' + (error && error.stack || error));
    }
  }, 150);
}
window.addEventListener('load', runRasterBrowserTest);
</script></body></html>`;


const server = http.createServer((request, response) => {
  if (request.url === '/dengui-dom.js') {
    response.setHeader('content-type', 'text/javascript');
    response.end(readFileSync(new URL('./dengui-dom.js', import.meta.url)));
  } else if (request.url === '/bundle.js') {
    // The production shell enters its permanent rAF pump when the bundle
    // imports successfully. This harness drives applyOps directly, so a 404
    // keeps that host pump from starving headless Chrome's virtual time.
    response.statusCode = 404;
    response.end('not found');
  } else {
    response.setHeader('content-type', 'text/html');
    response.end(harnessHtml);
  }
});

function wait(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

async function openCdpSocket(wsUrl) {
  const socket = new WebSocket(wsUrl);
  await new Promise((resolve, reject) => {
    socket.addEventListener('open', resolve, { once: true });
    socket.addEventListener('error', reject, { once: true });
  });
  let nextId = 0;
  const pending = new Map();
  socket.addEventListener('message', event => {
    const message = JSON.parse(event.data);
    if (!message.id || !pending.has(message.id)) return;
    const { resolve, reject } = pending.get(message.id);
    pending.delete(message.id);
    if (message.error) reject(new Error(`${message.error.message}: ${message.error.data || ''}`));
    else resolve(message.result || {});
  });
  return {
    send(method, params = {}) {
      nextId += 1;
      const id = nextId;
      socket.send(JSON.stringify({ id, method, params }));
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          pending.delete(id);
          reject(new Error(`CDP ${method} timed out`));
        }, 5000);
        pending.set(id, {
          resolve: value => { clearTimeout(timer); resolve(value); },
          reject: error => { clearTimeout(timer); reject(error); },
        });
      });
    },
    close() { socket.close(); },
  };
}

async function browserWebsocketUrl(processHandle, profile) {
  // Chrome's stderr advertisement is useful on macOS but is not reliable in
  // every Linux runner/launcher combination. DevToolsActivePort is written by
  // Chrome itself for --remote-debugging-port=0 and is the stable interface.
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
      throw new Error(`Chrome exited before DevTools startup (${processHandle.exitCode})\n${stderr}`);
    }
    await wait(100);
  }
  throw new Error('Chrome did not expose a DevTools websocket\n' + stderr);
}

async function listen(serverHandle) {
  await new Promise(resolve => serverHandle.listen(0, '127.0.0.1', resolve));
  return serverHandle.address().port;
}

async function main() {
  const port = await listen(server);
  const profile = mkdtempSync(join(tmpdir(), 'dengui-raster-chrome-'));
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
    const targetUrl = `http://127.0.0.1:${port}/index.html`;
    const created = await fetch(
      `http://127.0.0.1:${debugPort}/json/new?${encodeURIComponent(targetUrl)}`,
      { method: 'PUT' },
    );
    if (!created.ok) throw new Error(`CDP target creation failed with HTTP ${created.status}`);
    const target = await created.json();
    targetSocket = await openCdpSocket(target.webSocketDebuggerUrl);
    await targetSocket.send('Runtime.enable');
    let result = '';
    for (let attempt = 0; attempt < 24; attempt += 1) {
      await wait(250);
      const evaluation = await targetSocket.send('Runtime.evaluate', {
        expression: `document.documentElement.getAttribute('data-raster-result') || (document.getElementById('result') || {}).textContent || ''`,
        returnByValue: true,
      });
      result = evaluation.result && evaluation.result.value || '';
      if (result.includes('RASTER_BROWSER_PASS') || result.includes('RASTER_BROWSER_FAIL')) break;
    }
    if (result.includes('RASTER_BROWSER_PASS')) {
      console.log('dengui-dom raster browser validation passed');
    } else {
      throw new Error(result || 'browser harness produced no result');
    }
  } finally {
    if (targetSocket) targetSocket.close();
    if (browser.exitCode === null) {
      browser.kill('SIGTERM');
      await Promise.race([
        new Promise(resolve => browser.once('exit', resolve)),
        wait(1500),
      ]);
    }
    if (browser.exitCode === null) browser.kill('SIGKILL');
    server.close();
    try {
      rmSync(profile, { recursive: true, force: true });
    } catch {
      // Chrome can release profile files asynchronously on macOS; the temp
      // directory is disposable and must not invalidate the browser result.
    }
  }
}

main().catch(error => {
  console.error('dengui-dom raster browser validation failed');
  console.error(error && error.stack || error);
  process.exit(1);
});
