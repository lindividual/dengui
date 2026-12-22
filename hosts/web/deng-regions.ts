// Incremental host for trusted, app-compiled UiScreen projections. Custom
// regions own their DOM. No wire input or server-supplied actions are accepted.
import { reconcile } from './deng-keyed.js';

type Command = {
  id: string;
  label: { kind: 'literal'; text: string };
  disabled: boolean;
  action: { event_json: { event: string }; confirm: null; open_sheet: null; dismiss_sheet: false };
};
export type Screen = {
  slots: string[];
  id: string;
  sections: { id: string; items: { kind: 'button'; button: Command }[] }[];
};
type Paint = (node: HTMLButtonElement, label: string) => void;

export function createRegions() {
  let buttons = new Map<string, Command>();
  const bindings = new Map<HTMLButtonElement, { id: string; paint: Paint }>();
  let active = '';
  let slots: string[] = [];
  let groups = new Map<string, [string, string][]>();
  function get(id: string) {
    const command = buttons.get(id);
    if (!command) throw new Error('Unknown Dengui command ' + id);
    return command;
  }
  function present(screen: Screen, patch = false) {
    if (new Set(screen.slots).size !== screen.slots.length) throw new Error('Duplicate slot');
    if (patch && (slots.length !== screen.slots.length || slots.some((key, i) => key !== screen.slots[i])))
      throw new Error('Slot structure changed');
    const next = new Map<string, Command>();
    const sections = new Map<string, [string, string][]>();
    for (const section of screen.sections) {
      if (sections.has(section.id)) throw new Error('Duplicate section');
      const items: [string, string][] = [];
      sections.set(section.id, items);
      for (const item of section.items) {
        const b = item.button;
        if (
          item.kind !== 'button' ||
          b.label.kind !== 'literal' ||
          next.has(b.id) ||
          b.action.confirm ||
          b.action.open_sheet ||
          b.action.dismiss_sheet ||
          b.action.event_json?.event !== b.id
        )
          throw new Error('Unsupported region command');
        next.set(b.id, b);
        items.push([b.id, b.label.text]);
      }
    }
    if (
      patch &&
      (screen.id !== active || next.size !== buttons.size || [...buttons.keys()].some((id) => !next.has(id)))
    )
      throw new Error('Region structure changed');
    if (!patch) bindings.clear();
    const previous = buttons;
    buttons = next;
    groups = sections;
    active = screen.id;
    slots = screen.slots.slice();
    for (const [node, { id, paint }] of bindings) {
      if (!node.isConnected) {
        bindings.delete(node);
        continue;
      }
      const b = get(id);
      if (previous.get(id)?.label.text !== b.label.text) paint(node, b.label.text);
      if (previous.get(id)?.disabled !== b.disabled) node.disabled = b.disabled;
    }
    return active;
  }
  function bind(id: string, node: HTMLButtonElement, paint: Paint) {
    const b = get(id);
    node.disabled = b.disabled;
    paint(node, b.label.text);
    bindings.set(node, { id, paint });
    return node;
  }
  // Require an exact match so a missing binding cannot silently hide content.
  function compose(parts: Record<string, HTMLElement | null | false | HTMLElement[]>) {
    if (Object.keys(parts).length !== slots.length) throw new Error('Unexpected region count for ' + active);
    return slots.flatMap((key) => {
      if (!Object.hasOwn(parts, key)) throw new Error('Missing region ' + key);
      const part = parts[key];
      return part || [];
    });
  }
  return {
    present,
    bind,
    mount,
    compose,
    items: (id: string) => groups.get(id)?.slice() ?? [],
    label: (id: string) => get(id).label.text,
    has: (id: string) => [...bindings].some(([node, b]) => b.id === id && node.isConnected),
  };
}

// Native leaves (including SVG, text and form controls) can share the same
// region. Keep connected element identities when siblings change.
export function mount(parent: Element, ...children: (Node | string)[]) {
  if (children.some((child) => !(child instanceof Element)) || new Set(children).size !== children.length) {
    parent.replaceChildren(...children);
    return;
  }
  if (parent.childNodes.length !== parent.children.length) {
    for (const child of [...parent.childNodes]) if (child.nodeType !== 1) child.remove();
  }
  reconcile(parent, children as Element[]);
}

export function element<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  cls = '',
  ...children: (Node | string | false | null | undefined)[]
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (cls) node.className = cls;
  const items = children.filter(
    (child): child is string | Node => child !== null && child !== undefined && child !== false,
  );
  if (items.length) node.append(...items);
  return node;
}
