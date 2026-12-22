// Adapter for trusted literal sections emitted by a local MoonBit UiSection.
// Remote input and controls needing a confirmation must use a UiSession.
type Literal = { kind: "literal"; text: string };
type Action<E> = {
  event_json: E;
  open_sheet: null;
  confirm: null;
  dismiss_sheet: false;
};
type Item<E> =
  | {
      kind: "row";
      id: string;
      title: Literal;
      subtitle: Literal | null;
      value: Literal | null;
      disabled: boolean;
      action: Action<E> | null;
      actions: unknown[];
    }
  | {
      kind: "button";
      button: {
        id: string;
        label: Literal;
        disabled: boolean;
        action: Action<E>;
      };
    };
export type Inline<E> = { id: string; items: Item<E>[] };
export type Leaf = {
  id: string;
  text: string;
  detail?: string;
  value?: string;
  activate?: () => void;
  disabled: boolean;
};
function inspect<E>(section: Inline<E>, send: (event: E) => void) {
  const seen = new Set<string>();
  const leaves = section.items.map((item): Leaf => {
    if (item.kind !== "button" && item.kind !== "row")
      throw Error("Unsupported Dengui control");
    const { id, action, disabled } =
      item.kind === "button" ? item.button : item;
    const label = item.kind === "button" ? item.button.label : item.title;
    if (
      seen.has(id) ||
      label.kind !== "literal" ||
      (item.kind === "row" &&
        (item.actions.length ||
          (item.subtitle && item.subtitle.kind !== "literal") ||
          (item.value && item.value.kind !== "literal"))) ||
      (action &&
        (action.confirm ||
          action.open_sheet ||
          action.dismiss_sheet ||
          action.event_json == null))
    )
      throw Error("Invalid inline control");
    seen.add(id);
    return {
      id,
      text: label.text,
      disabled,
      detail: item.kind === "row" ? item.subtitle?.text : undefined,
      value: item.kind === "row" ? item.value?.text : undefined,
      activate: action
        ? () => {
            if (!disabled) send(action.event_json);
          }
        : undefined,
    };
  });
  return leaves;
}
function paint<N extends Element>(leaves: Leaf[], render: (leaf: Leaf) => N) {
  return leaves.map((leaf) => {
    const node = render(leaf);
    if (leaf.disabled) node.setAttribute("aria-disabled", "true");
    if (leaf.disabled && "disabled" in node) node.disabled = true;
    return node;
  });
}

export function inline<E, N extends Element = HTMLElement>(
  section: Inline<E>,
  send: (event: E) => void,
  render: (leaf: Leaf) => N,
) {
  return paint(inspect(section, send), render);
}

export type InlineScreen<E> = {
  id: string;
  title: Literal;
  sections: Inline<E>[];
  sheets: unknown[];
  inline: {
    items: Record<string, string>;
    sections: Record<string, string>;
    wrap: string[];
  };
};

// Only local, audited UiScreen::inline_content projections are supported.
// Reject unsupported structures before invoking any host renderer.
export function inlineScreen<E, N extends Element = HTMLElement>(
  screen: InlineScreen<E>,
  send: (event: E) => void,
  render: (leaf: Leaf, variant: string) => N,
  group: (
    id: string,
    children: N[],
    variant: string,
    wrap: boolean,
  ) => N[] = (_, nodes) => nodes,
) {
  if (screen.sheets.length || screen.title.kind !== "literal")
    throw Error("Unsupported inline screen");
  const ids = new Set<string>(),
    groups = new Set<string>();
  const plans = screen.sections.map((section) => {
    if (groups.has(section.id)) throw Error("Duplicate section");
    groups.add(section.id);
    const leaves = inspect(section, send);
    for (const leaf of leaves) {
      if (ids.has(leaf.id)) throw Error("Duplicate control");
      ids.add(leaf.id);
    }
    return { id: section.id, leaves };
  });
  const { items, sections, wrap } = screen.inline;
  const variant = (map: Record<string, string>, id: string) =>
    Object.hasOwn(map, id) ? map[id] : "";
  return {
    title: screen.title.text,
    children: plans.flatMap(({ id, leaves }) =>
      group(
        id,
        paint(leaves, (leaf) => render(leaf, variant(items, leaf.id))),
        variant(sections, id),
        wrap.includes(id),
      ),
    ),
  };
}

// Literal local drafts have no submit action of their own. The enclosing
// form owns commit, validation and reset. Never downgrade secure controls.
type DraftField = {
  kind: "text_field";
  id: string;
  title: Literal;
  value: string;
  keyboard?: "default" | "number" | "decimal";
  placeholder: Literal | null;
  disabled: boolean;
  secure?: boolean;
  on_submit?: unknown;
  error?: Literal;
  submit_label?: string;
};
export function draftFields<T>(
  section: { items: DraftField[] },
  render: (field: {
    id: string;
    label: string;
    value: string;
    mode: "text" | "numeric" | "decimal";
    placeholder?: string;
    disabled: boolean;
    error?: string;
  }) => T,
): T[] {
  const seen = new Set<string>();
  const fields = section.items.map((f) => {
    const keyboard = f.keyboard ?? "default";
    if (
      f.kind !== "text_field" ||
      f.secure ||
      f.on_submit ||
      f.submit_label ||
      f.title.kind !== "literal" ||
      (f.placeholder && f.placeholder.kind !== "literal") ||
      (f.error && f.error.kind !== "literal") ||
      !["default", "decimal", "number"].includes(keyboard) ||
      typeof f.value !== "string" ||
      seen.has(f.id)
    )
      throw Error("Unsupported draft field");
    seen.add(f.id);
    const mode: "text" | "numeric" | "decimal" =
      keyboard === "number"
        ? "numeric"
        : keyboard === "decimal"
          ? "decimal"
          : "text";
    return {
      id: f.id,
      label: f.title.text,
      value: f.value,
      mode,
      placeholder: f.placeholder?.text,
      disabled: f.disabled,
      error: f.error?.text,
    };
  });
  return fields.map(render);
}

// Local drafts use native range events. Session-managed sliders still
// go through the semantic renderer and its input envelope.
export function draftSlider(
  input: HTMLInputElement,
  item: {
    kind: "slider";
    id: string;
    title: Literal;
    min: number;
    max: number;
    value: number;
    step: number;
    disabled: boolean;
    label: Literal | null;
  },
) {
  if (
    item.kind !== "slider" ||
    !item.id ||
    item.title.kind !== "literal" ||
    !item.title.text ||
    (item.label && item.label.kind !== "literal") ||
    ![item.min, item.max, item.step, item.value].every(Number.isFinite) ||
    item.max < item.min ||
    item.value < item.min ||
    item.value > item.max ||
    item.step <= 0 ||
    typeof item.disabled !== "boolean"
  )
    throw Error("Invalid draft slider");
  input.type = "range";
  input.min = String(item.min);
  input.max = String(item.max);
  input.step = String(item.step);
  input.value = String(item.value);
  input.disabled = item.disabled || item.min === item.max;
  input.setAttribute("aria-label", item.title.text);
  if (item.label) input.setAttribute("aria-valuetext", item.label.text);
  else input.removeAttribute("aria-valuetext");
  return input;
}
