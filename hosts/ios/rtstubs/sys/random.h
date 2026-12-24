#pragma once
#include <unistd.h>
#include <stddef.h>
#include <sys/types.h>

extern int getentropy(void *buf, size_t buflen);

static inline ssize_t getrandom(void *buf, size_t buflen, unsigned int flags) {
  (void)flags;
  return getentropy(buf, buflen);
}
