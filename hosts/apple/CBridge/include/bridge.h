#pragma once
#include <dlfcn.h>
#include <stdint.h>

void moonbit_init(void);

typedef uint16_t *moonbit_string_t;
typedef uint8_t *moonbit_bytes_t;
moonbit_string_t moonbit_make_string_raw(int32_t size);
moonbit_bytes_t moonbit_make_bytes(int32_t size, int init);
void moonbit_decref(void *obj);

static inline int32_t deng_moonbit_string_len(const uint16_t *s) {
  return s ? (int32_t)((const uint32_t *)s)[-1] : 0;
}

static inline int32_t deng_moonbit_bytes_len(const uint8_t *b) {
  return b ? (int32_t)((const uint32_t *)b)[-1] : 0;
}

// dengui v2 minimal 6-symbol ABI.
// Returned strings are refcounted MoonBit UTF-16 objects: copy and decref immediately.
void deng_setup(void);
const uint16_t *deng_snapshot(void);
const uint16_t *deng_dispatch(const uint16_t *event_json);
const uint16_t *deng_resolve(int32_t effect_id, const uint16_t *result_json);
const uint16_t *deng_set_env(const uint16_t *env_json);
const uint16_t *deng_debug(const uint16_t *command_json);

// Additive DGW1 binary wire ABI resolved dynamically so v1.0 6-symbol archives
// still link cleanly and fall back to JSON at runtime.
typedef const uint8_t *(*deng_snapshot_bin_fn)(void);
typedef const uint8_t *(*deng_bytes_bin_fn)(const uint8_t *);
typedef const uint8_t *(*deng_resolve_bin_fn)(int32_t, const uint8_t *);

static inline deng_snapshot_bin_fn deng_lookup_snapshot_bin(void) {
  return (deng_snapshot_bin_fn)dlsym(RTLD_DEFAULT, "deng_snapshot_bin");
}

static inline deng_bytes_bin_fn deng_lookup_dispatch_bin(void) {
  return (deng_bytes_bin_fn)dlsym(RTLD_DEFAULT, "deng_dispatch_bin");
}

static inline deng_resolve_bin_fn deng_lookup_resolve_bin(void) {
  return (deng_resolve_bin_fn)dlsym(RTLD_DEFAULT, "deng_resolve_bin");
}

static inline deng_bytes_bin_fn deng_lookup_set_env_bin(void) {
  return (deng_bytes_bin_fn)dlsym(RTLD_DEFAULT, "deng_set_env_bin");
}

static inline int32_t deng_bridge_has_binary(void) {
  return (deng_lookup_snapshot_bin() &&
          deng_lookup_dispatch_bin() &&
          deng_lookup_resolve_bin() &&
          deng_lookup_set_env_bin()) ? 1 : 0;
}

static inline const uint8_t *deng_bridge_snapshot_bin(void) {
  deng_snapshot_bin_fn fn = deng_lookup_snapshot_bin();
  return fn ? fn() : (const uint8_t *)0;
}

static inline const uint8_t *deng_bridge_dispatch_bin(const uint8_t *event_utf8) {
  deng_bytes_bin_fn fn = deng_lookup_dispatch_bin();
  return fn ? fn(event_utf8) : (const uint8_t *)0;
}

static inline const uint8_t *deng_bridge_resolve_bin(int32_t effect_id, const uint8_t *result_utf8) {
  deng_resolve_bin_fn fn = deng_lookup_resolve_bin();
  return fn ? fn(effect_id, result_utf8) : (const uint8_t *)0;
}

static inline const uint8_t *deng_bridge_set_env_bin(const uint8_t *env_utf8) {
  deng_bytes_bin_fn fn = deng_lookup_set_env_bin();
  return fn ? fn(env_utf8) : (const uint8_t *)0;
}
