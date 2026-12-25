// Changes between two JSON settings files, and applying chosen changes to a third (`uskn-harness capture`).
//   node capture-settings.js diff BASE LOCAL   print one change per line: `<shown>\t<change as JSON>`
//   node capture-settings.js pending TARGET    read such lines on stdin, print those that would change TARGET
//   node capture-settings.js apply TARGET      read such lines on stdin, print TARGET with them applied
//   node capture-settings.js without BASE LOCAL MASK...
//                                              print LOCAL without what each MASK alone accounts for: a value LOCAL
//                                              shares with MASK that BASE lacks. Where MASK replaced a value of
//                                              BASE, BASE's value comes back.
// Objects are compared key by key. Arrays are compared as sets of elements, so a rule added or removed in a list
// is one change; an element that is itself an object or array is one value. A change already true of TARGET is
// left out of the result without notice.
"use strict";
const fs = require("fs");

// canon: a JSON text of v with object keys sorted, so equal values have equal texts.
function canon(v) {
  if (Array.isArray(v)) return "[" + v.map(canon).join(",") + "]";
  if (v !== null && typeof v === "object") {
    return "{" + Object.keys(v).sort().map((k) => JSON.stringify(k) + ":" + canon(v[k])).join(",") + "}";
  }
  return JSON.stringify(v);
}

const isObject = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const show = (path) => path.join(".");

function diff(base, local, path, out) {
  if (isObject(base) && isObject(local)) {
    for (const k of Object.keys(base)) {
      if (!(k in local)) out.push({ op: "delete", path: [...path, k], old: base[k] });
    }
    for (const k of Object.keys(local)) {
      if (!(k in base)) out.push({ op: "set", path: [...path, k], value: local[k] });
      else diff(base[k], local[k], [...path, k], out);
    }
    return out;
  }
  if (Array.isArray(base) && Array.isArray(local)) {
    const b = base.map(canon);
    const l = local.map(canon);
    base.forEach((v, i) => {
      if (!l.includes(b[i])) out.push({ op: "remove-item", path, value: v });
    });
    local.forEach((v, i) => {
      if (!b.includes(l[i])) out.push({ op: "add-item", path, value: v });
    });
    return out;
  }
  if (canon(base) !== canon(local)) out.push({ op: "set", path, value: local, old: base });
  return out;
}

function shown(c) {
  const p = show(c.path);
  switch (c.op) {
    case "add-item": return `+ ${p}[] ${JSON.stringify(c.value)}`;
    case "remove-item": return `- ${p}[] ${JSON.stringify(c.value)}`;
    case "delete": return `- ${p}: ${JSON.stringify(c.old)}`;
    default: return "old" in c
      ? `~ ${p}: ${JSON.stringify(c.old)} -> ${JSON.stringify(c.value)}`
      : `+ ${p}: ${JSON.stringify(c.value)}`;
  }
}

// parent: the object holding the last key of path, made when missing unless only looking.
function parent(root, path, make) {
  let o = root;
  for (const k of path.slice(0, -1)) {
    if (!isObject(o[k])) {
      if (!make) return undefined;
      o[k] = {};
    }
    o = o[k];
  }
  return o;
}

function apply(target, c) {
  const last = c.path[c.path.length - 1];
  if (c.op === "set") {
    parent(target, c.path, true)[last] = c.value;
  } else if (c.op === "delete") {
    const o = parent(target, c.path, false);
    if (o) delete o[last];
  } else {
    const o = parent(target, c.path, c.op === "add-item");
    if (!o) return;
    if (!Array.isArray(o[last])) {
      if (c.op === "remove-item") return;
      o[last] = [];
    }
    const a = o[last];
    const i = a.map(canon).indexOf(canon(c.value));
    if (c.op === "add-item" && i < 0) a.push(c.value);
    if (c.op === "remove-item" && i >= 0) a.splice(i, 1);
  }
}

// without: local without what mask alone accounts for. GONE says nothing is left and base holds nothing there.
const GONE = Symbol("gone");
function without(base, mask, local) {
  if (isObject(mask) && isObject(local)) {
    const out = {};
    for (const k of Object.keys(local)) {
      if (!(k in mask)) {
        out[k] = local[k];
        continue;
      }
      const v = without(isObject(base) && k in base ? base[k] : undefined, mask[k], local[k]);
      if (v !== GONE) out[k] = v;
    }
    return Object.keys(out).length === 0 && base === undefined ? GONE : out;
  }
  if (Array.isArray(mask) && Array.isArray(local)) {
    const m = new Set(mask.map(canon));
    const b = new Set(Array.isArray(base) ? base.map(canon) : []);
    const out = local.filter((v) => !m.has(canon(v)) || b.has(canon(v)));
    return out.length === 0 && base === undefined ? GONE : out;
  }
  if (canon(mask) === canon(local)) return base === undefined ? GONE : base;
  return local;
}

const read = (f) => JSON.parse(fs.readFileSync(f, "utf8"));
const [cmd, a, b, ...masks] = process.argv.slice(2);
if (cmd === "without" && b && masks.length > 0) {
  const base = read(a);
  let local = read(b);
  for (const f of masks) {
    const mask = read(f);
    if (!isObject(base) || !isObject(local) || !isObject(mask)) {
      process.stderr.write("capture-settings.js: without compares JSON objects\n");
      process.exit(1);
    }
    const v = without(base, mask, local);
    local = v === GONE ? {} : v;
  }
  process.stdout.write(JSON.stringify(local, null, 2) + "\n");
} else if (cmd === "diff" && b) {
  for (const c of diff(read(a), read(b), [], [])) process.stdout.write(`${shown(c)}\t${JSON.stringify(c)}\n`);
} else if ((cmd === "apply" || cmd === "pending") && a) {
  const target = read(a);
  const before = canon(target);
  for (const line of fs.readFileSync(0, "utf8").split("\n")) {
    if (line === "") continue;
    const c = JSON.parse(line.slice(line.lastIndexOf("\t") + 1));
    if (cmd === "apply") {
      apply(target, c);
      continue;
    }
    const t = read(a);
    apply(t, c);
    if (canon(t) !== before) process.stdout.write(line + "\n");
  }
  if (cmd === "apply") process.stdout.write(JSON.stringify(target, null, 2) + "\n");
} else {
  process.stderr.write("usage: capture-settings.js diff BASE LOCAL | pending TARGET | apply TARGET | without BASE LOCAL MASK...\n");
  process.exit(2);
}
