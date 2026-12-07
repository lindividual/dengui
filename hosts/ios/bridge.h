#pragma once
#include <stdint.h>

void moonbit_init(void);

typedef uint16_t *moonbit_string_t;
moonbit_string_t moonbit_make_string_raw(int32_t size);
void moonbit_incref(void *obj);
void moonbit_decref(void *obj);

void deng_setup(void);
const uint16_t *deng_frame(double width, double height);
int32_t deng_dirty(void);
void deng_tap(double x, double y);
void deng_wheel(double x, double y, double delta_y);
void deng_input(const uint16_t *text);
void deng_submit(void);
void deng_key(const uint16_t *name);
void deng_input_focused(void);
void deng_tick(void);
int32_t deng_tick_interval_ms(void);
