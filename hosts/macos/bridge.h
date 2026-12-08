#pragma once
#include <stdint.h>

void moonbit_init(void);

// MoonBit runtime: strings are refcounted objects with an 8-byte header
// (rc + meta) before the UTF-16 data; meta holds the length in units.
// Never pass a raw UTF-16 buffer where a MoonBit string is expected.
typedef uint16_t *moonbit_string_t;
moonbit_string_t moonbit_make_string_raw(int32_t size);
void moonbit_incref(void *obj);
void moonbit_decref(void *obj);

// The entry's FFI surface. Frames are JSON display lists pulled when
// dirty; events return nothing. The returned frame pointer is a
// MoonBit string: copy it out and decref it immediately, do not retain.
void deng_setup(void);
const uint16_t *deng_frame(double width, double height);
const uint16_t *deng_ops(void);
int32_t deng_dirty(void);
void deng_tap(double x, double y);
int32_t deng_pointer_move(double x, double y);
void deng_wheel(double x, double y, double delta_y);
void deng_wheel_xy(double x, double y, double delta_x, double delta_y);
void deng_input(const uint16_t *text);
void deng_submit(void);
void deng_key(const uint16_t *name);
void deng_input_focused(void);
void deng_ui_event(int32_t handler, const uint16_t *payload);
void deng_host_event(const uint16_t *payload);
void deng_semantic_key(const uint16_t *name);
void deng_semantic_input_focused(void);
void deng_draw_ack(int64_t seq);
void deng_output_ack(int64_t seq, int32_t stage);
void deng_geometry_flush(int64_t output_seq, int64_t revision);
const uint16_t *deng_debug_command(const uint16_t *line);
void deng_platform_info(const uint16_t *json);
void deng_tick(void);
int32_t deng_tick_interval_ms(void);
const uint16_t *deng_audio_intent(void);
void deng_audio_position(double position);
