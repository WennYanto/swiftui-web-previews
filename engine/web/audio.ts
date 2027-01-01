// Plays the samples that Swift makes. Sources/AVFoundation has the other side.

import type { SwiftApp } from "./swift.d.ts";

const PART = 1024; // samples per call: about 0.02 seconds
const AHEAD = 0.09; // seconds of sound that are always ready, so a slow frame makes no gap

/** `app` returns the app's exports. */
export function audioFunctions(app: () => SwiftApp) {
  let context: AudioContext, end = 0;

  function fill() {
    if (context.state !== "running" || document.hidden) return;
    if (end < context.currentTime) end = context.currentTime + 0.02;
    while (end < context.currentTime + AHEAD) {
      const samples = new Float32Array(app().memory.buffer, app().swiftweb_audio(PART), PART);
      const buffer = context.createBuffer(1, PART, context.sampleRate);
      buffer.copyToChannel(samples.slice(), 0);
      const source = new AudioBufferSourceNode(context, { buffer });
      source.connect(context.destination);
      source.start(end);
      end += buffer.duration;
    }
  }

  return {
    audio_start(sampleRate: number) {
      if (context) return;
      context = new AudioContext({ sampleRate });
      setInterval(fill, 20);
      // Browsers allow sound only after a tap or a key.
      const wake = () => context.state === "suspended" && context.resume();
      wake();
      for (const type of ["pointerup", "keydown"]) addEventListener(type, wake, true);
    },
  };
}
