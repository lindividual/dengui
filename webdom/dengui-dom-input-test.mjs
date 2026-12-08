// Regression harness for controlled text input correctness in the DOM mirror.
// The fake DOM models only the browser semantics exercised here: ordered
// child insertion, input element value ownership, composition events, and
// keyboard events.

import { readFileSync } from 'node:fs';
import vm from 'node:vm';

class FakeElement {
  constructor(name) {
    this.name = name;
    this.childNodes = [];
    this.parentNode = null;
    this.isConnected = false;
    this.style = {};
    this.value = '';
    this.placeholder = '';
    this.selectionStart = 0;
    this.selectionEnd = 0;
  }

  get children() {
    return [...this.childNodes];
  }

  appendChild(el) {
    this.insertBefore(el, null);
  }

  insertBefore(el, reference) {
    el.remove();
    const index = reference === null
      ? this.childNodes.length
      : this.childNodes.indexOf(reference);
    if (index < 0) throw new Error('reference child is not in parent');
    this.childNodes.splice(index, 0, el);
    el.parentNode = this;
    el.isConnected = true;
  }

  remove() {
    if (!this.parentNode) return;
    const siblings = this.parentNode.childNodes;
    const index = siblings.indexOf(this);
    if (index >= 0) siblings.splice(index, 1);
    this.parentNode = null;
    this.isConnected = false;
  }

  removeAttribute(name) {
    if (name === 'style') this.style = {};
  }

  setAttribute(name, value) {
    this[name] = String(value);
  }

  querySelectorAll() {
    return [];
  }

  focus() {
    fakeDocument.activeElement = this;
  }
}

const root = new FakeElement('root');
const fakeDocument = {
  activeElement: null,
  getElementById(id) {
    if (id !== 'app') throw new Error(`unexpected root id ${id}`);
    return root;
  },
  createElement(tag) {
    return new FakeElement(tag);
  },
};

const context = vm.createContext({
  document: fakeDocument,
  window: { addEventListener() {}, removeEventListener() {} },
  console,
});

const source = readFileSync(new URL('./dengui-dom.js', import.meta.url), 'utf8')
  .replace(/\nmain\(\);\s*$/, '\n');

const harness = `
function assertEq(actual, expected, label) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(label + ': expected ' + e + ', got ' + a);
}

function assertTrue(value, label) {
  if (!value) throw new Error(label);
}

const posted = [];
const api = { deng_ui_event: (handler, payload) => posted.push([handler, payload]) };
const inputOn = [['input', 20], ['submit', 21]];

function createInput(text = '') {
  applyOps({ ops: [{
    op: 'create', id: 1, parent: 0, index: 0, kind: 'text-input',
    key: 'composer', props: [], text, raster: null, on: inputOn,
  }] }, api);
  return nodes.get(1).el;
}

function updateInput(text) {
  applyOps({ input_seq: inputSequence, ops: [{
    op: 'update', id: 1, props: [], text, raster: null, on: inputOn,
  }] }, api);
}

function type(el, value, composing = false) {
  el.value = value;
  el.selectionStart = el.selectionEnd = value.length;
  el.oninput({ isComposing: composing });
}

const el = createInput();

// IME preedit is host-local. It must not cross the bridge as a candidate,
// and Enter while composing must not submit the form/field.
el.oncompositionstart();
type(el, 'n', true);
type(el, 'ni', true);
assertEq(posted, [], 'composition preedit stays host-local');
el.onkeydown({ key: 'Enter', isComposing: true });
assertEq(posted, [], 'composition Enter does not submit');
el.value = '你';
el.oncompositionend();
assertEq(posted, [[20, '你']], 'composition commit posts exactly one candidate');
el.oninput({ isComposing: false });
assertEq(posted, [[20, '你']], 'the browser input event after compositionend is deduplicated');
el.onkeydown({ key: 'Enter', isComposing: false });
assertEq(posted, [[20, '你'], [21, '']], 'committed Enter still submits');

// A stale acknowledgement must not overwrite text typed after that batch was
// produced. This is the core controlled-echo race the backend contract owns.
posted.length = 0;
el.value = '';
nodes.get(1).text = '';
type(el, 'a');
const acknowledgedInputSeq = inputSequence;
const staleAck = { input_seq: acknowledgedInputSeq, ops: [{
  op: 'update', id: 1, props: [], text: 'a', raster: null, on: inputOn,
}] };
type(el, 'ab');
applyOps(staleAck, api);
assertEq(el.value, 'ab', 'stale acknowledgement preserves later local input');
assertEq(el.selectionStart, 2, 'acknowledgement preserves the caret');
updateInput('ab');
assertEq(el.value, 'ab', 'latest acknowledgement leaves committed text intact');

// Rapid input is reconciled by causal order, not by searching for any older
// string collision: here the first candidate survives validation and the
// second is rejected, so the reset must win even though it equals that echo.
posted.length = 0;
type(el, 'abc');
type(el, 'abcd');
updateInput('abc');
assertEq(el.value, 'abc', 'rejected newest echo does not survive as an older-value collision');

// When typing returns to the original value before the core pulls, the batch
// can be empty because reconciliation correctly emits no text diff. That
// empty batch is still the authoritative sync point and must retire echoes;
// otherwise a later reset colliding with an old echo is misclassified.
posted.length = 0;
type(el, 'abcx');
type(el, 'abc');
applyOps({ input_seq: inputSequence, ops: [] }, api);
updateInput('abcx');
assertEq(el.value, 'abcx', 'empty batch retires net-no-change echoes before a later reset');

// An authoritative reset during composition must not rewrite the native
// editor. The committed text becomes a fresh echo through the normal path.
posted.length = 0;
el.value = 'abcx';
nodes.get(1).text = 'abcx';
el.oncompositionstart();
type(el, 'abx你', true);
updateInput('reset');
assertEq(el.value, 'abx你', 'authoritative reset does not rewrite active composition');
el.value = 'reset你';
el.oncompositionend();
assertEq(posted, [[20, 'reset你']], 'post-reset composition commit is fresh input');
`;

vm.runInContext(source + '\n' + harness, context, { filename: 'dengui-dom.js' });

console.log('dengui-dom controlled input regression test passed');
