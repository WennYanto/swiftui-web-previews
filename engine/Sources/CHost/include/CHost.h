// The functions that web/index.js provides. Text is UTF-8, passed as a pointer and a length.
#pragma once
#include <stdint.h>

#define HOST(name) __attribute__((import_module("swiftweb"), import_name(name)))

/// Measures text in a CSS font. `result` receives the width and the number of lines.
HOST("measure_text") void host_measure_text(const uint8_t *text, int32_t length, const uint8_t *css, int32_t css_length,
                                            double max_width, double *result);
/// Shows a new screen. Canvas.swift describes the format.
HOST("commit") void host_commit(const uint8_t *screen, int32_t length);
/// Asks for a call to `swiftweb_render` before the next frame.
HOST("schedule") void host_schedule(void);
/// Copies a saved value into `buffer` and returns its length, or -1 when there is none.
HOST("load") int32_t host_load(const uint8_t *key, int32_t length, uint8_t *buffer, int32_t capacity);
/// Saves a value. A length of -1 deletes it.
HOST("save") void host_save(const uint8_t *key, int32_t length, const uint8_t *value, int32_t value_length);
/// Writes a line to the browser's console.
HOST("log") void host_log(const uint8_t *text, int32_t length);
