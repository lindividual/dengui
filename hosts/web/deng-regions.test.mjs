import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRegions } from './deng-regions.ts';

function screen(text) {
  const button = {
    id: 'pin',
    label: { kind: 'literal', text },
    disabled: false,
    action: { event_json: { event: 'pin' }, confirm: null, open_sheet: null, dismiss_sheet: false },
  };
  return {
    id: 'page',
    slots: ['title', 'body'],
    sections: [{ id: 'bar', items: [{ kind: 'button', button }] }],
  };
}
test('preserve mounted regions and reject incomplete or incompatible updates', () => {
  const host = createRegions();
  host.present(screen('Pin'));
  const title = {},
    content = {};
  assert.deepEqual(host.compose({ body: [content], title }), [title, content]);
  assert.throws(() => host.compose({ title }));
  assert.throws(() => host.compose({ title, wrong: null }));
  const calls = [];
  const node = { isConnected: true };
  host.bind('pin', node, (_, label) => calls.push(label));
  host.present(screen('Pin'), true);
  host.present(screen('Pinned'), true);
  assert.deepEqual(calls, ['Pin', 'Pinned']);
  assert.throws(() => host.present({ ...screen('Pin'), slots: ['body'] }, true));
  assert.equal(host.label('pin'), 'Pinned');
  node.isConnected = false;
  host.present(screen('Pin'), true);
  assert.equal(host.has('pin'), false);
  assert.equal(calls.length, 2);
});
test('unsupported confirmation must not degrade into a plain button', () => {
  const page = screen('Remove');
  page.sections[0].items[0].button.action.confirm = { title: 'Remove?' };
  assert.throws(() => createRegions().present(page));
});
