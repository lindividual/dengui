// Semantic DOM leaf controls and reorderable list rendering, extracted from
// deng-semantic.js to mirror DengSemanticControls on Apple and Android.
import { reconcile } from './deng-keyed.js';
import { symbol, checkmark } from './deng-icons.js';
import { renderGraphic } from './deng-graphic.js';
import { decodeCompactUiText, isValidDateValue } from './deng-core.js';
import {
  SLIDER_THROTTLE_MS,
  createSliderThrottle,
  node,
  button,
  CURVES,
  applyButtonStyle,
  fieldInputType,
  fieldInputMode,
} from './deng-semantic-models.js';

export function createSemanticControls({
  text,
  resolveText,
  interactive,
  press,
  bind,
  control,
  showModal,
  renderRow,
  setElementSlotBindings,
  updateValue,
  updateHeading,
  revealChange,
  getScreen,
}) {
  function action(b) {
    const el = control(b.id, text(b.label), undefined, 'du-button du-' + b.role);
    if (b.appearance) applyButtonStyle(el, b);
    el.disabled = b.disabled;
    if (b.icon) el.prepend(symbol(b.icon));
    return el;
  }

  function heading(item) {
    const body = node('span', 'du-copy');
    body.append(node('strong', '', text(item.title)));
    if (item.subtitle) body.append(node('small', '', text(item.subtitle)));
    if (item.mono_detail) body.append(node('code', '', item.mono_detail));
    return body;
  }

  function leading(el, item) {
    if (item.icon) el.append(symbol(item.icon));
  }

  // A controlled field keeps the same DOM node while its slice is replaced.
  // Do not overwrite marked text, move the caret on echo or dispatch both
  // compositionend and the browser's final input event.
  const edits = new WeakMap();
  function applyFieldError(row, input, errEl, errVal) {
    const msg = errVal ? text(errVal) : '';
    row.classList.toggle('du-invalid', Boolean(msg));
    if (msg) {
      input.setAttribute('aria-invalid', 'true');
      errEl.textContent = msg;
      errEl.hidden = false;
    } else {
      input.removeAttribute('aria-invalid');
      errEl.textContent = '';
      errEl.hidden = true;
    }
  }
  function textField(item, existing) {
    const row = existing ?? node('label', 'du-field');
    const multiline = item.kind === 'text_area';
    if (!existing) {
      const input = bind(node(multiline ? 'textarea' : 'input'), item.id);
      if (!multiline) input.type = fieldInputType(item);
      const errEl = node('small', 'du-field-error');
      errEl.setAttribute('role', 'alert');
      errEl.hidden = true;
      const state = { composing:false, value:item.value, hasSubmit: !!item.on_submit };
      edits.set(input, state);
      const commit = () => {
        if (!interactive(input) || input.disabled || state.composing || input.value === state.value) return;
        state.value = input.value;
        press('edit', { id: input.dataset.duId, value: input.value });
      };
      input.addEventListener('compositionstart', () => { state.composing = true; });
      input.addEventListener('compositionend', () => { state.composing = false; commit(); });
      input.addEventListener('input', event => { if (!event.isComposing) commit(); });
      if (!multiline) {
        input.addEventListener('keydown', (e) => {
          if (e.key === 'Enter' && !e.isComposing && !input.disabled && state.hasSubmit) {
            e.preventDefault?.();
            commit();
            if (interactive(input)) press('activate', { id: input.dataset.duId + '.$submit' });
          }
        });
      }
      row.append(node('span'), input, errEl);
      setElementSlotBindings(row, [
        {
          key: item.id,
          apply(cur, rawVal) {
            const nextVal = String(rawVal ?? '');
            cur.value = nextVal;
            if (!state.composing) {
              state.value = nextVal;
              if (input.value !== nextVal) input.value = nextVal;
            }
            return true;
          },
        },
        {
          key: item.id + '.$error',
          apply(cur, rawVal) {
            cur.error = rawVal == null ? null : decodeCompactUiText(rawVal);
            applyFieldError(row, input, errEl, cur.error);
            return true;
          },
        },
      ]);
    }
    const [label, input, errEl] = row.children;
    const edit = edits.get(input);
    edit.hasSubmit = !!item.on_submit;
    if (multiline && (edit.min !== item.min_lines || edit.max !== item.max_lines)) {
      input.rows = edit.min = item.min_lines;
      edit.max = item.max_lines;
      input.style.setProperty('--du-min-lines', edit.min);
      input.style.setProperty('--du-max-lines', edit.max);
    }
    if (!multiline) {
      const nextType = fieldInputType(item);
      if (input.type !== nextType) input.type = nextType;
      const mode = fieldInputMode(item);
      if (mode) {
        input.inputMode = mode;
        input.setAttribute('inputmode', mode);
      } else {
        input.removeAttribute('inputmode');
      }
      if (item.submit_label && item.submit_label !== 'default') {
        input.enterKeyHint = item.submit_label;
        input.setAttribute('enterkeyhint', item.submit_label);
      } else {
        input.removeAttribute('enterkeyhint');
      }
    }
    const title = text(item.title);
    if (label.textContent !== title) label.textContent = title;
    input.placeholder = text(item.placeholder);
    input.disabled = item.disabled;
    if (item.disabled) edit.composing = false;
    if (!edit.composing) {
      edit.value = item.value;
      if (input.value !== item.value) input.value = item.value;
    }
    applyFieldError(row, input, errEl, item.error);
    return row;
  }

  const pickers = new WeakMap();
  function searchPicker(item, existing) {
    const root = existing ?? node('div', 'du-field du-search-picker');
    if (!existing) {
      const label = node('span');
      const controls = node('div', 'du-picker-row');
      const trigger = bind(node('button', 'du-picker-trigger'), item.id);
      trigger.type = 'button';
      trigger.setAttribute('aria-haspopup', 'dialog');
      const triggerText = node('span', 'du-picker-trigger-label');
      const chevron = node('span', 'du-chevron', '›');
      chevron.setAttribute('aria-hidden', 'true');
      trigger.append(triggerText, chevron);

      const clearBtn = node('button', 'du-picker-clear', '×');
      clearBtn.type = 'button';
      clearBtn.setAttribute('aria-label', 'Clear');
      clearBtn.hidden = true;

      const dialog = node('dialog', 'du-dialog du-search-picker-dialog');
      const head = node('div', 'du-search-picker-head');
      const dialogTitle = node('strong', 'du-search-picker-title');
      const closeBtn = node('button', 'du-search-picker-close', '×');
      closeBtn.type = 'button';
      closeBtn.setAttribute('aria-label', 'Close');
      head.append(dialogTitle, closeBtn);

      const filterInput = node('input', 'du-search-picker-input');
      filterInput.type = 'search';
      filterInput.autocomplete = 'off';
      filterInput.setAttribute('aria-label', text(item.title));

      const list = node('div', 'du-search-picker-list');
      list.setAttribute('role', 'listbox');
      dialog.append(head, filterInput, list);
      controls.append(trigger, clearBtn);
      root.append(label, controls, dialog);

      const state = { item, selected: item.selected ?? null };
      pickers.set(root, state);

      const openDialog = () => {
        if (typeof dialog.showModal === 'function') showModal(dialog);
        else dialog.setAttribute('open', '');
      };
      const closeDialog = () => {
        if (typeof dialog.close === 'function' && dialog.open) dialog.close();
        else dialog.removeAttribute('open');
      };
      const renderTrigger = () => {
        const cur = state.item;
        const selectedOpt = state.selected == null
          ? null
          : cur.options.find((o) => o.value === state.selected) ?? null;
        if (selectedOpt) {
          const detailTxt = selectedOpt.detail ? ` · ${text(selectedOpt.detail)}` : '';
          triggerText.textContent = text(selectedOpt.label) + detailTxt;
          triggerText.classList.remove('du-placeholder');
        } else {
          triggerText.textContent = text(cur.placeholder) || 'Select';
          triggerText.classList.add('du-placeholder');
        }
        trigger.disabled = !!cur.disabled;
        clearBtn.hidden = !(cur.clearable && state.selected != null && !cur.disabled);
        clearBtn.disabled = !!cur.disabled;
      };
      const renderList = () => {
        const cur = state.item;
        const q = filterInput.value.trim().toLowerCase();
        const matches = cur.options.filter((opt) => {
          if (!q) return true;
          const lbl = text(opt.label).toLowerCase();
          const dtl = opt.detail ? text(opt.detail).toLowerCase() : '';
          return lbl.includes(q) || dtl.includes(q) || String(opt.value).toLowerCase().includes(q);
        });
        const items = matches.map((opt) => {
          const btn = node('button', 'du-search-picker-option');
          btn.type = 'button';
          btn.setAttribute('role', 'option');
          btn.dataset.value = opt.value;
          const isSel = opt.value === state.selected;
          btn.setAttribute('aria-selected', String(isSel));
          if (opt.icon) btn.append(symbol(opt.icon));
          const copy = node('span', 'du-copy');
          copy.append(node('strong', '', text(opt.label)));
          if (opt.detail) copy.append(node('small', '', text(opt.detail)));
          btn.append(copy);
          if (isSel) btn.append(checkmark());
          btn.addEventListener('click', () => {
            closeDialog();
            if (!cur.disabled && interactive(trigger)) {
              press('edit', { id: cur.id, value: opt.value });
            }
          });
          return btn;
        });
        list.replaceChildren(...items);
      };
      state.renderTrigger = renderTrigger;
      state.renderList = renderList;
      state.label = label;
      state.dialogTitle = dialogTitle;
      state.filterInput = filterInput;

      trigger.addEventListener('click', () => {
        if (state.item.disabled || !interactive(trigger)) return;
        filterInput.value = '';
        renderList();
        openDialog();
        filterInput.focus?.();
      });
      clearBtn.addEventListener('click', () => {
        if (!state.item.clearable || state.item.disabled || !interactive(trigger)) return;
        press('edit', { id: state.item.id, value: '' });
      });
      closeBtn.addEventListener('click', closeDialog);
      filterInput.addEventListener('input', renderList);
      dialog.addEventListener('cancel', (e) => { e.preventDefault(); closeDialog(); });

      setElementSlotBindings(root, [{
        key: item.id,
        apply(cur, rawVal) {
          const nextSel = rawVal == null ? null : String(rawVal);
          cur.selected = nextSel;
          state.selected = nextSel;
          renderTrigger();
          if (dialog.hasAttribute('open') || dialog.open) renderList();
          return true;
        },
      }]);
    }
    const state = pickers.get(root);
    state.item = item;
    state.selected = item.selected ?? null;
    const title = text(item.title);
    if (state.label.textContent !== title) state.label.textContent = title;
    if (state.dialogTitle.textContent !== title) state.dialogTitle.textContent = title;
    state.filterInput.placeholder = text(item.placeholder) || title;
    state.filterInput.setAttribute('aria-label', title);
    state.renderTrigger();
    if (root.children[2].hasAttribute('open') || root.children[2].open) state.renderList();
    return root;
  }

  function picker(item) {
    const label = text(item.title);
    if (item.style === 'menu') {
      const row = node('label', 'du-row du-menu');
      const select = bind(node('select'), item.id);
      for (const opt of item.options) select.add(new Option(text(opt.label), opt.value));
      select.value = item.selected;
      select.addEventListener('change', () => {
        const option = select.value;
        select.value = item.selected;
        if (interactive(select) && option !== item.selected) press('activate', { id: item.id, option });
      });
      row.append(node('strong', 'du-copy', label), select);
      return row;
    }
    const group = node('fieldset', 'du-picker');
    group.append(node('legend', '', label));
    const buttons = node('div', 'du-segments');
    for (const opt of item.options) {
      const selected = opt.value === item.selected;
      const btn = control(item.id, text(opt.label), opt.value, 'du-option');
      btn.setAttribute('aria-pressed', String(selected));
      buttons.append(btn);
    }
    group.append(buttons);
    return group;
  }

  const graphicCtx = { node, button, text, revealChange, interactive, press };
  function graphic(g, previous, motion, now) {
    return renderGraphic(g, previous, motion, now, graphicCtx);
  }

  const sliders = new WeakMap();
  function slider(item, existing) {
    const wrap = existing ?? node('div', 'du-slider');
    if (!existing) {
      const top = node('div', 'du-slider-header');
      top.append(node('strong'), node('span', 'du-slider-val'));
      const range = bind(node('input'), item.id);
      range.type = 'range';
      const state = {
        dragging: false,
        value: item.value,
        hasLabel: !!item.label,
        item,
        throttle: null,
      };
      state.throttle = createSliderThrottle(SLIDER_THROTTLE_MS, (next) => {
        if (!interactive(range) || range.disabled) return;
        press('edit', { id: state.item.id, value: next });
      });
      sliders.set(range, state);
      const onInput = () => {
        if (!interactive(range) || range.disabled) return;
        const next = Number(range.value);
        if (!Number.isFinite(next)) return;
        state.value = next;
        if (!state.hasLabel) top.lastElementChild.textContent = String(next);
        if (state.dragging) state.throttle.onInput(next);
        else state.throttle.flush(next);
      };
      const endDrag = () => {
        state.dragging = false;
        if (!interactive(range) || range.disabled) return;
        const next = Number(range.value);
        if (Number.isFinite(next)) {
          state.value = next;
          if (!state.hasLabel) top.lastElementChild.textContent = String(next);
          state.throttle.flush(next);
        }
      };
      range.addEventListener('pointerdown', () => { state.dragging = true; });
      range.addEventListener('pointerup', endDrag);
      range.addEventListener('pointercancel', endDrag);
      range.addEventListener('blur', () => { if (state.dragging) endDrag(); });
      range.addEventListener('input', onInput);
      range.addEventListener('change', endDrag);
      wrap.append(top, range);
      setElementSlotBindings(wrap, [
        {
          key: item.id,
          apply(cur, rawVal) {
            const nextVal = Number(rawVal);
            if (!Number.isFinite(nextVal)) return false;
            cur.value = nextVal;
            if (!state.dragging) {
              state.value = nextVal;
              state.throttle.syncExternal(nextVal);
              if (Number(range.value) !== nextVal) range.value = String(nextVal);
              if (!state.hasLabel) top.lastElementChild.textContent = String(nextVal);
            }
            return true;
          },
        },
        {
          key: item.id + '.$label',
          apply(cur, rawVal) {
            const nextLabel = decodeCompactUiText(rawVal);
            cur.label = nextLabel;
            state.hasLabel = !!nextLabel;
            top.lastElementChild.textContent = nextLabel
              ? text(nextLabel)
              : String(state.dragging ? state.value : cur.value);
            return true;
          },
        },
      ]);
    }
    const [top, range] = wrap.children;
    const state = sliders.get(range);
    state.item = item;
    state.hasLabel = !!item.label;
    top.firstElementChild.textContent = text(item.title);
    top.lastElementChild.textContent = item.label
      ? text(item.label)
      : String(state.dragging ? state.value : item.value);
    range.min = String(item.min);
    range.max = String(item.max);
    range.step = item.step > 0 ? String(item.step) : 'any';
    range.disabled = !!item.disabled;
    if (item.disabled) state.dragging = false;
    if (!state.dragging) {
      state.value = item.value;
      state.throttle.syncExternal(item.value);
      if (Number(range.value) !== item.value) range.value = String(item.value);
    }
    return wrap;
  }

  function datePicker(item, existing) {
    const row = existing ?? node('label', 'du-row du-date-picker');
    if (!existing) {
      const input = bind(node('input'), item.id);
      input.addEventListener('change', () => {
        if (!interactive(input) || input.disabled || !input.value) return;
        if (input.value !== input.dataset.duLast) {
          input.dataset.duLast = input.value;
          press('edit', { id: item.id, value: input.value });
        }
      });
      row.append(node('strong', 'du-copy'), input);
      setElementSlotBindings(row, [{
        key: item.id,
        apply(cur, rawVal) {
          const nextVal = String(rawVal ?? '');
          if (!isValidDateValue(nextVal, cur.mode)) return true;
          cur.value = nextVal;
          input.dataset.duLast = nextVal;
          if (input.value !== nextVal) input.value = nextVal;
          return true;
        },
      }]);
    }
    const [label, input] = row.children;
    label.textContent = text(item.title);
    input.type = item.mode === 'time' ? 'time' : item.mode === 'date_time' ? 'datetime-local' : 'date';
    input.min = item.min && isValidDateValue(item.min, item.mode) ? item.min : '';
    input.max = item.max && isValidDateValue(item.max, item.mode) ? item.max : '';
    input.disabled = !!item.disabled;
    const safeVal = isValidDateValue(item.value, item.mode) ? item.value : '';
    input.dataset.duLast = safeVal;
    if (input.value !== safeVal) input.value = safeVal;
    return row;
  }

  function menuItem(item, renderSlot) {
    const details = node('details', 'du-action-menu');
    const summary = node('summary', 'du-row');
    summary.dataset.duId = item.id;
    summary.setAttribute('aria-label', text(item.title));
    if (item.disabled) {
      summary.setAttribute('aria-disabled', 'true');
      details.tabIndex = -1;
      summary.addEventListener('click', e => e.preventDefault());
    }
    const slotNode = item.content;
    if (slotNode && renderSlot) {
      summary.append(renderSlot(slotNode));
    } else {
      if (item.icon) summary.append(symbol(item.icon));
      summary.append(node('strong', 'du-copy', text(item.title)), node('span', 'du-chevron', '▾'));
    }
    const panel = node('div', 'du-menu-panel');
    for (const btn of item.actions) {
      const el = action({ ...btn, disabled: !!item.disabled || !!btn.disabled });
      el.addEventListener('click', () => { details.open = false; });
      panel.append(el);
    }
    details.addEventListener('keydown', e => {
      if (e.key === 'Escape' && details.open) {
        e.preventDefault();
        details.open = false;
        summary.focus();
      }
    });
    details.append(summary, panel);
    return details;
  }

  function render(item, activateRow, renderSlot) {
    switch (item.kind) {
      case 'row': {
        const hasAction = !!item.action;
        const hasActions = Array.isArray(item.actions) && item.actions.length > 0;
        const slotNode = item.content;
        if (!slotNode && !hasAction && !hasActions && renderRow) {
          const custom = renderRow(item, text);
          if (custom) return custom;
        }
        const row = !hasAction ? node('div', 'du-row') :
          activateRow ? bind(button('', activateRow, 'du-row'), item.id) : control(item.id, '', undefined, 'du-row');
        if (hasAction && item.disabled) row.disabled = true;
        row.dataset.tone = item.tone;
        if (slotNode && renderSlot) {
          row.setAttribute('aria-label', text(item.title));
          row.append(renderSlot(slotNode));
        } else {
          leading(row, item);
          row.append(heading(item));
          if (item.value) row.append(node('span', 'du-value', text(item.value)));
          const a = item.accessory;
          if (a?.kind === 'badge') row.append(node('span', 'du-badge', text(a.text)));
          if (a?.kind === 'chevron') row.append(node('span', 'du-chevron', '›'));
          if (a?.kind === 'checkmark') row.append(checkmark());
        }
        const rowEl = row;
        const outEl = !hasActions ? row : (() => {
          const wrap = node('div', 'du-row-wrap');
          const bar = node('div', 'du-row-actions');
          for (const btn of item.actions) {
            bar.append(action({ ...btn, disabled: !!item.disabled || !!btn.disabled }));
          }
          wrap.append(row, bar);
          return wrap;
        })();
        const copyEl = rowEl.querySelector('.du-copy');
        if (item.id && copyEl) {
          setElementSlotBindings(outEl, [
            {
              key: item.id,
              apply(cur, rawVal, motion, now) {
                const nextTitle = decodeCompactUiText(rawVal);
                cur.title = nextTitle;
                if (copyEl.firstElementChild) {
                  updateValue(copyEl.firstElementChild, text(nextTitle), motion, now);
                }
                return true;
              },
            },
            {
              key: item.id + '.$subtitle',
              apply(cur, rawVal, motion, now) {
                cur.subtitle = decodeCompactUiText(rawVal);
                updateHeading(copyEl, cur, motion, now);
                return true;
              },
            },
            {
              key: item.id + '.$value',
              apply(cur, rawVal, motion, now) {
                const nextVal = decodeCompactUiText(rawVal);
                cur.value = nextVal;
                const valEl = rowEl.querySelector(':scope > .du-value');
                if (!nextVal) {
                  valEl?.remove();
                } else if (valEl) {
                  updateValue(valEl, text(nextVal), motion, now);
                } else {
                  const created = node('span', 'du-value', text(nextVal));
                  copyEl.after(created);
                  revealChange(created, motion, now);
                }
                return true;
              },
            },
          ]);
        }
        return outEl;
      }
      case 'picker': return picker(item);
      case 'search_picker': return searchPicker(item);
      case 'table': return dataTable(item, renderSlot);
      case 'menu': return menuItem(item, renderSlot);
      case 'toggle': {
        const row = control(item.id, '', undefined, 'du-row');
        row.setAttribute('role', 'switch');
        row.setAttribute('aria-checked', String(item.checked));
        row.append(heading(item), node('span', 'du-switch'));
        setElementSlotBindings(row, [{
          key: item.id,
          apply(cur, rawVal) {
            cur.checked = Boolean(rawVal);
            row.setAttribute('aria-checked', String(cur.checked));
            return true;
          },
        }]);
        return row;
      }
      case 'banner': {
        const b = item.banner;
        const el = node('div', 'du-banner');
        el.dataset.tone = b.tone;
        el.setAttribute('role', 'status');
        if (b.icon) el.append(symbol(b.icon));
        el.append(node('span', 'du-copy', text(b.text)));
        if (b.retry_action) {
          const retry = b.retry_label ? text(b.retry_label) : getScreen()?.labels?.retry ?? resolveText('app.retry', {});
          el.append(control(b.id, retry, undefined, 'du-link'));
        }
        return el;
      }
      case 'button': {
        const b = item.button;
        const slotNode = b.content;
        if (slotNode && renderSlot) {
          const el = control(b.id, '', undefined, 'du-btn du-slot-btn');
          if (b.disabled) el.disabled = true;
          el.setAttribute('aria-label', text(b.label));
          el.append(renderSlot(slotNode));
          return el;
        }
        return action(b);
      }
      case 'divider': return node('hr');
      default: throw new Error('Unknown semantic control ' + item.kind);
    }
  }

  // Keep the accessible state current even while the visual fill is
  // catching up. Transform transitions retarget from the displayed width.
  function progress(item, previous, motion) {
    const el = previous ?? node('div', 'du-progress');
    if (!previous) {
      el.setAttribute('role', 'progressbar');
      const caption = node('div', 'du-progress-caption');
      caption.append(node('span'), node('span'));
      const track = node('div', 'du-progress-track');
      track.append(node('div', 'du-progress-fill'));
      el.append(caption, track);
      setElementSlotBindings(el, [{
        key: item.id,
        apply(cur, rawVal, curMotion) {
          if (!rawVal || typeof rawVal !== 'object') return false;
          cur.completed = rawVal.completed ?? null;
          cur.label = decodeCompactUiText(rawVal.label);
          progress(cur, el, curMotion);
          return true;
        },
      }]);
    }
    const [title, label] = el.firstElementChild.children;
    const fill = el.lastElementChild.firstElementChild;
    title.textContent = text(item.title);
    label.textContent = text(item.label);
    el.setAttribute('aria-label', title.textContent);
    el.setAttribute('aria-valuetext', label.textContent);
    el.setAttribute('aria-valuemin', '0');
    el.setAttribute('aria-valuemax', item.total);
    const known = item.completed != null;
    const animate = known && el.hasAttribute('aria-valuenow') && motion?.ms;
    el.classList.toggle('du-progress-busy', !known);
    el.classList.toggle('du-running', !known && motion?.ms !== 0 && getScreen()?.style?.motion_ms !== 0);
    fill.style.setProperty('--du-progress-ms', (animate ? motion.ms : 0) + 'ms');
    fill.style.setProperty('--du-progress-curve', CURVES[motion?.curve] ?? 'ease-out');
    if (known) {
      el.setAttribute('aria-valuenow', item.completed);
      fill.style.transform = 'scaleX(' + item.completed / item.total + ')';
    } else {
      el.removeAttribute('aria-valuenow');
      fill.style.removeProperty('transform');
    }
    return el;
  }

  function dataTable(item, renderSlot) {
    const wrap = node('div', 'du-table-wrap');
    const table = node('table', 'du-table');
    table.dataset.duId = item.id;
    table.setAttribute('aria-label', text(item.title));
    if (item.striped) table.dataset.striped = 'true';
    const thead = node('thead');
    const headRow = node('tr');
    for (const col of item.columns) {
      const th = node('th');
      th.dataset.align = col.align ?? 'start';
      if (col.width != null) th.style.minWidth = `${col.width}px`;
      const isActiveSort = item.sort?.column === col.id;
      const curDir = isActiveSort ? item.sort.direction : null;
      if (col.sortable) {
        th.setAttribute('aria-sort', curDir === 'asc' ? 'ascending' : curDir === 'desc' ? 'descending' : 'none');
        const nextDir = curDir === 'asc' ? 'desc' : 'asc';
        const btn = node('button', 'du-table-sort');
        btn.type = 'button';
        btn.dataset.column = col.id;
        bind(btn, item.id, col.id);
        const indicator = curDir === 'asc' ? ' ▲' : curDir === 'desc' ? ' ▼' : ' ⇅';
        btn.textContent = text(col.title) + indicator;
        btn.addEventListener('click', () => {
          if (interactive(btn)) {
            press('edit', { id: item.id, value: { column: col.id, direction: nextDir } });
          }
        });
        th.append(btn);
      } else {
        th.textContent = text(col.title);
      }
      headRow.append(th);
    }
    thead.append(headRow);
    const tbody = node('tbody');
    for (const r of item.rows) {
      const tr = node('tr');
      tr.dataset.rowId = r.id;
      if (r.action) {
        tr.className = 'du-table-row-action';
        tr.dataset.duId = r.id;
        tr.tabIndex = 0;
        const triggerRow = () => {
          if (interactive(tr)) press('activate', { id: r.id });
        };
        tr.addEventListener('click', triggerRow);
        tr.addEventListener('keydown', (e) => {
          if ((e.key === 'Enter' || e.key === ' ') && !e.isComposing) {
            e.preventDefault?.();
            triggerRow();
          }
        });
      }
      for (const [ci, cellText] of r.cells.entries()) {
        const cellSlot = r.cell_contents?.[String(ci)];
        const td = cellSlot && renderSlot ? node('td') : node('td', '', text(cellText));
        if (cellSlot && renderSlot) {
          td.setAttribute('aria-label', text(cellText));
          td.append(renderSlot(cellSlot));
        }
        td.dataset.align = item.columns[ci]?.align ?? 'start';
        tr.append(td);
      }
      tbody.append(tr);
    }
    table.append(thead, tbody);
    wrap.append(table);
    return wrap;
  }

  // Keep drag controls outside buttons, labels and editors. Reuse wrappers by
  // row identity, but detach them entirely when the section stops reordering.
  const reorderRows = new WeakMap();
  const reorderState = new WeakMap();
  function renderReorderableList(list, section, rows) {
    const state = reorderState.get(list) ?? { dragging: null, pointerDrag: null };
    state.ids = Array.from(rows.keys());
    state.sectionId = section.id;
    reorderState.set(list, state);
    const wrappers = [];
    for (const [id, { el }] of rows) {
      let wrap = reorderRows.get(el);
      if (!wrap) {
        wrap = node('div', 'du-reorder-row');
        wrap.dataset.duReorderId = id;
        const handle = node('span', 'du-drag-handle', '⋮⋮');
        handle.tabIndex = 0;
        handle.draggable = true;
        handle.setAttribute('aria-keyshortcuts', 'Alt+ArrowUp Alt+ArrowDown');
        handle.setAttribute('role', 'group');
        handle.dataset.duId = section.id;
        handle.dataset.duOption = id;
        wrap.append(el, handle);
        reorderRows.set(el, wrap);
        const move = (from, to) => {
          if (!interactive(wrap) || from < 0 || to < 0 || to >= state.ids.length || from === to) return;
          const next = [...state.ids];
          next.splice(to, 0, next.splice(from, 1)[0]);
          press('edit', { id: state.sectionId, value: next });
        };

        // Smooth pointer-driven live drag-to-reorder with lifted card & real-time sibling displacement.
        const startPointerDrag = (e) => {
          if (e.button != null && e.button !== 0) return;
          if (!interactive(wrap) || state.pointerDrag) return;
          const onHandle = Boolean(e.target.closest?.('.du-drag-handle'));
          if (!onHandle && e.target.closest?.('button,input,select,textarea,a,[role=switch]')) return;
          e.preventDefault();
          const orderedWraps = Array.from(list.children).filter(c => c.classList?.contains('du-reorder-row'));
          const fromIndex = orderedWraps.indexOf(wrap);
          if (fromIndex < 0) return;
          const rects = orderedWraps.map(w => w.getBoundingClientRect());
          const draggedRect = rects[fromIndex];
          const draggedH = draggedRect.height || 52;
          const pointerId = e.pointerId;
          const startY = e.clientY;
          let active = false;
          let targetIndex = fromIndex;

          const updateSiblings = (nextTarget) => {
            targetIndex = nextTarget;
            for (let i = 0; i < orderedWraps.length; i++) {
              if (i === fromIndex) continue;
              const sibling = orderedWraps[i];
              let shift = 0;
              if (fromIndex < targetIndex && i > fromIndex && i <= targetIndex) shift = -draggedH;
              else if (fromIndex > targetIndex && i >= targetIndex && i < fromIndex) shift = draggedH;
              sibling.style.transform = shift === 0 ? '' : `translate3d(0, ${shift}px, 0)`;
            }
          };

          const cleanupDrag = (commit) => {
            window.removeEventListener('pointermove', onPointerMove);
            window.removeEventListener('pointerup', onPointerUp);
            window.removeEventListener('pointercancel', onPointerCancel);
            if (pointerId != null && typeof handle.releasePointerCapture === 'function') {
              try { handle.releasePointerCapture(pointerId); } catch (_) {}
            }
            state.pointerDrag = null;
            if (!active) return;
            list.classList.remove('du-reorder-active');
            wrap.classList.remove('du-reorder-lifted', 'du-dragging');
            for (const w of orderedWraps) {
              w.style.transform = '';
              w.style.transition = '';
            }
            if (commit && targetIndex !== fromIndex) {
              move(fromIndex, targetIndex);
            }
          };

          const onPointerMove = (ev) => {
            if (pointerId != null && ev.pointerId != null && ev.pointerId !== pointerId) return;
            const dy = ev.clientY - startY;
            if (!active) {
              if (Math.abs(dy) < 4) return;
              active = true;
              state.pointerDrag = { id, fromIndex };
              list.classList.add('du-reorder-active');
              wrap.classList.add('du-reorder-lifted', 'du-dragging');
              if (pointerId != null && typeof handle.setPointerCapture === 'function') {
                try { handle.setPointerCapture(pointerId); } catch (_) {}
              }
            }
            const minDy = (rects[0].top - draggedRect.top) - 12;
            const maxDy = (rects[rects.length - 1].bottom - draggedRect.bottom) + 12;
            const clampedDy = Math.min(maxDy, Math.max(minDy, dy));
            wrap.style.transform = `translate3d(0, ${clampedDy}px, 0) scale(1.018)`;

            const centerY = draggedRect.top + draggedH / 2 + clampedDy;
            let nextIdx = fromIndex;
            if (clampedDy > 0) {
              for (let i = fromIndex + 1; i < rects.length; i++) {
                if (centerY > rects[i].top + rects[i].height * 0.5) nextIdx = i;
              }
            } else if (clampedDy < 0) {
              for (let i = fromIndex - 1; i >= 0; i--) {
                if (centerY < rects[i].top + rects[i].height * 0.5) nextIdx = i;
              }
            }
            if (nextIdx !== targetIndex) updateSiblings(nextIdx);
          };

          const onPointerUp = (ev) => {
            if (pointerId != null && ev.pointerId != null && ev.pointerId !== pointerId) return;
            cleanupDrag(true);
          };
          const onPointerCancel = () => cleanupDrag(false);

          window.addEventListener('pointermove', onPointerMove);
          window.addEventListener('pointerup', onPointerUp);
          window.addEventListener('pointercancel', onPointerCancel);
        };
        wrap.addEventListener('pointerdown', startPointerDrag);

        // Keep HTML5 DnD fallback for assistive tech and synthetic DnD tests.
        handle.addEventListener('dragstart', e => {
          if (state.pointerDrag) {
            e.preventDefault();
            return;
          }
          state.dragging = id;
          if (e.dataTransfer) {
            e.dataTransfer.effectAllowed = 'move';
            e.dataTransfer.setData('text/plain', id);
          }
          wrap.classList.add('du-dragging');
        });
        handle.addEventListener('dragend', () => {
          wrap.classList.remove('du-dragging');
          state.dragging = null;
        });
        wrap.addEventListener('dragover', e => {
          if (state.dragging != null) e.preventDefault();
        });
        wrap.addEventListener('drop', e => {
          if (state.dragging == null) return;
          e.preventDefault();
          const from = state.ids.indexOf(state.dragging);
          state.dragging = null;
          move(from, state.ids.indexOf(id));
        });
        handle.addEventListener('keydown', e => {
          if (!e.altKey || e.isComposing || (e.key !== 'ArrowUp' && e.key !== 'ArrowDown')) return;
          e.preventDefault();
          const from = state.ids.indexOf(id);
          move(from, from + (e.key === 'ArrowUp' ? -1 : 1));
        });
      }
      if (wrap.firstElementChild !== el) wrap.prepend(el);
      const item = section.items[wrappers.length];
      wrap.lastElementChild.setAttribute('aria-label', text(item.title ?? item.button?.label) || id);
      wrappers.push(wrap);
    }
    reconcile(list, wrappers);
  }

  return {
    action,
    heading,
    leading,
    applyFieldError,
    textField,
    searchPicker,
    picker,
    graphic,
    slider,
    datePicker,
    menuItem,
    dataTable,
    progress,
    render,
    renderReorderableList,
  };
}
