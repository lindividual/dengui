// Minimal document stub for pure JS host tests. Only the DOM surface used by
// the semantic renderer and icon helpers needs to behave like a browser.
export function installFakeDocument() {
  const prev = globalThis.document;
  function makeElement(tag, ns = null) {
    const attrs = new Map();
    const classes = new Set();
    return {
      tagName: tag,
      namespaceURI: ns,
      children: [],
      attrs,
      classList: {
        add(...names) {
          for (const name of names) if (name) classes.add(name);
        },
        contains(name) {
          return classes.has(name);
        },
      },
      get className() {
        return Array.from(classes).join(" ");
      },
      set className(value) {
        classes.clear();
        for (const name of String(value || "").split(/\s+/)) {
          if (name) classes.add(name);
        }
      },
      setAttribute(name, value) {
        if (name === "class") {
          this.className = value;
          return;
        }
        attrs.set(name, String(value));
      },
      getAttribute(name) {
        if (name === "class") return this.className;
        return attrs.has(name) ? attrs.get(name) : null;
      },
      append(...nodes) {
        this.children.push(...nodes);
      },
      cloneNode(deep = false) {
        const copy = makeElement(tag, ns);
        copy.className = this.className;
        for (const [k, v] of attrs.entries()) copy.attrs.set(k, v);
        if ("src" in this) copy.src = this.src;
        if ("alt" in this) copy.alt = this.alt;
        if ("decoding" in this) copy.decoding = this.decoding;
        if (deep) {
          for (const child of this.children) {
            copy.children.push(child.cloneNode(true));
          }
        }
        return copy;
      },
    };
  }
  globalThis.document = {
    createElement(tag) {
      return makeElement(tag, null);
    },
    createElementNS(ns, tag) {
      return makeElement(tag, ns);
    },
  };
  return () => {
    if (prev === undefined) {
      delete globalThis.document;
    } else {
      globalThis.document = prev;
    }
  };
}
