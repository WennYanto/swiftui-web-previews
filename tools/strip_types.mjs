// Turns the TypeScript of engine/web into the JavaScript that browsers run. Node does it alone: it only removes the types.
// Usage: node strip_types.mjs <folder with .ts files> <folder for the .js files>
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";
import { join } from "node:path";

const [from, to] = process.argv.slice(2);
mkdirSync(to, { recursive: true });
for (const name of readdirSync(from)) {
  if (!name.endsWith(".ts") || name.endsWith(".d.ts")) continue;
  const code = stripTypeScriptTypes(readFileSync(join(from, name), "utf8"));
  // The files import each other by name: "./keys.ts" becomes "./keys.js".
  writeFileSync(join(to, name.replace(/\.ts$/, ".js")), code.replace(/(from "\.\/[\w-]+)\.ts"/g, '$1.js"'));
}
