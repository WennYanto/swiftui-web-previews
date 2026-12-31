// The functions that web/index.js provides. Text is UTF-8, passed as a pointer and a length.
#pragma once
#include <stdint.h>

#define HOST(name) __attribute__((import_module("swiftweb"), import_name(name)))

/// Measures text in a CSS font. `result` receives the width and the number of lines.
HOST("measure_text") void host_measure_text(const uint8_t *text, int32_t length, const uint8_t *css, int32_t css_length,
                                            double max_width, double *result);
/// Shows a new screen. DrawingBoard.swift describes the format.
HOST("commit") void host_commit(const uint8_t *screen, int32_t length);
/// Says how many seconds the next `commit` may take to move things.
HOST("animate") void host_animate(double seconds);
/// Asks for a call to `swiftweb_render` before the next frame.
HOST("schedule") void host_schedule(void);
/// Asks for a call to `swiftweb_run_tasks` after this many milliseconds.
HOST("wake") void host_wake(double milliseconds);
/// Copies the translation of a key into `buffer` and returns its length, or -1 when there is none.
HOST("translate") int32_t host_translate(const uint8_t *key, int32_t length, uint8_t *buffer, int32_t capacity);
/// Writes a line to the browser's console.
HOST("log") void host_log(const uint8_t *text, int32_t length);

// MARK: - 3D scenes (web/scene.js)

/// Keeps a mesh: 8 numbers per corner (place, direction, image place), and 3 corner numbers per triangle.
HOST("scene_mesh") void host_scene_mesh(int32_t id, const float *corners, int32_t corner_count, const uint32_t *triangles, int32_t index_count);
/// Keeps an image, described by the drawing commands in Drawing.swift.
HOST("scene_image") void host_scene_image(int32_t id, const uint8_t *drawing, int32_t length);
/// Draws one scene. Scene.swift describes the numbers.
HOST("scene_draw") void host_scene_draw(int32_t scene, const float *numbers, int32_t count);

// MARK: - Sound (web/audio.js)

/// Starts asking `swiftweb_audio` for samples, this many per second.
HOST("audio_start") void host_audio_start(double sample_rate);
