#pragma once
#include <stdint.h>

void moonbit_init(void);

typedef uint16_t *moonbit_string_t;
moonbit_string_t moonbit_make_string_raw(int32_t size);
void moonbit_decref(void *obj);

static inline int32_t deng_moonbit_string_len(const uint16_t *s) {
  return s ? (int32_t)((const uint32_t *)s)[-1] : 0;
}

// dengui v2 minimal 6-symbol ABI.
// Returned strings are refcounted MoonBit UTF-16 objects: copy and decref immediately.
void deng_setup(void);
const uint16_t *deng_snapshot(void);
const uint16_t *deng_dispatch(const uint16_t *event_json);
const uint16_t *deng_resolve(int32_t effect_id, const uint16_t *result_json);
const uint16_t *deng_set_env(const uint16_t *env_json);
const uint16_t *deng_debug(const uint16_t *command_json);
