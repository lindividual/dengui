// Shared headless-Chrome launcher for browser validation harnesses.
//
// Chrome occasionally fails to write DevToolsActivePort on Linux CI runners
// even though the binary and flags are correct. Retrying the launch with a
// fresh profile is the standard mitigation; without it a single transient
// startup failure fails the whole validation gate.

import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

export function wait(ms) {
  return new Promise(resolveWait => setTimeout(resolveWait, ms));
}

const defaultChromeArgs = [
  '--headless=new',
  '--disable-gpu',
  '--disable-dev-shm-usage',
  '--no-sandbox',
  '--no-first-run',
  '--no-default-browser-check',
  '--disable-component-update',
  '--remote-debugging-port=0',
];

async function devtoolsWebsocketUrl(browser, profile, timeoutMs) {
  const activePort = join(profile, 'DevToolsActivePort');
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (existsSync(activePort)) {
      const lines = readFileSync(activePort, 'utf8').split(/\r?\n/);
      if (lines[0] && lines[1]) return `ws://127.0.0.1:${lines[0]}${lines[1]}`;
    }
    if (browser.exitCode !== null) {
      throw new Error(`chrome exited with code ${browser.exitCode}`);
    }
    await wait(100);
  }
  throw new Error(`no DevToolsActivePort within ${timeoutMs}ms`);
}

export async function killChrome(browser) {
  if (browser.exitCode === null) {
    browser.kill('SIGTERM');
    await Promise.race([
      new Promise(resolveExit => browser.once('exit', resolveExit)),
      wait(1500),
    ]);
  }
  if (browser.exitCode === null) browser.kill('SIGKILL');
}

export async function launchChrome(chromeBinary, options = {}) {
  const attempts = options.attempts || 3;
  const timeoutMs = options.timeoutMs || 10000;
  const profilePrefix = options.profilePrefix || 'dengui-chrome-';
  const extraArgs = options.extraArgs || [];
  const failures = [];
  for (let attempt = 1; attempt <= attempts; attempt += 1) {
    const profile = mkdtempSync(join(tmpdir(), profilePrefix));
    let stderr = '';
    const browser = spawn(
      chromeBinary,
      [
        ...defaultChromeArgs,
        ...extraArgs,
        `--user-data-dir=${profile}`,
        'about:blank',
      ],
      { stdio: ['ignore', 'ignore', 'pipe'] },
    );
    browser.stderr.on('data', chunk => {
      stderr += chunk.toString();
    });
    try {
      const browserWs = await devtoolsWebsocketUrl(browser, profile, timeoutMs);
      return { browser, browserWs, profile };
    } catch (error) {
      failures.push(`attempt ${attempt}/${attempts}: ${error.message}`);
      await killChrome(browser);
      try {
        rmSync(profile, { recursive: true, force: true });
      } catch {
        // Chrome can release profile files asynchronously; the temp directory
        // is disposable and must not invalidate the retry.
      }
    }
  }
  throw new Error(
    'Chrome did not expose a DevTools websocket\n' +
    failures.join('\n') +
    (stderr ? `\nchrome stderr:\n${stderr}` : ''),
  );
}
