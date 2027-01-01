// The types on the border between the page and Swift. They exist only for the checker: no JavaScript comes out of this file.

/** What the app's WebAssembly offers to the page: each function marked `@_expose` in engine/Sources. */
export interface SwiftApp {
  memory: WebAssembly.Memory;
  _initialize(): void;
  __main_argc_argv?(count: number, values: number): number;
  main?(count: number, values: number): number;
  swiftweb_render(): void;
  swiftweb_run_tasks(): void;
  swiftweb_tap(action: number): void;
  swiftweb_touch(view: number, phase: number, x: number, y: number): void;
  swiftweb_resize(width: number, height: number, top: number, bottom: number, side: number, isDark: number): void;
  swiftweb_active(isActive: number): void;
  swiftweb_frame(seconds: number): void;
  /** Returns where in memory the samples are. */
  swiftweb_audio(count: number): number;
}

export type Kind = "box" | "text" | "path" | "scroll";

/** One box, as DrawingBoard.swift sends it. Everything arrives as text. */
export type BoxFields = [
  id: string, parentIndex: string, kind: Kind, x: string, y: string, width: string, height: string,
  css: string, content: string, action: string, attributes: string,
];

/** What each key on a keyboard does. See keys.ts. */
export type KeySettings = Record<string, { press?: string; turn?: string; degrees?: number }>;
