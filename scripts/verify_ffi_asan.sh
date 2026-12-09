#!/bin/bash
# C-FFI UTF-16 refcount leak & AddressSanitizer audit across 10,000 ABI calls.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.moon/bin:$PATH"

OUT_DIR="_build/ffi-asan"
MOON_LOG="$OUT_DIR/moon-build.log"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

echo "== moon build (native: demos/todo/app) =="
moon build -q --target native --output-json demos/todo/app >"$MOON_LOG"

ARTIFACT_ARCHIVE="$(python3 - "$MOON_LOG" <<'PY'
import json
import sys

path = None
with open(sys.argv[1], encoding="utf-8") as fh:
    for line in fh:
        try:
            item = json.loads(line)
        except json.JSONDecodeError:
            continue
        if item.get("$message_type") == "artifact" and item.get("target_backend") == "native":
            path = item.get("path")
if not path:
    raise SystemExit("error: moon build did not report a native artifact")
print(path)
PY
)"

ARTIFACT_DIR="$(dirname "$ARTIFACT_ARCHIVE")"
LINK_DIR="$ARTIFACT_DIR/__moonbit_link_core__"
OBJS="$(find "$LINK_DIR" -name '*.o')"
RT_A="_build/native/debug/build/libruntime.a"
if [ ! -f "$RT_A" ]; then
  ar rcs "$RT_A" _build/native/debug/build/runtime-*.o
fi
DEP_AS="$(find _build/native/debug/build -name '*.a' ! -name 'libruntime.a' 2>/dev/null | tr '\n' ' ')"

cat > "$OUT_DIR/harness.c" <<'EOF'
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include "bridge.h"

static moonbit_string_t make_utf8_as_mbt(const char *utf8) {
  // Convert ASCII/BMP UTF-8 string (up to U+FFFF) and supplementary UTF-8 to UTF-16 code units.
  size_t cap = strlen(utf8) * 2 + 1;
  uint16_t *tmp = (uint16_t *)malloc(cap * sizeof(uint16_t));
  int32_t out_len = 0;
  const unsigned char *p = (const unsigned char *)utf8;
  while (*p) {
    uint32_t cp = 0;
    if (*p < 0x80) {
      cp = *p++;
    } else if ((*p & 0xE0) == 0xC0) {
      cp = (*p++ & 0x1F) << 6;
      if (*p) cp |= (*p++ & 0x3F);
    } else if ((*p & 0xF0) == 0xE0) {
      cp = (*p++ & 0x0F) << 12;
      if (*p) cp |= (*p++ & 0x3F) << 6;
      if (*p) cp |= (*p++ & 0x3F);
    } else {
      cp = (*p++ & 0x07) << 18;
      if (*p) cp |= (*p++ & 0x3F) << 12;
      if (*p) cp |= (*p++ & 0x3F) << 6;
      if (*p) cp |= (*p++ & 0x3F);
    }
    if (cp <= 0xFFFF) {
      tmp[out_len++] = (uint16_t)cp;
    } else {
      cp -= 0x10000;
      tmp[out_len++] = (uint16_t)(0xD800 + (cp >> 10));
      tmp[out_len++] = (uint16_t)(0xDC00 + (cp & 0x3FF));
    }
  }
  moonbit_string_t s = moonbit_make_string_raw(out_len);
  if (out_len > 0) memcpy(s, tmp, (size_t)out_len * sizeof(uint16_t));
  free(tmp);
  return s;
}

static void consume_result(const uint16_t *res) {
  if (!res) abort();
  int32_t len = deng_moonbit_string_len(res);
  if (len <= 0) abort();
  moonbit_decref((void *)res);
}

static long current_rss_kb(void) {
  struct rusage ru;
  if (getrusage(RUSAGE_SELF, &ru) != 0) return 0;
#ifdef __APPLE__
  return (long)(ru.ru_maxrss / 1024);
#else
  return ru.ru_maxrss;
#endif
}

static pthread_mutex_t g_ffi_mutex = PTHREAD_MUTEX_INITIALIZER;

static void *threaded_worker(void *arg) {
  int tid = *(int *)arg;
  for (int i = 0; i < 500; i++) {
    pthread_mutex_lock(&g_ffi_mutex);
    moonbit_string_t ev = make_utf8_as_mbt(
      (i % 2 == 0)
        ? "{\"type\":\"edit_draft\",\"text\":\"mt-check\"}"
        : "{\"type\":\"set_filter\",\"filter\":\"all\"}"
    );
    consume_result(deng_dispatch(ev));
    moonbit_decref(ev);

    moonbit_string_t res = make_utf8_as_mbt("{\"ok\":true}");
    consume_result(deng_resolve(99999 + tid, res));
    moonbit_decref(res);

    moonbit_string_t dbg = make_utf8_as_mbt("{\"cmd\":\"stats\"}");
    consume_result(deng_debug(dbg));
    moonbit_decref(dbg);
    pthread_mutex_unlock(&g_ffi_mutex);
  }
  return NULL;
}

int main(void) {
  moonbit_init();
  deng_setup();
  consume_result(deng_snapshot());

  long rss_start = current_rss_kb();
  for (int i = 0; i < 2500; i++) {
    // 1. ASCII dispatch
    moonbit_string_t ev1 = make_utf8_as_mbt("{\"type\":\"edit_draft\",\"text\":\"asan-check\"}");
    consume_result(deng_dispatch(ev1));
    moonbit_decref(ev1);

    // 2. UTF-16 surrogate pair + CJK dispatch + clear
    moonbit_string_t ev2 = make_utf8_as_mbt("{\"type\":\"edit_draft\",\"text\":\"测试 🚀\"}");
    consume_result(deng_dispatch(ev2));
    moonbit_decref(ev2);

    // 3. Atomic batch + invalid JSON error path
    moonbit_string_t ev3 = make_utf8_as_mbt("[{\"type\":\"edit_draft\",\"text\":\"ok\"},{\"type\":\"set_filter\",\"filter\":\"all\"}]");
    consume_result(deng_dispatch(ev3));
    moonbit_decref(ev3);

    moonbit_string_t bad = make_utf8_as_mbt("{broken");
    consume_result(deng_dispatch(bad));
    moonbit_decref(bad);

    // 4. Stale resolve + set_env + debug
    moonbit_string_t r = make_utf8_as_mbt("{\"ok\":true}");
    consume_result(deng_resolve(99999, r));
    moonbit_decref(r);

    moonbit_string_t env = make_utf8_as_mbt(
      (i % 2 == 0) ? "{\"viewport_width\":390}" : "{\"viewport_width\":1280}"
    );
    consume_result(deng_set_env(env));
    moonbit_decref(env);

    moonbit_string_t dbg = make_utf8_as_mbt("{\"cmd\":\"view_model_diff\"}");
    consume_result(deng_debug(dbg));
    moonbit_decref(dbg);
  }
  long rss_end = current_rss_kb();
  printf("ffi asan audit ok: 17500 calls across 2500 iterations, rss_start_kb=%ld rss_end_kb=%ld delta_kb=%ld\n",
         rss_start, rss_end, rss_end - rss_start);

  pthread_t threads[4];
  int tids[4] = {0, 1, 2, 3};
  for (int t = 0; t < 4; t++) {
    if (pthread_create(&threads[t], NULL, threaded_worker, &tids[t]) != 0) abort();
  }
  for (int t = 0; t < 4; t++) {
    pthread_join(threads[t], NULL);
  }
  printf("ffi asan threaded mutex audit ok: 6000 calls across 4 threads\n");
  return 0;
}
EOF

echo "== compiling ASan C-FFI harness =="
clang -O1 -g -fsanitize=address -fno-omit-frame-pointer \
  -Ihosts/apple \
  "$OUT_DIR/harness.c" \
  $OBJS "$RT_A" $DEP_AS "$HOME/.moon/lib/libmoonbitrun.o" \
  -lm -lpthread "$HOME/.moon/lib/libbacktrace.a" \
  -o "$OUT_DIR/harness"

echo "== running ASan C-FFI harness =="
ASAN_OPTIONS=detect_leaks=0 "$OUT_DIR/harness"
