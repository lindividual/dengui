// Adapter for trusted literal sections emitted by a local MoonBit UiSection.
// Remote input and controls needing a confirmation must use a UiSession.
type Literal = { kind: 'literal'; text: string };
type Action<E> = { event_json: E; open_sheet: null; confirm: null; dismiss_sheet: false };
type Item<E> =
  | {
      kind: 'row';
      id: string;
      title: Literal;
      subtitle: Literal | null;
      value: Literal | null;
      disabled: boolean;
      action: Action<E> | null;
      actions: unknown[];
    }
  | { kind: 'button'; button: { id: string; label: Literal; disabled: boolean; action: Action<E> } };
export type Inline<E> = { id: string; items: Item<E>[] };
export type Leaf = {
  id: string;
  text: string;
  detail?: string;
  value?: string;
  activate?: () => void;
  disabled: boolean;
};
export function inline<E>(section: Inline<E>, send: (event: E) => void, render: (leaf: Leaf) => HTMLElement) {
  const seen = new Set<string>();
  const leaves = section.items.map((item): Leaf => {
    if (item.kind !== 'button' && item.kind !== 'row') throw Error('Unsupported Dengui control');
    const { id, action, disabled } = item.kind === 'button' ? item.button : item;
    const label = item.kind === 'button' ? item.button.label : item.title;
    if (
      seen.has(id) ||
      label.kind !== 'literal' ||
      (item.kind === 'row' &&
        (item.actions.length ||
          (item.subtitle && item.subtitle.kind !== 'literal') ||
          (item.value && item.value.kind !== 'literal'))) ||
      (action && (action.confirm || action.open_sheet || action.dismiss_sheet || action.event_json == null))
    )
      throw Error('Invalid inline control');
    seen.add(id);
    return {
      id,
      text: label.text,
      disabled,
      detail: item.kind === 'row' ? item.subtitle?.text : undefined,
      value: item.kind === 'row' ? item.value?.text : undefined,
      activate: action
        ? () => {
            if (!disabled) send(action.event_json);
          }
        : undefined,
    };
  });
  return leaves.map((leaf) => {
    const node = render(leaf);
    if (leaf.disabled) node.setAttribute('aria-disabled', 'true');
    if (leaf.disabled && 'disabled' in node) node.disabled = true;
    return node;
  });
}
