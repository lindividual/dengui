// Compact DGW1 UTF-8/TLV binary production wire decoder (zero dependencies).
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
