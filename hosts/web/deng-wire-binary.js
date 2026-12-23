// Zero-JSON DGW2 binary production wire decoder (zero dependencies).
import { enumFromOrdinal, builtinIconAt } from './deng-semantic-protocol.generated.js';

const DGW_VERSION = 2;
const DGW_KIND_STEP = 1;
const DGW_KIND_ROW_PAGE = 2;
const DGW_KIND_ERROR = 3;

const DGW_FLAG_CHANGED = 1;
const DGW_FLAG_OK = 2;

const TAG_REV = 0x01;
const TAG_PENDING_EFFECTS = 0x02;
const TAG_ACTIVE_SUBS = 0x03;
const TAG_CHANGED_SLICE = 0x04;
const TAG_CANCELLED_EFFECT = 0x08;

const TAG_ROW_META = 0x10;
const TAG_ROW_ITEM_JSON = 0x11;
const TAG_ERROR_UTF8 = 0x1F;

const utf8Decoder = new TextDecoder('utf-8', { fatal: true });

function toView(bytes) {
  if (bytes instanceof Uint8Array) {
    return {
      u8: bytes,
      dv: new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength),
    };
  }
  if (bytes instanceof ArrayBuffer) {
    const u8 = new Uint8Array(bytes);
    return { u8, dv: new DataView(bytes) };
  }
  throw new TypeError('expected Uint8Array or ArrayBuffer');
}

function readHeader(u8, dv) {
  if (u8.byteLength < 8) throw new Error('DGW2 frame too short');
  if (u8[0] !== 0x44 || u8[1] !== 0x47 || u8[2] !== 0x57 || u8[3] !== 0x32) {
    throw new Error('invalid DGW2 magic');
  }
  if (u8[4] !== DGW_VERSION) {
    throw new Error(`unsupported DGW2 version: ${u8[4]}`);
  }
  return { kind: u8[5], flags: dv.getUint16(6, true) };
}

function readErrorMessage(u8, dv) {
  let message = '';
  let pos = 8;
  while (pos < u8.byteLength) {
    if (pos + 5 > u8.byteLength) throw new Error('truncated DGW2 TLV header');
    const tag = u8[pos];
    const len = dv.getInt32(pos + 1, true);
    const start = pos + 5;
    if (len < 0 || start + len > u8.byteLength) throw new Error('truncated DGW2 TLV payload');
    if (tag === TAG_ERROR_UTF8) {
      message = utf8Decoder.decode(u8.subarray(start, start + len));
    }
    pos = start + len;
  }
  return message;
}

export function decodeBinaryStep(bytes) {
  const { u8, dv } = toView(bytes);
  const { kind, flags } = readHeader(u8, dv);
  return decodeDgw2Step(u8, dv, kind, flags);
}

export function decodeBinaryRowPage(bytes) {
  const { u8, dv } = toView(bytes);
  const { kind, flags } = readHeader(u8, dv);
  if (kind === DGW_KIND_ERROR) {
    return {
      ok: false,
      error: readErrorMessage(u8, dv),
      rev: 0,
      generation: 0,
      offset: 0,
      total: 0,
      next_offset: null,
      items: [],
    };
  }
  if (kind !== DGW_KIND_ROW_PAGE) {
    throw new Error(`expected DGW2 RowPageReply or ErrorReply, got ${kind}`);
  }
  const ok = (flags & DGW_FLAG_OK) !== 0;
  let rev = 0;
  let generation = 0;
  let offset = 0;
  let total = 0;
  let next_offset = null;
  const items = [];

  let pos = 8;
  while (pos < u8.byteLength) {
    if (pos + 5 > u8.byteLength) throw new Error('truncated DGW2 TLV header');
    const tag = u8[pos];
    const len = dv.getInt32(pos + 1, true);
    const start = pos + 5;
    if (len < 0 || start + len > u8.byteLength) throw new Error('truncated DGW2 TLV payload');
    if (tag === TAG_ROW_META) {
      if (len !== 20) throw new Error(`invalid TAG_ROW_META length: ${len}`);
      rev = dv.getInt32(start, true);
      generation = dv.getInt32(start + 4, true);
      offset = dv.getInt32(start + 8, true);
      total = dv.getInt32(start + 12, true);
      const next = dv.getInt32(start + 16, true);
      next_offset = next >= 0 ? next : null;
    } else if (tag === TAG_ROW_ITEM_JSON) {
      items.push(JSON.parse(utf8Decoder.decode(u8.subarray(start, start + len))));
    }
    pos = start + len;
  }

  return { ok, rev, generation, offset, total, next_offset, items };
}

// --- Zero-JSON DGW2 reader ---

function createDgw2Reader(u8, dv, start, end, strings) {
  let pos = start;
  function readU8() {
    if (pos >= end) throw new Error('DGW2 truncated u8');
    return u8[pos++];
  }
  function readU16LE() {
    if (pos + 2 > end) throw new Error('DGW2 truncated u16');
    const v = dv.getUint16(pos, true);
    pos += 2;
    return v;
  }
  function readI32LE() {
    if (pos + 4 > end) throw new Error('DGW2 truncated i32');
    const v = dv.getInt32(pos, true);
    pos += 4;
    return v;
  }
  function readF64LE() {
    if (pos + 8 > end) throw new Error('DGW2 truncated f64');
    const v = dv.getFloat64(pos, true);
    pos += 8;
    return v;
  }
  function readUVarint() {
    let result = 0;
    let shift = 0;
    while (shift < 35) {
      const b = readU8();
      result |= (b & 0x7f) << shift;
      if ((b & 0x80) === 0) return result >>> 0;
      shift += 7;
    }
    throw new Error('DGW2 uvarint overflow');
  }
  function readStringTable() {
    const count = readUVarint();
    const out = new Array(count);
    for (let i = 0; i < count; i += 1) {
      const len = readUVarint();
      if (len < 0 || pos + len > end) throw new Error('DGW2 truncated string table entry');
      out[i] = utf8Decoder.decode(u8.subarray(pos, pos + len));
      pos += len;
    }
    return out;
  }
  function readStrRef() {
    const idx = readUVarint();
    if (idx >= strings.length) throw new Error(`DGW2 string index out of bounds: ${idx}`);
    return strings[idx];
  }
  function readBval() {
    const tag = readU8();
    switch (tag) {
      case 0x00: return null;
      case 0x01: return false;
      case 0x02: return true;
      case 0x03: return readI32LE();
      case 0x04: return readF64LE();
      case 0x05: return readStrRef();
      case 0x06: {
        const len = readUVarint();
        if (len < 0 || pos + len > end) throw new Error('DGW2 truncated inline string');
        const s = utf8Decoder.decode(u8.subarray(pos, pos + len));
        pos += len;
        return s;
      }
      case 0x07: {
        const count = readUVarint();
        const arr = new Array(count);
        for (let i = 0; i < count; i += 1) arr[i] = readBval();
        return arr;
      }
      case 0x08: {
        const count = readUVarint();
        const obj = {};
        for (let i = 0; i < count; i += 1) {
          const k = readStrRef();
          obj[k] = readBval();
        }
        return obj;
      }
      default:
        throw new Error(`DGW2 unknown BVAL tag: ${tag}`);
    }
  }
  function readText() {
    const tag = readU8();
    if (tag === 0) return { kind: 'literal', text: readStrRef() };
    if (tag === 2) {
      const flags = readU8();
      const line_limit = (flags & 1) !== 0 ? readI32LE() : null;
      const selectable = (flags & 2) !== 0;
      const count = readUVarint();
      const spans = new Array(count);
      for (let i = 0; i < count; i += 1) {
        const sflags = readU8();
        const text = readStrRef();
        const tone = (sflags & 32) !== 0 ? enumFromOrdinal('DengUiTone', readU8()) : null;
        const link = (sflags & 64) !== 0 ? readStrRef() : null;
        const sp = {
          text,
          bold: (sflags & 1) !== 0,
          italic: (sflags & 2) !== 0,
          code: (sflags & 4) !== 0,
          strikethrough: (sflags & 8) !== 0,
          underline: (sflags & 16) !== 0,
        };
        if (tone != null) sp.tone = tone;
        if (link != null) sp.link = link;
        spans[i] = sp;
      }
      const out = { kind: 'rich', spans };
      if (line_limit != null) out.line_limit = line_limit;
      if (selectable) out.selectable = true;
      return out;
    }
    const key = readStrRef();
    const count = readUVarint();
    const args = {};
    for (let i = 0; i < count; i += 1) {
      const k = readStrRef();
      args[k] = readStrRef();
    }
    return { kind: 'key', key, args };
  }
  function readIcon() {
    const tag = readU8();
    if (tag === 0) return null;
    if (tag === 1) return builtinIconAt(readU8());
    if (tag === 2) return `svg:${readStrRef()}`;
    if (tag === 3) return `asset:${readStrRef()}`;
    throw new Error(`DGW2 unknown icon tag: ${tag}`);
  }
  function readConfirm() {
    const flags = readU8();
    const title = readText();
    const confirm_label = readText();
    const body = (flags & 1) !== 0 ? readText() : null;
    const cancel_label = (flags & 2) !== 0 ? readText() : null;
    return { title, body, confirm_label, cancel_label, destructive: (flags & 4) !== 0 };
  }
  function readAction() {
    const flags = readU8();
    const event_json = (flags & 1) !== 0 ? readBval() : null;
    const open_sheet = (flags & 2) !== 0 ? readStrRef() : null;
    const dismiss_sheet = (flags & 4) !== 0;
    const confirm = (flags & 8) !== 0 ? readConfirm() : null;
    return { event_json, open_sheet, dismiss_sheet, confirm };
  }
  function readButton() {
    const flags = readU8();
    const id = readStrRef();
    const label = readText();
    const role = enumFromOrdinal('DengUiButtonRole', readU8()) ?? 'secondary';
    const action = readAction();
    const icon = (flags & 1) !== 0 ? readIcon() : null;
    const btn = { id, label, icon, role, disabled: (flags & 2) !== 0, action };
    if ((flags & 4) !== 0) btn.appearance = readBval();
    if ((flags & 8) !== 0) btn.content = readBval();
    return btn;
  }
  function readToast() {
    const flags = readU8();
    const id = readStrRef();
    const message = readText();
    const tone = enumFromOrdinal('DengUiTone', readU8()) ?? 'default';
    const duration_ms = readI32LE();
    const action = (flags & 1) !== 0 ? readButton() : null;
    const on_dismiss = (flags & 2) !== 0 ? readAction() : null;
    return { id, message, tone, duration_ms, action, on_dismiss };
  }
  function readFocus() {
    return { id: readStrRef(), seq: readI32LE() };
  }
  function readScrollTarget() {
    const id = readStrRef();
    const anchor = enumFromOrdinal('DengUiScrollAnchor', readU8()) ?? 'start';
    const animated = readU8() !== 0;
    const seq = readI32LE();
    return { id, anchor, animated, seq };
  }
  function readBanner() {
    const flags = readU8();
    const id = readStrRef();
    const text = readText();
    const tone = enumFromOrdinal('DengUiTone', readU8()) ?? 'default';
    const icon = (flags & 1) !== 0 ? readIcon() : null;
    const retry_action = (flags & 2) !== 0 ? readAction() : null;
    const retry_label = (flags & 4) !== 0 ? readText() : null;
    return { id, text, tone, icon, retry_action, retry_label };
  }
  function readChoice() {
    const flags = readU8();
    const value = readStrRef();
    const label = readText();
    const detail = (flags & 1) !== 0 ? readText() : null;
    const icon = (flags & 2) !== 0 ? readIcon() : null;
    return { value, label, detail, icon };
  }
  function readAccessory() {
    const tag = readU8();
    if (tag === 0) return { kind: 'none' };
    if (tag === 1) return { kind: 'chevron' };
    if (tag === 2) return { kind: 'checkmark' };
    if (tag === 3) return { kind: 'badge', text: readText() };
    throw new Error(`DGW2 unknown accessory tag: ${tag}`);
  }
  function readPalette() {
    return {
      page: readI32LE(),
      surface: readI32LE(),
      ink: readI32LE(),
      muted: readI32LE(),
      accent: readI32LE(),
    };
  }
  function readStyle() {
    return {
      light: readPalette(),
      dark: readPalette(),
      inset: readI32LE(),
      gap: readI32LE(),
      radius: readI32LE(),
      min_column: readI32LE(),
      max_width: readI32LE(),
      motion_ms: readI32LE(),
      serif: readU8() !== 0,
    };
  }
  function readGroup() {
    const count = readI32LE();
    const columns = readI32LE();
    const min_column = readI32LE();
    const ms = readI32LE();
    const curveOrd = readU8();
    const curve = curveOrd === 0 ? 'Linear' : curveOrd === 2 ? 'EaseInOut' : 'EaseOut';
    const fade = readU8() !== 0;
    const rise = readI32LE();
    const scale = readI32LE();
    return { count, columns, min_column, motion: { ms, curve, fade, rise, scale } };
  }
  function readNavigation() {
    const nflags = readU8();
    const nav = { section: readStrRef(), selected: readStrRef(), rail_width: readI32LE() };
    if ((nflags & 1) !== 0) nav.style = readStrRef();
    if ((nflags & 2) !== 0) {
      const count = readUVarint();
      const destinations = new Array(count);
      for (let i = 0; i < count; i += 1) destinations[i] = readStrRef();
      nav.destinations = destinations;
    }
    return nav;
  }
  function readFloatingBars() {
    const bflags = readU8();
    const bars = {};
    if ((bflags & 1) !== 0) bars.navigation = readStrRef();
    if ((bflags & 2) !== 0) bars.toolbar = readStrRef();
    return bars;
  }
  function readPresentation() {
    const pflags = readU8();
    const pres = { id: readStrRef(), on_dismiss: readBval() };
    if ((pflags & 1) !== 0) pres.split = true;
    if ((pflags & 2) !== 0) {
      const pl = readU8();
      if (pl === 1) pres.placement = 'bottom';
      else if (pl === 2) pres.placement = 'fullscreen';
    }
    return pres;
  }
  function readItem() {
    const kind = readU8();
    switch (kind) {
      case 0: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const tone = enumFromOrdinal('DengUiTone', readU8()) ?? 'default';
        const subtitle = (flags & 1) !== 0 ? readText() : null;
        const value = (flags & 2) !== 0 ? readText() : null;
        const icon = (flags & 4) !== 0 ? readIcon() : null;
        const disabled = (flags & 8) !== 0;
        const action = (flags & 16) !== 0 ? readAction() : null;
        const actions = [];
        if ((flags & 32) !== 0) {
          const count = readUVarint();
          for (let i = 0; i < count; i += 1) actions.push(readButton());
        }
        const accessory = (flags & 64) !== 0 ? readAccessory() : { kind: 'none' };
        const row = { kind: 'row', id, title, subtitle, value, icon, tone, accessory, disabled, action, actions };
        if ((flags & 128) !== 0) row.content = readBval();
        return row;
      }
      case 1: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const value = readF64LE();
        const min = readF64LE();
        const max = readF64LE();
        const step = readF64LE();
        const label = (flags & 1) !== 0 ? readText() : null;
        return { kind: 'slider', id, title, value, min, max, step, label, disabled: (flags & 2) !== 0 };
      }
      case 2: {
        const flags = readU16LE();
        const id = readStrRef();
        const title = readText();
        const value = readStrRef();
        const placeholder = (flags & 1) !== 0 ? readText() : null;
        const keyboard = (flags & 32) !== 0 ? (enumFromOrdinal('DengUiKeyboard', readU8()) ?? 'default') : 'default';
        const submit_label = (flags & 64) !== 0 ? (enumFromOrdinal('DengUiSubmitLabel', readU8()) ?? 'default') : 'default';
        const on_submit = (flags & 8) !== 0 ? readAction() : null;
        const error = (flags & 16) !== 0 ? readText() : null;
        return { kind: 'text_field', id, title, value, placeholder, disabled: (flags & 2) !== 0, secure: (flags & 4) !== 0, keyboard, submit_label, on_submit, error };
      }
      case 3: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const value = readStrRef();
        const min_lines = readI32LE();
        const max_lines = readI32LE();
        const placeholder = (flags & 1) !== 0 ? readText() : null;
        const error = (flags & 4) !== 0 ? readText() : null;
        return { kind: 'text_area', id, title, value, min_lines, max_lines, placeholder, disabled: (flags & 2) !== 0, error };
      }
      case 4: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const subtitle = (flags & 2) !== 0 ? readText() : null;
        const action = readAction();
        return { kind: 'toggle', id, title, subtitle, checked: (flags & 1) !== 0, action };
      }
      case 5: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const value = readStrRef();
        const mode = enumFromOrdinal('DengUiDateMode', readU8()) ?? 'date';
        const min = (flags & 1) !== 0 ? readStrRef() : null;
        const max = (flags & 2) !== 0 ? readStrRef() : null;
        return { kind: 'date_picker', id, title, value, mode, min, max, disabled: (flags & 4) !== 0 };
      }
      case 6: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const selected = (flags & 1) !== 0 ? readStrRef() : null;
        const placeholder = (flags & 2) !== 0 ? readText() : null;
        const count = readUVarint();
        const options = new Array(count);
        for (let i = 0; i < count; i += 1) options[i] = readChoice();
        return { kind: 'search_picker', id, title, selected, placeholder, options, clearable: (flags & 4) !== 0, disabled: (flags & 8) !== 0 };
      }
      case 7: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const label = readText();
        const completed = (flags & 1) !== 0 ? readI32LE() : null;
        const total = readI32LE();
        return { kind: 'progress', id, title, label, completed, total };
      }
      case 8: return { kind: 'button', button: readButton() };
      case 9: return { kind: 'banner', banner: readBanner() };
      case 10: return { kind: 'divider' };
      case 11: return readBval();
      case 12: {
        const id = readStrRef();
        const title = readText();
        const style = enumFromOrdinal('DengUiPickerStyle', readU8()) ?? 'segmented';
        const selected = readStrRef();
        const count = readUVarint();
        const options = new Array(count);
        for (let i = 0; i < count; i += 1) {
          options[i] = { value: readStrRef(), label: readText(), action: readAction() };
        }
        return { kind: 'picker', id, title, style, selected, options };
      }
      case 13: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const icon = (flags & 1) !== 0 ? readIcon() : null;
        const count = readUVarint();
        const actions = new Array(count);
        for (let i = 0; i < count; i += 1) actions[i] = readButton();
        const menu = { kind: 'menu', id, title, icon, disabled: (flags & 2) !== 0, actions };
        if ((flags & 4) !== 0) menu.content = readBval();
        return menu;
      }
      case 14: {
        const flags = readU8();
        const id = readStrRef();
        const title = readText();
        const colCount = readUVarint();
        const columns = new Array(colCount);
        for (let i = 0; i < colCount; i += 1) {
          const cflags = readU8();
          const cid = readStrRef();
          const ctitle = readText();
          const col = { id: cid, title: ctitle };
          if ((cflags & 4) !== 0) col.align = enumFromOrdinal('DengUiColumnAlign', readU8()) ?? 'start';
          if ((cflags & 1) !== 0) col.sortable = true;
          if ((cflags & 2) !== 0) col.width = readI32LE();
          columns[i] = col;
        }
        const rowCount = readUVarint();
        const rows = new Array(rowCount);
        for (let i = 0; i < rowCount; i += 1) {
          const rflags = readU8();
          const rid = readStrRef();
          const cellCount = readUVarint();
          const cells = new Array(cellCount);
          for (let j = 0; j < cellCount; j += 1) cells[j] = readText();
          const row = { id: rid, cells };
          if ((rflags & 1) !== 0) row.action = readAction();
          if ((rflags & 2) !== 0) {
            const ccCount = readUVarint();
            const cell_contents = {};
            for (let j = 0; j < ccCount; j += 1) {
              const colIdx = readUVarint();
              cell_contents[String(colIdx)] = readBval();
            }
            row.cell_contents = cell_contents;
          }
          rows[i] = row;
        }
        const table = { kind: 'table', id, title, columns, rows };
        if ((flags & 1) !== 0) {
          table.sort = {
            column: readStrRef(),
            direction: enumFromOrdinal('DengUiSortDirection', readU8()) ?? 'asc',
          };
        }
        if ((flags & 2) !== 0) table.striped = true;
        return table;
      }
      default:
        throw new Error(`DGW2 unknown item kind: ${kind}`);
    }
  }
  function readSection() {
    const id = readStrRef();
    const flags = readU8();
    const header = (flags & 1) !== 0 ? readText() : null;
    const footer = (flags & 2) !== 0 ? readText() : null;
    const composition = (flags & 16) !== 0 ? readBval() : undefined;
    let grid;
    if ((flags & 32) !== 0) {
      const gflags = readU8();
      const columns = (gflags & 1) !== 0 ? readI32LE() : null;
      const min_width = (gflags & 2) !== 0 ? readI32LE() : null;
      const spacing = readI32LE();
      grid = { spacing };
      if (columns !== null) grid.columns = columns;
      if (min_width !== null) grid.min_width = min_width;
    }
    const count = readUVarint();
    const items = new Array(count);
    for (let i = 0; i < count; i += 1) items[i] = readItem();
    const sec = { id, header, footer, items };
    if ((flags & 4) !== 0) sec.sticky_header = true;
    if ((flags & 8) !== 0) sec.reorderable = true;
    if (grid !== undefined) sec.grid = grid;
    if (composition !== undefined) sec.composition = composition;
    return sec;
  }
  function readScreen() {
    const id = readStrRef();
    const title = readText();
    const title_mode = enumFromOrdinal('DengUiTitleMode', readU8()) ?? 'large';
    const flags = readU16LE();
    const secCount = readUVarint();
    const sections = new Array(secCount);
    for (let i = 0; i < secCount; i += 1) sections[i] = readSection();
    const sheetCount = readUVarint();
    const sheets = new Array(sheetCount);
    for (let i = 0; i < sheetCount; i += 1) {
      const sid = readStrRef();
      const stitle = readText();
      const ssecCount = readUVarint();
      const ssecs = new Array(ssecCount);
      for (let j = 0; j < ssecCount; j += 1) ssecs[j] = readSection();
      sheets[i] = { id: sid, title: stitle, sections: ssecs };
    }
    const screen = { id, title, title_mode, sections, sheets };
    if ((flags & 1) !== 0) screen.selected_row = readStrRef();
    if ((flags & 2) !== 0) screen.row_source = readStrRef();
    if ((flags & 4) !== 0) screen.toast = readToast();
    if ((flags & 8) !== 0) screen.focus = readFocus();
    if ((flags & 16) !== 0) {
      const sflags = readU8();
      const sid = readStrRef();
      const sval = readStrRef();
      const placeholder = (sflags & 1) !== 0 ? readText() : null;
      const on_submit = (sflags & 4) !== 0 ? readAction() : null;
      screen.search = { id: sid, value: sval, placeholder, disabled: (sflags & 2) !== 0, on_submit };
    }
    if ((flags & 32) !== 0) {
      const refreshing = readU8() !== 0;
      screen.refresh = { action: readAction(), refreshing };
    }
    if ((flags & 64) !== 0) {
      screen.labels = { done: readStrRef(), cancel: readStrRef(), retry: readStrRef() };
    }
    if ((flags & 128) !== 0) {
      const extras = readBval();
      if (extras && typeof extras === 'object') Object.assign(screen, extras);
    }
    if ((flags & 256) !== 0) screen.scroll_to = readScrollTarget();
    if ((flags & 512) !== 0) screen.style = readStyle();
    if ((flags & 1024) !== 0) {
      const gCount = readUVarint();
      const layout = new Array(gCount);
      for (let i = 0; i < gCount; i += 1) layout[i] = readGroup();
      screen.layout = layout;
    }
    if ((flags & 2048) !== 0) screen.navigation = readNavigation();
    if ((flags & 4096) !== 0) screen.floating_bars = readFloatingBars();
    if ((flags & 8192) !== 0) screen.presentation = readPresentation();
    return screen;
  }
  function readPatch() {
    const count = readUVarint();
    const values = {};
    let lists = null;
    for (let i = 0; i < count; i += 1) {
      const op = readU8();
      switch (op) {
        case 0x01: values.$title = readText(); break;
        case 0x02: values.$selected_row = readU8() !== 0 ? readStrRef() : null; break;
        case 0x03: values.$toast = readU8() !== 0 ? readToast() : null; break;
        case 0x04: values.$focus = readU8() !== 0 ? readFocus() : null; break;
        case 0x10: values.$scroll_to = readU8() !== 0 ? readScrollTarget() : null; break;
        case 0x05: { const id = readStrRef(); values[id] = readText(); break; }
        case 0x06: { const id = readStrRef(); values[`${id}.$subtitle`] = readU8() !== 0 ? readText() : null; break; }
        case 0x07: { const id = readStrRef(); values[`${id}.$value`] = readU8() !== 0 ? readText() : null; break; }
        case 0x08: { const id = readStrRef(); values[id] = readF64LE(); break; }
        case 0x09: { const id = readStrRef(); values[`${id}.$label`] = readU8() !== 0 ? readText() : null; break; }
        case 0x0A: { const id = readStrRef(); values[id] = readStrRef(); break; }
        case 0x0B: { const id = readStrRef(); values[`${id}.$error`] = readU8() !== 0 ? readText() : null; break; }
        case 0x0C: { const id = readStrRef(); values[id] = readU8() !== 0 ? readStrRef() : null; break; }
        case 0x0D: { const id = readStrRef(); values[id] = readU8() !== 0; break; }
        case 0x0E: {
          const id = readStrRef();
          const completed = readU8() !== 0 ? readI32LE() : null;
          const label = readText();
          values[id] = { completed, label };
          break;
        }
        case 0x0F: {
          const hasSheet = readU8() !== 0;
          const sheet = hasSheet ? readStrRef() : undefined;
          const section = readStrRef();
          const listCount = readUVarint();
          const ops = new Array(listCount);
          for (let j = 0; j < listCount; j += 1) {
            const lop = readU8();
            if (lop === 0) ops[j] = { op: 'remove', id: readStrRef() };
            else if (lop === 1) ops[j] = { op: 'move', id: readStrRef(), index: readUVarint() };
            else if (lop === 2) ops[j] = { op: 'insert', index: readUVarint(), item: readItem() };
            else throw new Error(`DGW2 unknown list op: ${lop}`);
          }
          const entry = sheet ? { sheet, section, ops } : { section, ops };
          (lists ??= []).push(entry);
          break;
        }
        default:
          throw new Error(`DGW2 unknown patch op: ${op}`);
      }
    }
    if (lists) values.$lists = lists;
    return { $values: values };
  }
  return { readStringTable, readStrRef, readBval, readScreen, readPatch };
}

function decodeDgw2Step(u8, dv, kind, flags) {
  if (kind === DGW_KIND_ERROR) {
    return {
      ok: false,
      error: readErrorMessage(u8, dv),
      rev: 0,
      changed: false,
      pending_effects: 0,
      active_subscriptions: 0,
      changed_slices: [],
      slices: {},
      effects: [],
      sub_ops: [],
      cancelled_effects: [],
    };
  }
  if (kind !== DGW_KIND_STEP) throw new Error(`expected DGW2 StepReply or ErrorReply, got ${kind}`);
  const ok = (flags & DGW_FLAG_OK) !== 0;
  const changed = (flags & DGW_FLAG_CHANGED) !== 0;
  let rev = 0;
  let pending_effects = 0;
  let active_subscriptions = 0;
  const changed_slices = [];
  let strings = [];
  const slices = {};
  const effects = [];
  const sub_ops = [];
  const cancelled_effects = [];
  let hasViewModel = false;
  let view_model;

  let pos = 8;
  while (pos < u8.byteLength) {
    if (pos + 5 > u8.byteLength) throw new Error('truncated DGW2 TLV header');
    const tag = u8[pos];
    const len = dv.getInt32(pos + 1, true);
    const start = pos + 5;
    if (len < 0 || start + len > u8.byteLength) throw new Error('truncated DGW2 TLV payload');
    const end = start + len;
    switch (tag) {
      case 0x0A: strings = createDgw2Reader(u8, dv, start, end, []).readStringTable(); break;
      case TAG_REV: rev = dv.getInt32(start, true); break;
      case TAG_PENDING_EFFECTS: pending_effects = dv.getInt32(start, true); break;
      case TAG_ACTIVE_SUBS: active_subscriptions = dv.getInt32(start, true); break;
      case TAG_CHANGED_SLICE: changed_slices.push(utf8Decoder.decode(u8.subarray(start, end))); break;
      case TAG_CANCELLED_EFFECT: cancelled_effects.push(dv.getInt32(start, true)); break;
      case 0x0B: {
        const r = createDgw2Reader(u8, dv, start, end, strings);
        const key = r.readStrRef();
        slices[key] = r.readBval();
        break;
      }
      case 0x0C: {
        const r = createDgw2Reader(u8, dv, start, end, strings);
        const key = r.readStrRef();
        slices[key] = r.readScreen();
        break;
      }
      case 0x0D: {
        const r = createDgw2Reader(u8, dv, start, end, strings);
        const key = r.readStrRef();
        slices[key] = r.readPatch();
        break;
      }
      case 0x16: effects.push(createDgw2Reader(u8, dv, start, end, strings).readBval()); break;
      case 0x17: sub_ops.push(createDgw2Reader(u8, dv, start, end, strings).readBval()); break;
      case 0x19:
        hasViewModel = true;
        view_model = createDgw2Reader(u8, dv, start, end, strings).readBval();
        break;
      default:
        break;
    }
    pos = end;
  }

  const out = {
    ok, rev, changed, pending_effects, active_subscriptions,
    changed_slices, slices, effects, sub_ops, cancelled_effects,
  };
  if (hasViewModel) out.view_model = view_model;
  return out;
}
