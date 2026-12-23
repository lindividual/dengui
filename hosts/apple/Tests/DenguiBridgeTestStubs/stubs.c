#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef uint16_t *moonbit_string_t;
typedef uint8_t *moonbit_bytes_t;

void moonbit_init(void) {}

moonbit_string_t moonbit_make_string_raw(int32_t size) {
  int32_t len = size < 0 ? 0 : size;
  uint32_t *raw = (uint32_t *)calloc(1, sizeof(uint32_t) + (size_t)(len + 1) * sizeof(uint16_t));
  if (!raw) return NULL;
  raw[0] = (uint32_t)len;
  return (moonbit_string_t)(raw + 1);
}

moonbit_bytes_t moonbit_make_bytes(int32_t size, int init) {
  int32_t len = size < 0 ? 0 : size;
  uint32_t *raw = (uint32_t *)calloc(1, sizeof(uint32_t) + (size_t)len);
  if (!raw) return NULL;
  raw[0] = (uint32_t)len;
  uint8_t *body = (uint8_t *)(raw + 1);
  if (init != 0 && len > 0) {
    memset(body, init, (size_t)len);
  }
  return body;
}

void moonbit_decref(void *obj) {
  if (!obj) return;
  uint32_t *raw = ((uint32_t *)obj) - 1;
  free(raw);
}

void deng_setup(void) {}
const uint16_t *deng_snapshot(void) { return moonbit_make_string_raw(0); }
const uint16_t *deng_dispatch(const uint16_t *event_json) {
  (void)event_json;
  return moonbit_make_string_raw(0);
}
const uint16_t *deng_resolve(int32_t effect_id, const uint16_t *result_json) {
  (void)effect_id;
  (void)result_json;
  return moonbit_make_string_raw(0);
}
const uint16_t *deng_set_env(const uint16_t *env_json) {
  (void)env_json;
  return moonbit_make_string_raw(0);
}
const uint16_t *deng_debug(const uint16_t *command_json) {
  (void)command_json;
  return moonbit_make_string_raw(0);
}
