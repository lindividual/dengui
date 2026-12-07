// iOS simulator SDK lacks sys/random.h but ships getentropy(3),
// which is the same kernel interface with a length cap. The runtime
// uses getrandom for small seed buffers only, so the cap is irrelevant.
#pragma once
#include <unistd.h>
#include <stddef.h>
#include <sys/types.h>

// present in libSystem on every Apple OS since forever, just not
// declared in the iOS simulator SDK's public headers
extern int getentropy(void *buf, size_t buflen);

static inline ssize_t getrandom(void *buf, size_t buflen, unsigned int flags) {
  (void)flags;
  return getentropy(buf, buflen);
}
