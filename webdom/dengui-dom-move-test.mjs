// Regression harness for DOM mirror Move application. It uses a minimal
// fake DOM that preserves the browser semantics relevant here: insertBefore
// removes an already-connected node only after its reference child has been
// chosen by the caller.

import { readFileSync } from 'node:fs';
import vm from 'node:vm';

class FakeElement {
  constructor(name) {
    this.name = name;
    this.childNodes = [];
    this.parentNode = null;
    this.isConnected = false;
  }

  get children() {
    return [...this.childNodes];
  }

  appendChild(el) {
    this.insertBefore(el, null);
  }

  insertBefore(el, reference) {
    // Browser insertBefore moves an already-connected node by removing it
    // first; the reference object was evaluated before this call.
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
}

const root = new FakeElement('root');
const context = vm.createContext({
  FakeElement,
  document: {
    getElementById(id) {
      if (id !== 'app') throw new Error(`unexpected root id ${id}`);
      return root;
    },
  },
});

const source = readFileSync(new URL('./dengui-dom.js', import.meta.url), 'utf8')
  .replace(/\nmain\(\);\s*$/, '\n');

const harness = `
function seedOrder(names) {
  rootEl.childNodes.length = 0;
  nodes.clear();
  names.forEach((name, index) => {
    const el = new FakeElement(name);
    rootEl.appendChild(el);
    nodes.set(index + 1, {
      id: index + 1,
      parent: 0,
      index,
      kind: 'text',
      key: name,
      text: name,
      props: [],
      on: [],
      el,
    });
  });
}

function order() {
  return rootEl.childNodes.map((el) => el.name).join(',');
}

function assertOrder(expected, label) {
  const actual = order();
  if (actual !== expected) {
    throw new Error(label + ': expected ' + expected + ', got ' + actual);
  }
}

seedOrder(['a', 'b', 'c']);
applyOps({ ops: [{ op: 'move', id: 1, parent: 0, index: 2 }] }, {});
assertOrder('b,c,a', 'forward move uses post-removal index');

seedOrder(['a', 'b', 'c']);
applyOps({ ops: [{ op: 'move', id: 3, parent: 0, index: 0 }] }, {});
assertOrder('c,a,b', 'backward move uses post-removal index');

seedOrder(['a', 'b', 'c', 'd']);
applyOps({ ops: [{ op: 'move', id: 1, parent: 0, index: 3 }] }, {});
assertOrder('b,c,d,a', 'move to end');
`;

vm.runInContext(
  source + '\n' + harness,
  context,
  { filename: 'dengui-dom.js' },
);

console.log('dengui-dom move regression test passed');
