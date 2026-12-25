// Reusable headless DOM geometry audit engine for Dengui v3 apps.
// Detects horizontal overflow, zero-size interactive controls, sibling overlap,
// unintentional text truncation, and undersized touch targets with configurable
// policy levels ("error" | "warning" | "off").

export const DEFAULT_GEOMETRY_POLICY = Object.freeze({
  overflowLevel: "error",
  zeroInteractiveLevel: "error",
  overlapLevel: "error",
  truncationLevel: "warning",
  touchTargetLevel: "warning",
  tolerance: 1.5,
  overlapTolerance: 2.0,
  minTouchTarget: 24,
});

function getStyle(el, win) {
  if (typeof win?.getComputedStyle === "function") {
    return win.getComputedStyle(el) || {};
  }
  return el?.style || {};
}

function getRect(el) {
  if (typeof el?.getBoundingClientRect !== "function") return null;
  const r = el.getBoundingClientRect();
  if (!r) return null;
  return {
    left: Number(r.left) || 0,
    top: Number(r.top) || 0,
    right: Number(r.right) || 0,
    bottom: Number(r.bottom) || 0,
    width: Number(r.width) || 0,
    height: Number(r.height) || 0,
  };
}

function isVisible(el, style) {
  if (!el) return false;
  if (style.display === "none" || style.visibility === "hidden") return false;
  if (style.opacity === "0") return false;
  if (typeof el.getClientRects === "function") {
    const rects = el.getClientRects();
    if (!rects || rects.length === 0) return false;
  }
  return true;
}

function isDisabled(el) {
  if (Boolean(el.disabled)) return true;
  if (typeof el.getAttribute === "function" && el.getAttribute("aria-disabled") === "true") {
    return true;
  }
  return false;
}

function isInteractive(el) {
  const tag = String(el.tagName || "").toLowerCase();
  if (tag === "button" || tag === "input" || tag === "textarea" || tag === "select") {
    return true;
  }
  if (typeof el.getAttribute === "function" && el.getAttribute("role") === "button") {
    return true;
  }
  return false;
}

function isScrollableX(style) {
  return style.overflowX === "auto" || style.overflowX === "scroll";
}

function isFlexContainer(style) {
  return style.display === "flex" || style.display === "inline-flex";
}

function isOutOfFlow(style) {
  return style.position === "fixed" || style.position === "absolute";
}

function describeElement(el) {
  const tag = String(el.tagName || "node").toLowerCase();
  const tid = typeof el.getAttribute === "function" ? el.getAttribute("data-testid") : null;
  if (tid) return `${tag}[data-testid="${tid}"]`;
  const role = typeof el.getAttribute === "function" ? el.getAttribute("role") : null;
  const label = typeof el.getAttribute === "function" ? el.getAttribute("aria-label") : null;
  if (label) return `${tag}[aria-label="${label.slice(0, 32)}"]`;
  if (role) return `${tag}[role="${role}"]`;
  const text = String(el.textContent || "").trim().replace(/\s+/g, " ");
  if (text && tag !== "div") return `${tag}("${text.slice(0, 28)}")`;
  return tag;
}

function hasTextTruncationIntent(style) {
  if (style.textOverflow === "ellipsis") return true;
  const clamp = Number(style.webkitLineClamp);
  if (Number.isFinite(clamp) && clamp > 0) return true;
  return false;
}

function checkModalBackdrop(el) {
  return typeof el.hasAttribute === "function" && el.hasAttribute("data-deng-modal");
}

function recordFinding(findings, code, severity, message, element) {
  if (severity === "off") return;
  findings.push({
    code,
    severity,
    message,
    element: describeElement(element),
  });
}

/**
 * Audit rendered DOM geometry under `rootElement` for layout defects.
 */
export function auditGeometry(rootElement, policyOverrides = {}) {
  const policy = { ...DEFAULT_GEOMETRY_POLICY, ...policyOverrides };
  const doc = rootElement?.ownerDocument || globalThis.document;
  const win = doc?.defaultView || globalThis;
  const viewportWidth = Number(win?.innerWidth) || 0;
  const viewportHeight = Number(win?.innerHeight) || 0;
  const rootRect = getRect(rootElement) || {
    left: 0,
    top: 0,
    right: viewportWidth,
    bottom: viewportHeight,
    width: viewportWidth,
    height: viewportHeight,
  };

  const findings = [];
  let checkedNodes = 0;

  const walk = (el, inScrollX, clipRight, clipLeft) => {
    const style = getStyle(el, win);
    if (!isVisible(el, style)) return;
    checkedNodes += 1;

    const rect = getRect(el);
    const fixed = style.position === "fixed";
    const boundRight = fixed && viewportWidth > 0 ? viewportWidth : clipRight;
    const boundLeft = fixed ? 0 : clipLeft;
    const tag = String(el.tagName || "").toLowerCase();
    const isHeroActive =
      typeof el.getAttribute === "function" &&
      el.getAttribute("data-hero-flight") === "active";

    // 1. Horizontal overflow
    if (
      policy.overflowLevel !== "off" &&
      !inScrollX &&
      !isHeroActive &&
      rect &&
      rect.width > 0 &&
      rect.height > 0 &&
      boundRight > boundLeft
    ) {
      if (rect.right > boundRight + policy.tolerance) {
        recordFinding(
          findings,
          "geo.horizontal_overflow",
          policy.overflowLevel,
          `Right edge ${rect.right.toFixed(1)}px exceeds bound ${boundRight.toFixed(1)}px`,
          el,
        );
      } else if (rect.left < boundLeft - policy.tolerance) {
        recordFinding(
          findings,
          "geo.horizontal_overflow",
          policy.overflowLevel,
          `Left edge ${rect.left.toFixed(1)}px precedes bound ${boundLeft.toFixed(1)}px`,
          el,
        );
      }
    }

    // 2. Zero-size interactive elements
    if (
      policy.zeroInteractiveLevel !== "off" &&
      isInteractive(el) &&
      !isDisabled(el) &&
      rect &&
      (rect.width <= 0 || rect.height <= 0)
    ) {
      recordFinding(
        findings,
        "geo.zero_size_interactive",
        policy.zeroInteractiveLevel,
        `Interactive control rendered at ${rect.width.toFixed(1)}x${rect.height.toFixed(1)}px`,
        el,
      );
    }

    // 3. Undersized touch targets
    if (
      policy.touchTargetLevel !== "off" &&
      (tag === "button" || tag === "input") &&
      !isDisabled(el) &&
      rect &&
      rect.width > 0 &&
      rect.height > 0 &&
      (rect.width < policy.minTouchTarget || rect.height < policy.minTouchTarget)
    ) {
      recordFinding(
        findings,
        "geo.small_touch_target",
        policy.touchTargetLevel,
        `Touch target ${rect.width.toFixed(1)}x${rect.height.toFixed(1)}px is smaller than ${policy.minTouchTarget}px`,
        el,
      );
    }

    // 4. Unintentional text truncation
    if (
      policy.truncationLevel !== "off" &&
      tag === "span" &&
      String(el.textContent || "").trim().length > 0 &&
      !hasTextTruncationIntent(style)
    ) {
      const sw = Number(el.scrollWidth);
      const cw = Number(el.clientWidth);
      const sh = Number(el.scrollHeight);
      const ch = Number(el.clientHeight);
      if (
        Number.isFinite(sw) && Number.isFinite(cw) && cw > 0 && sw > cw + 2 ||
        Number.isFinite(sh) && Number.isFinite(ch) && ch > 0 && sh > ch + 2
      ) {
        recordFinding(
          findings,
          "geo.text_truncation",
          policy.truncationLevel,
          `Text content (${sw}x${sh}) exceeds box (${cw}x${ch}) without ellipsis/line-clamp`,
          el,
        );
      }
    }

    const children = el.children ? [...el.children] : [];
    if (children.length === 0) return;

    // 5. Sibling overlap inside non-overlay flex containers
    if (
      policy.overlapLevel !== "off" &&
      isFlexContainer(style) &&
      !checkModalBackdrop(el) &&
      children.length > 1
    ) {
      const flowKids = [];
      for (const child of children) {
        const cStyle = getStyle(child, win);
        if (!isVisible(child, cStyle) || isOutOfFlow(cStyle)) continue;
        if (
          typeof child.getAttribute === "function" &&
          child.getAttribute("data-hero-flight") === "active"
        ) {
          continue;
        }
        const cRect = getRect(child);
        if (!cRect || cRect.width <= 0 || cRect.height <= 0) continue;
        flowKids.push({ el: child, rect: cRect });
      }
      for (let i = 0; i < flowKids.length; i += 1) {
        for (let j = i + 1; j < flowKids.length; j += 1) {
          const a = flowKids[i].rect;
          const b = flowKids[j].rect;
          const iw = Math.min(a.right, b.right) - Math.max(a.left, b.left);
          const ih = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
          if (iw > policy.overlapTolerance && ih > policy.overlapTolerance) {
            recordFinding(
              findings,
              "geo.sibling_overlap",
              policy.overlapLevel,
              `Overlaps ${describeElement(flowKids[j].el)} by ${iw.toFixed(1)}x${ih.toFixed(1)}px`,
              flowKids[i].el,
            );
          }
        }
      }
    }

    const childInScrollX = inScrollX || isScrollableX(style);
    const clipsX =
      style.overflowX === "hidden" ||
      style.overflowX === "clip" ||
      style.overflow === "hidden" ||
      style.overflow === "clip";
    const nextClipRight =
      clipsX && rect && rect.width > 0 ? Math.min(boundRight, rect.right) : boundRight;
    const nextClipLeft =
      clipsX && rect && rect.width > 0 ? Math.max(boundLeft, rect.left) : boundLeft;

    for (const child of children) {
      walk(child, childInScrollX, nextClipRight, nextClipLeft);
    }
  };

  if (rootElement) {
    const rootChildren = rootElement.children ? [...rootElement.children] : [];
    for (const child of rootChildren) {
      walk(child, false, rootRect.right, rootRect.left);
    }
  }

  let errorCount = 0;
  let warningCount = 0;
  for (const f of findings) {
    if (f.severity === "error") errorCount += 1;
    else if (f.severity === "warning") warningCount += 1;
  }

  return {
    ok: errorCount === 0,
    viewport: { width: viewportWidth, height: viewportHeight },
    checkedNodes,
    errorCount,
    warningCount,
    findings,
  };
}
