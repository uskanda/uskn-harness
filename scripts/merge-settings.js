// Layer a host's settings over the common settings of the user layer (`uskn-harness install`).
//   node merge-settings.js BASE OVERLAY LABEL   print BASE with OVERLAY layered over it, as JSON
// Objects merge key by key, arrays add the overlay's elements they lack, and the overlay's other values replace
// BASE's, as Claude Code layers settings files. A host's settings are the owner's for that machine, so they may
// loosen the common ones (INV-08); an array only grows, so every deny rule of BASE stays (INV-09). LABEL names
// the overlay in the messages.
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

function read(path, name) {
  try {
    return JSON.parse(fs.readFileSync(path, "utf8"));
  } catch (e) {
    console.error(`${name}: ${e.message}`);
    process.exit(1);
  }
}

function merge(base, overlay) {
  if (isObject(base) && isObject(overlay)) {
    const out = { ...base };
    for (const k of Object.keys(overlay)) out[k] = k in base ? merge(base[k], overlay[k]) : overlay[k];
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
  return overlay;
}

const base = read(basePath, basePath);
const overlay = read(overlayPath, label);
if (!isObject(overlay)) {
  console.error(`${label}: not a JSON object`);
  process.exit(1);
}
process.stdout.write(JSON.stringify(merge(base, overlay), null, 2) + "\n");
