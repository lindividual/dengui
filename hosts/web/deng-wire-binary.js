// Compact DGW1 / zero-JSON DGW2 binary production wire decoder (zero dependencies).
import { enumFromOrdinal, builtinIconAt } from './deng-semantic-protocol.generated.js';

const DGW_VERSION = 1;
const DGW_KIND_STEP = 1;
const DGW_KIND_ROW_PAGE = 2;
const DGW_KIND_ERROR = 3;

const DGW_FLAG_CHANGED = 1;
const DGW_FLAG_OK = 2;

const TAG_REV = 0x01;
const TAG_PENDING_EFFECTS = 0x02;
const TAG_ACTIVE_SUBS = 0x03;
const TAG_CHANGED_SLICE = 0x04;
const TAG_SLICE_ENTRY = 0x05;
const TAG_EFFECT_JSON = 0x06;
const TAG_SUB_OP_JSON = 0x07;
const TAG_CANCELLED_EFFECT = 0x08;
const TAG_VIEW_MODEL_JSON = 0x09;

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
  if (u8.byteLength < 8) throw new Error('DGW1 frame too short');
  if (u8[0] !== 0x44 || u8[1] !== 0x47 || u8[2] !== 0x57 || u8[3] !== 0x31) {
    throw new Error('invalid DGW1 magic');
  }
  if (u8[4] !== DGW_VERSION) {
    throw new Error(`unsupported DGW1 version: ${u8[4]}`);
  }
  return { kind: u8[5], flags: dv.getUint16(6, true) };
}

function readErrorMessage(u8, dv) {
  let message = '';
  let pos = 8;
  while (pos < u8.byteLength) {
    if (pos + 5 > u8.byteLength) throw new Error('truncated DGW1 TLV header');
    const tag = u8[pos];
    const len = dv.getInt32(pos + 1, true);
    const start = pos + 5;
    if (len < 0 || start + len > u8.byteLength) throw new Error('truncated DGW1 TLV payload');
    if (tag === TAG_ERROR_UTF8) {
      message = utf8Decoder.decode(u8.subarray(start, start + len));
    }
    pos = start + len;
  }
  return message;
}

export function decodeBinaryStep(bytes) {
  const { u8, dv } = toView(bytes);
  if (u8.byteLength >= 8 && u8[0] === 0x44 && u8[1] === 0x47 && u8[2] === 0x57 && u8[3] === 0x32) {
    return decodeDgw2Step(u8, dv);
  }
  const { kind, flags } = readHeader(u8, dv);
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
  if (kind !== DGW_KIND_STEP) {
    throw new Error(`expected DGW1 StepReply or ErrorReply, got ${kind}`);
  }
  const ok = (flags & DGW_FLAG_OK) !== 0;
  const changed = (flags & DGW_FLAG_CHANGED) !== 0;
  let rev = 0;
  let pending_effects = 0;
  let active_subscriptions = 0;
  const changed_slices = [];
  const slices = {};
  const effects = [];
  const sub_ops = [];
  const cancelled_effects = [];
  let hasViewModel = false;
  let view_model;

  let pos = 8;
  while (pos < u8.byteLength) {
    if (pos + 5 > u8.byteLength) throw new Error('truncated DGW1 TLV header');
    const tag = u8[pos];
    const len = dv.getInt32(pos + 1, true);
    const start = pos + 5;
    if (len < 0 || start + len > u8.byteLength) throw new Error('truncated DGW1 TLV payload');
    switch (tag) {
      case TAG_REV:
        if (len !== 4) throw new Error(`invalid TAG_REV length: ${len}`);
        rev = dv.getInt32(start, true);
        break;
      case TAG_PENDING_EFFECTS:
        if (len !== 4) throw new Error(`invalid TAG_PENDING_EFFECTS length: ${len}`);
        pending_effects = dv.getInt32(start, true);
        break;
      case TAG_ACTIVE_SUBS:
        if (len !== 4) throw new Error(`invalid TAG_ACTIVE_SUBS length: ${len}`);
        active_subscriptions = dv.getInt32(start, true);
        break;
      case TAG_CHANGED_SLICE:
        changed_slices.push(utf8Decoder.decode(u8.subarray(start, start + len)));
        break;
      case TAG_SLICE_ENTRY: {
        if (len < 2) throw new Error(`invalid TAG_SLICE_ENTRY length: ${len}`);
        const keyLen = dv.getUint16(start, true);
        if (2 + keyLen > len) throw new Error('TAG_SLICE_ENTRY key exceeds payload');
        const key = utf8Decoder.decode(u8.subarray(start + 2, start + 2 + keyLen));
        const valBytes = u8.subarray(start + 2 + keyLen, start + len);
        slices[key] = valBytes.byteLength === 0
          ? null
          : JSON.parse(utf8Decoder.decode(valBytes));
        break;
      }
      case TAG_EFFECT_JSON:
        effects.push(JSON.parse(utf8Decoder.decode(u8.subarray(start, start + len))));
        break;
      case TAG_SUB_OP_JSON:
        sub_ops.push(JSON.parse(utf8Decoder.decode(u8.subarray(start, start + len))));
        break;
      case TAG_CANCELLED_EFFECT:
        if (len !== 4) throw new Error(`invalid TAG_CANCELLED_EFFECT length: ${len}`);
        cancelled_effects.push(dv.getInt32(start, true));
        break;
      case TAG_VIEW_MODEL_JSON:
        hasViewModel = true;
        view_model = JSON.parse(utf8Decoder.decode(u8.subarray(start, start + len)));
        break;
      default:
        break;
    }
    pos = start + len;
  }

  const out = {
    ok,
    rev,
    changed,
    pending_effects,
    active_subscriptions,
    changed_slices,
    slices,
    effects,
    sub_ops,
    cancelled_effects,
  };
  if (hasViewModel) out.view_model = view_model;
  return out;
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
    throw new Error(`expected DGW1 RowPageReply or ErrorReply, got ${kind}`);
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
    if (pos + 5 > u8.byteLength) throw new Error('truncated DGW1 TLV header');
    const tag = u8[pos];
    const len = dv.getInt32(pos + 1, true);
    const start = pos + 5;
    if (len < 0 || start + len > u8.byteLength) throw new Error('truncated DGW1 TLV payload');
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
    if (readU8() === 0) return { kind: 'literal', text: readStrRef() };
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
        const accessory = (flags & 64) !== 0 ? readBval() : { kind: 'none' };
        return { kind: 'row', id, title, subtitle, value, icon, tone, accessory, disabled, action, actions };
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
    const count = readUVarint();
    const items = new Array(count);
    for (let i = 0; i < count; i += 1) items[i] = readItem();
    const sec = { id, header, footer, items };
    if ((flags & 4) !== 0) sec.sticky_header = true;
    if ((flags & 8) !== 0) sec.reorderable = true;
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

function decodeDgw2Step(u8, dv) {
  if (u8[4] !== 2) throw new Error(`unsupported DGW2 version: ${u8[4]}`);
  const kind = u8[5];
  const flags = dv.getUint16(6, true);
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
