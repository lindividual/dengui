import * as bundle from './bundle.js';
import { createDengCore } from './deng-core.js';

const memoryDbRows = [];

const core = createDengCore(bundle, {
  effects: {
    'db.migrate': async () => ({
      ok: true,
      from_version: 0,
      to_version: 1,
      applied: 1,
    }),
    'db.exec': async (payload) => {
      const sql = String(payload?.sql ?? '');
      const params = Array.isArray(payload?.params) ? payload.params : [];
      if (sql.startsWith('INSERT') && params.length >= 5) {
        memoryDbRows.push({
          id: params[0],
          peer: params[1],
          body: params[2],
          outgoing: params[3],
          status: params[4],
        });
      }
      return { ok: true, changes: 1 };
    },
    'db.query': async () => ({ ok: true, rows: memoryDbRows }),
    'auth.apple_signin': async () => ({
      ok: true,
      provider: 'apple',
      email: 'apple.user@madolumo.com',
    }),
    'auth.google_signin': async () => ({
      ok: true,
      provider: 'google',
      email: 'google.user@madolumo.com',
    }),
    'photos.pick': async () => ({
      ok: true,
      path: '/virtual/photo.jpg',
    }),
    'http.upload': async (payload) => ({
      ok: true,
      url: `https://cdn.madolumo.com/${encodeURIComponent(String(payload?.file_path ?? 'photo.jpg'))}`,
    }),
    'iap.purchase': async (payload) => ({
      ok: true,
      product_id: String(payload?.product_id ?? 'madolumo.pro.monthly'),
    }),
  },
});

window.__denguiDebug = (cmd) => core.debug(cmd);

const authPane = document.getElementById('auth-pane');
const chatPane = document.getElementById('chat-pane');
const authNotice = document.getElementById('auth-notice');
const emailInput = document.getElementById('email-input');
const titleEl = document.getElementById('title');
const statusEl = document.getElementById('status');
const proBtn = document.getElementById('pro-btn');
const bannerEl = document.getElementById('banner');
const peersEl = document.getElementById('peers');
const transcriptEl = document.getElementById('transcript');
const draftInput = document.getElementById('draft');
const sendBtn = document.getElementById('send-btn');

document.getElementById('email-btn').addEventListener('click', () => {
  const address = emailInput.value.trim();
  if (address) core.dispatch({ type: 'sign_in', address });
});
document.getElementById('apple-btn').addEventListener('click', () => {
  core.dispatch({ type: 'sign_in_apple' });
});
document.getElementById('google-btn').addEventListener('click', () => {
  core.dispatch({ type: 'sign_in_google' });
});
document.getElementById('signout-btn').addEventListener('click', () => {
  core.dispatch({ type: 'sign_out' });
});
proBtn.addEventListener('click', () => {
  core.dispatch({ type: 'upgrade_pro' });
});
document.getElementById('photo-btn').addEventListener('click', () => {
  core.dispatch({ type: 'pick_photo' });
});
draftInput.addEventListener('input', () => {
  core.dispatch({ type: 'edit_draft', text: draftInput.value });
});
document.getElementById('composer').addEventListener('submit', (e) => {
  e.preventDefault();
  core.dispatch({ type: 'send' });
});

core.subscribeSlice('session', (session) => {
  authPane.classList.toggle('hidden', Boolean(session.signed_in));
  chatPane.classList.toggle('hidden', !session.signed_in);
  authNotice.textContent = session.expired_notice ?? '';
  titleEl.textContent = session.is_pro ? 'Madolumo Chat (PRO)' : 'Madolumo Chat';
  proBtn.classList.toggle('hidden', Boolean(session.is_pro));
  statusEl.textContent = `${session.address ?? ''} · ${session.connection_status}`;
  if (session.banner) {
    bannerEl.textContent = session.banner;
    bannerEl.classList.remove('hidden');
  } else {
    bannerEl.classList.add('hidden');
  }
});

core.subscribeSlice('messages', (messages) => {
  peersEl.replaceChildren(
    ...(messages.peers ?? []).map((peer) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = peer === messages.peer ? 'peer active' : 'peer';
      btn.textContent = peer;
      btn.addEventListener('click', () =>
        core.dispatch({ type: 'select_peer', peer })
      );
      return btn;
    })
  );
  transcriptEl.replaceChildren(
    ...(messages.items ?? []).map((msg) => {
      const bubble = document.createElement('div');
      bubble.className = msg.outgoing ? 'msg outgoing' : 'msg incoming';
      const body = document.createElement('div');
      body.textContent = msg.body;
      const meta = document.createElement('div');
      meta.className = 'msg-meta';
      meta.textContent = msg.status;
      bubble.append(body, meta);
      return bubble;
    })
  );
});

core.subscribeSlice('composer', (composer) => {
  if (draftInput.value !== composer.draft) {
    draftInput.value = composer.draft;
  }
  sendBtn.disabled = !composer.can_send;
});

core.start();
core.bindBrowserEnvironment();
