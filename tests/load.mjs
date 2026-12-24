// Loads a file of core/ the way QML does: `.import "X.js" as X` gives it the
// other one's functions, and everything at the top level is exported.
import { readFileSync } from "node:fs"

const loaded = new Map()

export function core(name) {
  if (loaded.has(name)) return loaded.get(name)
  const imports = {}
  const source = readFileSync(new URL(`../core/${name}.js`, import.meta.url), "utf8")
    .replace(".pragma library", "")
    .replace(/^\.import "(\w+)\.js" as (\w+)$/gm, (line, file, as) => { imports[as] = core(file); return "" })
  const names = [...source.matchAll(/^(?:function|var) (\w+)/gm)].map(m => m[1])
  const module = new Function(...Object.keys(imports), source + `\nreturn { ${names.join(", ")} }`)(...Object.values(imports))
  loaded.set(name, module)
  return module
}

export const source = path => readFileSync(new URL("../" + path, import.meta.url), "utf8")
