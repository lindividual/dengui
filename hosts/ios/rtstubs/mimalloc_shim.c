#include <stdlib.h>
#include <string.h>

void *mi_malloc(size_t size) { return malloc(size); }
void mi_free(void *ptr) { free(ptr); }
void *mi_calloc(size_t count, size_t size) { return calloc(count, size); }
void *mi_realloc(void *ptr, size_t size) { return realloc(ptr, size); }
void *mi_malloc_aligned(size_t size, size_t alignment) {
  void *p = NULL;
  if (posix_memalign(&p, alignment < sizeof(void *) ? sizeof(void *) : alignment, size) != 0) {
    return NULL;
  }
  return p;
}
void mi_free_aligned(void *ptr, size_t alignment) { (void)alignment; free(ptr); }
size_t mi_malloc_size(const void *ptr) { (void)ptr; return 0; }
size_t mi_malloc_usable_size(const void *ptr) { (void)ptr; return 0; }
