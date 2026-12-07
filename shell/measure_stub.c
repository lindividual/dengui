// Weak-stub measure for headless builds and tests: monospace approximation.
// The macOS shell provides the strong CoreText implementation; the linker
// prefers it over this weak symbol. Keeping this here means `moon test`
// and headless native builds link without the shell.
#define _POSIX_C_SOURCE 199309L
#include <stdint.h>
#include <time.h>

#if defined(_WIN32)
static int64_t paint_clock_ns(void) {
  struct timespec ts;
  timespec_get(&ts, TIME_UTC);
  return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}
#else
static int64_t paint_clock_ns(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}
#endif

// Weak clock for repaint observability. Hosts may override it with a
// presentation-clock implementation; the fallback is monotonic on POSIX.
__attribute__((weak)) int64_t deng_paint_clock_ns(void) {
  return paint_clock_ns();
}

__attribute__((weak)) int64_t deng_measure_text(uint16_t *text, double size,
                                                int bold, double max_w) {
  (void)bold;
  int len = 0;
  while (text[len] != 0) len++;
  double char_w = size * 0.5;
  double line_h = size * 1.2;
  double natural = len * char_w;
  double w = natural, h = line_h;
  if (natural > max_w && max_w > 0) {
    double lines = natural / max_w;
    int ilines = (int)lines;
    if (lines > ilines) ilines++;
    w = max_w;
    h = line_h * ilines;
  }
  int64_t wi = (int64_t)(w * 64 + 0.5);
  int64_t hi = (int64_t)(h * 64 + 0.5);
  return ((wi & 0xffffffff) << 32) | (hi & 0xffffffff);
}
