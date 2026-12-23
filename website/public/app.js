import * as bundle from './site.js';
import { createDengCore } from './deng-core.js';
import { mountSemantic } from './deng-semantic.js';
import { samples } from './samples.js';

const byId = id => document.getElementById(id);
function element(tag,id,text) {
  const el = document.createElement(tag);
  if (id) el.id = id;
  if (text) el.textContent = text;
  return el;
}
function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg','svg');
  const use = document.createElementNS(svg.namespaceURI,'use');
  use.setAttribute('href','#'+name);
  svg.setAttribute('aria-hidden','true');
  svg.classList.add('icon');
  svg.append(use);
  return svg;
}

// The header/footer show the outlined horizontal lockup instead of a
// system-font wordmark. Swap the artwork with the site's light/dark scheme.
function brandScheme() {
  const explicit = document.documentElement.dataset.theme;
  return explicit === 'dark' || explicit === 'light'
    ? explicit
    : (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light');
}
const brandLockup = scheme => scheme === 'dark' ? 'dengui-lockup-dark.svg' : 'dengui-lockup-light.svg';
function syncBrand(scheme = brandScheme()) {
  for (const img of document.querySelectorAll('img.brand-lockup')) {
    const src = brandLockup(scheme);
    if (img.getAttribute('src') !== src) img.src = src;
  }
}

// Rendering adapters for native web content. The page tree, labels,
// actions, destinations and adaptive groups all come from the MoonBit view.
function renderRow(item,text) {
  const id = item.id, title = text(item.title);
  if (item.value) {
    const a = element('a',id,title);
    a.href = text(item.value);
    if (id === 'logo' || id === 'back') {
      const img = element('img');
      img.src = brandLockup(brandScheme());
      img.alt = title;
      img.className = 'brand-lockup';
      a.replaceChildren(img);
    }
    const glyph = {github:'github',quick:'book',try:'play'}[id];
    if (glyph) a.prepend(icon(glyph));
    return a;
  }
  if (id === 'output') {
    const root = element('div',id);
    const error = element('pre','error');
    error.setAttribute('role','alert');
    error.hidden = true;
    root.setAttribute('aria-label',title);
    root.append(element('div','demo'),error);
    return root;
  }
  const tag = {headline:'h1',description:'p',commands:'pre',galleryTitle:'h2',setup:'p',status:'output'}[id];
  const el = element(tag || 'span',id,title);
  if (id === 'headline') {
    const [first,second] = title.split('，');
    el.replaceChildren(first+'，',element('br'),element('em',null,second));
  }
  if (['web','ios','android','mac'].includes(id)) {
    el.className = 'platform';
    el.prepend(icon('icon-'+id));
  }
  if (id === 'filename') el.prepend(icon('file'));
  if (id === 'previewTitle') el.prepend(icon('eye'));
  return el;
}

const catalog = Object.entries(samples).map(([key,[name,source]]) => ({key,name,source}));
const html = document.documentElement;
bundle.configure(JSON.stringify(catalog),html.dataset.theme || 'auto');
const core = createDengCore(bundle);
const root = byId('home');
mountSemantic(root,core,'main',{
  renderRow,
  destinationHref: id => '#'+id.slice(3),
});
core.startBrowser();
const shell = root.querySelector('.du-layout');
for (const section of shell.querySelectorAll(':scope > .du-grid > section')) {
  section.id = section.dataset.duSection;
}
const header = root.querySelector('nav.du-navigation');
header.id = 'header';
const nav = header.querySelector('.du-destination').closest('[data-du-node=row]');
nav.id = 'nav';
byId('editor').parentElement.id = 'workbench';
byId('sample-0').parentElement.id = 'gallery';
byId('playground').querySelector('h2').prepend(icon('code'));
const tabs = byId('playground').querySelector('.du-list');
const glyphs = {menu:'bars',run:'play',expand:'max',copyCode:'copy',restore:'reset',copyCommands:'copy'};
core.subscribeSlice('main',() => {
  for (const button of root.querySelectorAll(':is(.du-list,#header .du-node) > button[data-du-id]:not([id])')) {
    if (button.closest('#demo')) continue;
    const id = button.id = button.dataset.duId;
    const glyph = glyphs[id];
    if (glyph || id === 'theme') {
      button.title = button.textContent;
      if (id === 'run') button.prepend(icon(glyph));
      else {
        button.setAttribute('aria-label',button.title);
        button.classList.add('icon-only');
        button.replaceChildren(...(id === 'theme' ? [icon('moon'),icon('sun')] : [icon(glyph)]));
        if (id === 'expand' || id === 'menu') button.append(icon('close'));
      }
    }
  }
});
const toggle = byId('menu');
toggle.setAttribute('aria-controls','nav');
const source = shell.querySelector('textarea[data-du-id="source"]');
source.id = 'source';
source.spellcheck = false;
source.autocapitalize = 'off';
source.wrap = 'off';
const highlight = element('pre','highlight'), lines = element('pre','lines');
for (const pre of [highlight,lines]) {
  pre.setAttribute('aria-hidden','true');
  source.parentElement.append(pre);
}
const demo = byId('demo'), error = byId('error'), status = byId('status');
let worker, renderer, timeout;
function scrollEditor() {
  highlight.scrollTop = lines.scrollTop = source.scrollTop;
  highlight.scrollLeft = source.scrollLeft;
}
function edit() {
  const code = source.value;

  lines.textContent = code.split('\n').map((_,i) => i+1).join('\n');
  highlight.replaceChildren();
  const tokens = /\/\/[^\n]*|"(?:\\.|[^"\\\n])*"|\b(?:fn|let|if|else|true|false|pub|match|mut|for|in|return)\b|\b(?:0x[\da-fA-F]+|\d+(?:\.\d+)?)\b|(?:@ui\.)?\w+(?=\()/g;
  let start = 0;
  for (const {0:word,index} of code.matchAll(tokens)) {
    const span = document.createElement('span');
    span.className = word[0] === '/' ? 'comment' : word[0] === '"' ? 'str' :
      /^\d/.test(word) ? 'num' : code[index+word.length] === '(' ? 'fn' : 'kw';
    span.textContent = word;
    highlight.append(code.slice(start,index),span);
    start = index+word.length;
  }
  highlight.append(code.slice(start)+'\n');
  scrollEditor();
}
source.addEventListener('scroll',scrollEditor);
source.oninput = () => { edit(); status.textContent = '已修改 · 点击运行'; };
source.onkeydown = e => {
  if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) { e.preventDefault(); byId("run").click(); }
};
function run(current) {
  worker?.terminate();
  renderer?.destroy();
  clearTimeout(timeout);
  error.hidden = true;
  demo.hidden = false;
  status.className = '';
  const code = source.value;
  const sample = samples[current][1] === code ? current : null;
  status.textContent = sample ? '载入中…' : '浏览器编译中…';
  const task = worker = new Worker('./runner.js',{type:'module'});
  function fail(reason) {
    clearTimeout(timeout);
    task.terminate();
    status.textContent = '运行失败';
    status.className = 'bad';
    demo.hidden = true;
    error.hidden = false;
    error.textContent = String(reason);
  }
  function send(data) {
    clearTimeout(timeout);
    timeout = setTimeout(() => fail('运行超时，请检查代码或网络连接。'),30000);
    task.postMessage(data);
  }
  let push;
  renderer = mountSemantic(demo,{
    subscribeSlice(_,callback) { push = callback; return () => {}; },
    dispatch({event}) { send({model:event}); },
  },'demo',{onError:fail});
  renderer.setColorScheme(html.dataset.theme);
  task.onmessage = ({data}) => {
    if (worker !== task) return;
    clearTimeout(timeout);
    if (data.error) return fail(data.error);
    status.textContent = source.value === code ? '运行成功' : '已修改 · 点击运行';
    try { push(data.screen); } catch (e) { fail(e.message); }
  };
  task.onerror = e => fail(e.message || '请检查浏览器的 Worker 和 WasmGC 支持。');
  send({model:0,sample,source:code,layout:samples[current][2] === "layout"});
}
core.subscribeSlice('appearance',state => {
  html.dataset.theme = state.scheme;
  syncBrand(state.scheme);
  renderer?.setColorScheme(state.scheme);
  try {
    if (state.preference === 'auto') localStorage.removeItem('dengui.theme');
    else localStorage.setItem('dengui.theme',state.preference);
  } catch {}
  byId('auto').setAttribute('aria-pressed',state.preference === 'auto');
  toggle.setAttribute('aria-expanded',state.menu);
  nav.classList.toggle('open',state.menu);
  byId('preview').classList.toggle('expanded',state.expanded);
  for (const [i,tab] of [...tabs.children].entries()) tab.setAttribute('aria-pressed',i === state.selected);
});
core.subscribeSlice('execute',(_, {slices}) => {
  // The session reconciles the controlled textarea synchronously. Wait
  // until all subscribers to this revision have received their slices.
  queueMicrotask(() => {
    source.scrollTop = source.scrollLeft = 0;
    edit();
    run(catalog[slices.appearance.selected].key);
  });
});
let copyTimer;
core.subscribeSlice('clipboard',async ([count,id]) => {
  if (!count) return;
  const value = id === 'copyCode' ? source.value : byId('commands').textContent;
  const result = element('span','copy-result');
  result.setAttribute('role','status');
  try { await navigator.clipboard.writeText(value); result.textContent = '已复制'; }
  catch { result.textContent = '复制失败，请手动选择内容'; }
  byId('copy-result')?.remove();
  byId(id).after(result);
  clearTimeout(copyTimer);
  copyTimer = setTimeout(() => result.remove(),1800);
});

const dismiss = () => core.dispatch(JSON.parse(bundle.dismissEvent()));
document.addEventListener('click',event => {
  if (nav.classList.contains('open') && !toggle.contains(event.target) &&
      (!nav.contains(event.target) || event.target.closest('a'))) dismiss();
});
document.addEventListener('keydown',event => {
  if (event.key !== 'Escape') return;
  if (nav.classList.contains('open')) { dismiss(); toggle.focus(); }
  else if (byId('preview').classList.contains('expanded')) { dismiss(); byId('expand').focus(); }
});
matchMedia('(max-width:800px)').addEventListener('change',() => {
  if (nav.classList.contains('open')) dismiss();
});
byId('gallery').addEventListener('click',event => {
  if (event.target.closest('button')) {
    location.hash = 'playground';
    byId('playground').scrollIntoView();
  }
});
const links = nav.querySelectorAll('a');
function updateNav() {
  const atEnd = window.scrollY + window.innerHeight >= html.scrollHeight-2;
  let current = links[0];
  for (const link of links) {
    if (atEnd || byId(link.hash.slice(1)).getBoundingClientRect().top <= 150) current = link;
  }
  if (!current.hasAttribute('aria-current')) {
    core.dispatch(JSON.parse(bundle.sectionEvent(current.hash.slice(1))));
  }
}
window.addEventListener('scroll',updateNav,{passive:true});
if (location.hash) byId(location.hash.slice(1))?.scrollIntoView({behavior:'instant'});
updateNav();
