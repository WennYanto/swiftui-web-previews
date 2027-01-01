// WASI: the small part of an operating system that Swift's runtime expects.
// Apps get a clock, random numbers and a console, but no files and no network.
type Import = (...values: any[]) => unknown;

const SUCCESS = 0, BAD_FILE = 8, NOT_SUPPORTED = 52;
const decoder = new TextDecoder();

/** `memory` returns the app's WebAssembly memory, which exists only once the app has started. */
export function operatingSystem(memory: () => WebAssembly.Memory): Record<string, Import> {
  const view = () => new DataView(memory().buffer);
  const none = (count: number, size: number) => {
    view().setUint32(count, 0, true);
    view().setUint32(size, 0, true);
    return SUCCESS;
  };
  return {
    args_sizes_get: none,
    args_get: () => SUCCESS,
    environ_sizes_get: none,
    environ_get: () => SUCCESS,
    clock_time_get(clock: number, _precision: bigint, result: number) {
      const milliseconds = clock === 0 ? Date.now() : performance.now();
      view().setBigUint64(result, BigInt(Math.round(milliseconds * 1e6)), true);
      return SUCCESS;
    },
    random_get(at: number, length: number) {
      // The browser gives at most 65,536 bytes at a time.
      for (let done = 0; done < length; done += 65536) {
        crypto.getRandomValues(new Uint8Array(memory().buffer, at + done, Math.min(65536, length - done)));
      }
      return SUCCESS;
    },
    fd_write(file: number, parts: number, count: number, result: number) {
      let text = "", written = 0;
      for (let i = 0; i < count; i++) {
        const length = view().getUint32(parts + i * 8 + 4, true);
        text += decoder.decode(new Uint8Array(memory().buffer, view().getUint32(parts + i * 8, true), length));
        written += length;
      }
      if (text.trim()) (file === 2 ? console.error : console.log)(text.trimEnd());
      view().setUint32(result, written, true);
      return SUCCESS;
    },
    fd_prestat_get: () => BAD_FILE,
    proc_exit(code: number) { throw new Error(`The app ended with code ${code}.`); },
  };
}

/** Adds an answer of "not supported" for every other function the app lists. */
export function supplyMissing(module: WebAssembly.Module, system: Record<string, Import>) {
  for (const { module: from, name } of WebAssembly.Module.imports(module)) {
    if (from === "wasi_snapshot_preview1") system[name] ??= () => NOT_SUPPORTED;
  }
  return system;
}
