// libbacktrace stubs for platforms where we do not ship the library.
// Symbolication is a debugging luxury, not a runtime necessity: these
// no-op implementations keep the contract (error callbacks, zero
// returns) so panics still crash correctly, just without frames.
#include <stdint.h>

typedef void (*backtrace_error_callback)(void *data, const char *msg, int errnum);

struct backtrace_state;

struct backtrace_state *backtrace_create_state(const char *filename,
                                               int threaded,
                                               backtrace_error_callback error_callback,
                                               void *data) {
  (void)filename; (void)threaded; (void)error_callback; (void)data;
  return (struct backtrace_state *)0;
}

typedef int (*backtrace_full_callback)(void *data, uintptr_t pc, const char *filename,
                                       int lineno, const char *function);

int backtrace_full(struct backtrace_state *state, uintptr_t pc,
                   backtrace_full_callback callback,
                   backtrace_error_callback error_callback, void *data) {
  (void)state; (void)pc; (void)callback; (void)error_callback; (void)data;
  return 0;
}

typedef void (*backtrace_syminfo_callback)(void *data, uintptr_t pc, const char *symname,
                                           uintptr_t symval, uintptr_t symsize);

int backtrace_syminfo(struct backtrace_state *state, uintptr_t pc,
                      backtrace_syminfo_callback callback,
                      backtrace_error_callback error_callback, void *data) {
  (void)state; (void)pc; (void)callback; (void)error_callback; (void)data;
  return 0;
}

typedef void (*backtrace_pcinfo_callback)(void *data, uintptr_t pc, const char *filename,
                                          int lineno, const char *function);

int backtrace_pcinfo(struct backtrace_state *state, uintptr_t pc,
                     backtrace_pcinfo_callback callback,
                     backtrace_error_callback error_callback, void *data) {
  (void)state; (void)pc; (void)callback; (void)error_callback; (void)data;
  return 0;
}
