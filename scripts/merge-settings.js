// Layer a host's settings over the common settings of the user layer (`uskn-harness install --host`).
//   node merge-settings.js BASE OVERLAY LABEL   print BASE with OVERLAY layered over it, as JSON
// Objects merge key by key and arrays add the overlay's elements they lack, as Claude Code merges settings files.
// The overlay only adds: a value BASE sets cannot change, and an overlay that grants writes outside the working
// folders (INV-08) is refused. LABEL names the overlay in the messages.
"use strict";
const fs = require("fs");

const [basePath, overlayPath, label] = process.argv.slice(2);
if (!basePath || !overlayPath || !label) {
  console.error("usage: node merge-settings.js BASE OVERLAY LABEL");
  process.exit(2);
}

// canon: a JSON text of v with object keys sorted, so equal values have equal texts.
function canon(v) {
  if (Array.isArray(v)) return "[" + v.map(canon).join(",") + "]";
  if (v !== null && typeof v === "object") {
    return "{" + Object.keys(v).sort().map((k) => JSON.stringify(k) + ":" + canon(v[k])).join(",") + "}";
  }
  return JSON.stringify(v);
}

const isObject = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const problems = [];

function read(path) {
  try {
    return JSON.parse(fs.readFileSync(path, "utf8"));
  } catch (e) {
    console.error(`${path}: ${e.message}`);
    process.exit(1);
  }
}

// Grants of writes outside the working folders, which no settings the harness ships may hold (INV-08).
function checkGrants(overlay) {
  const sandbox = isObject(overlay.sandbox) ? overlay.sandbox : {};
  const fsys = isObject(sandbox.filesystem) ? sandbox.filesystem : {};
  const perms = isObject(overlay.permissions) ? overlay.permissions : {};
  if ("allowWrite" in fsys) problems.push("sandbox.filesystem.allowWrite grants writes outside the working folders");
  if ("disabled" in fsys) problems.push("sandbox.filesystem.disabled lifts the sandbox's limit on writes");
  if ("additionalDirectories" in perms) problems.push("permissions.additionalDirectories adds lasting working folders");
  for (const rule of Array.isArray(perms.allow) ? perms.allow : []) {
    if (typeof rule === "string" && /^(Edit|Write|NotebookEdit)(\(|$)/.test(rule)) {
      problems.push(`permissions.allow ${JSON.stringify(rule)} grants an editing tool`);
    }
  }
}

function merge(base, overlay, path) {
  if (isObject(base) && isObject(overlay)) {
    const out = { ...base };
    for (const k of Object.keys(overlay)) {
      out[k] = k in base ? merge(base[k], overlay[k], [...path, k]) : overlay[k];
    }
    return out;
  }
  if (Array.isArray(base) && Array.isArray(overlay)) {
    const have = new Set(base.map(canon));
    const out = [...base];
    for (const v of overlay) {
      if (!have.has(canon(v))) {
        have.add(canon(v));
        out.push(v);
      }
    }
    return out;
  }
  if (canon(base) !== canon(overlay)) {
    problems.push(`${path.join(".")} changes a value of the common settings (${JSON.stringify(base)})`);
  }
  return base;
}

const base = read(basePath);
const overlay = read(overlayPath);
if (!isObject(overlay)) {
  console.error(`${label}: not a JSON object`);
  process.exit(1);
}
checkGrants(overlay);
const merged = merge(base, overlay, []);
if (problems.length) {
  for (const p of problems) console.error(`${label}: ${p}`);
  process.exit(1);
}
process.stdout.write(JSON.stringify(merged, null, 2) + "\n");
