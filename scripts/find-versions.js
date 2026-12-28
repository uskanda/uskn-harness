// Find the newest releases for the entries of the version list that the version loop keeps (kinds action, tool,
// user-tool, npm, and user-npm), and move their pins (README「固定する版」). The loop runs this outside its agent,
// whose sandbox reaches no upstream (scripts/loop.sh versions).
//   node find-versions.js seen LIST SEEN TODAY
//       write down in SEEN, as `<day> <owner/repo> <tag> <commit>`, each release tag on GitHub that is new there or
//       points at another commit than before. Exit 1 when an upstream did not answer.
//   node find-versions.js move TREE STALE SEEN TODAY CUTOFF
//       in the working tree TREE, move the entries that STALE names (the first word of each line) to their newest
//       release out since CUTOFF or longer, with their checked date; print one line each, tab-separated:
//         moved NAME OLD NEW DAY    the pin moved; DAY is when the release came out, or was first seen
//         same NAME VERSION         the pinned release is the newest; only the date moved
//         stuck NAME REASON         nothing changed
//       What an upstream said is never in REASON, since the reports are public; it goes to standard error.
// The day of a release is one its author cannot write: the first day the loop saw a GitHub tag at that commit, so a
// tag pointed elsewhere waits again; the day a download was put up; the dates of nodejs.org and of the npm registry.
//   USKN_VERSIONS_GITHUB, USKN_VERSIONS_NODE, USKN_VERSIONS_NPM   other addresses of the upstreams (for tests)
"use strict";
const fs = require("fs");
const os = require("os");
const path = require("path");
const crypto = require("crypto");
const { execFileSync } = require("child_process");

const GITHUB = process.env.USKN_VERSIONS_GITHUB || "https://github.com";
const NODE = process.env.USKN_VERSIONS_NODE || "https://nodejs.org/dist";
const NPM = process.env.USKN_VERSIONS_NPM || "https://registry.npmjs.org";

// Stuck: a reason in the report's own words.
class Stuck extends Error {}

const UNREACHABLE = "上流に接続できなかったか、上流が答えを返さなかった";
const WITHDRAWN = "固定している版が、上流で取り下げられたか、付け替えられた";

// run: what a command prints. An upstream that takes the connection and then says nothing must not hold the loop.
function run(command, args, options) {
  try {
    return execFileSync(command, args, { encoding: "utf8", maxBuffer: 1 << 28, timeout: 120000, stdio: ["ignore", "pipe", "pipe"], ...options });
  } catch (e) {
    process.stderr.write(`find-versions: ${command} ${args.join(" ")}: ${String(e.stderr || e.message).trim()}\n`);
    throw new Stuck(UNREACHABLE);
  }
}

const curl = (...args) => run("curl", ["-fsSL", "--proto-redir", "=https", "--retry", "2", "--connect-timeout", "30", "--max-time", "300", ...args], { timeout: 960000 });
const json = (url) => JSON.parse(curl(url));

// version: the three numbers of a plain release (`1.2.3` or `v1.2.3`), or null for a pre-release or a short tag.
function version(text) {
  const m = /^v?(\d+)\.(\d+)\.(\d+)$/.exec(text);
  return m && m.slice(1).map(Number);
}

function compare(a, b) {
  const x = version(a);
  const y = version(b);
  for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] - y[i];
  return 0;
}

const newestFirst = (a, b) => compare(b, a);

// tags: the release tags of a repository on GitHub, as a map from the tag to its commit.
function tags(repo) {
  const found = new Map();
  // The helper that git starts gives up on its own too, when only git itself is stopped.
  const env = { ...process.env, GIT_TERMINAL_PROMPT: "0", GIT_HTTP_LOW_SPEED_LIMIT: "1000", GIT_HTTP_LOW_SPEED_TIME: "60" };
  for (const line of run("git", ["ls-remote", "--tags", `${GITHUB}/${repo}.git`], { env }).split("\n")) {
    const m = /^([0-9a-f]{40})\trefs\/tags\/(.+?)(\^\{\})?$/.exec(line);
    // An annotated tag has two lines; the one with ^{} is the commit.
    if (m && version(m[2]) && (m[3] || !found.has(m[2]))) found.set(m[2], m[1]);
  }
  return found;
}

const readLines = (file) => (fs.existsSync(file) ? fs.readFileSync(file, "utf8").split("\n").filter(Boolean) : []);

// readSeen: the record of the tags, as a map from `repo tag` to the newest line's day and commit.
function readSeen(file) {
  const seen = new Map();
  for (const line of readLines(file)) {
    const [day, repo, tag, commit] = line.split(" ");
    seen.set(`${repo} ${tag}`, { day, commit });
  }
  return seen;
}

function parse(line) {
  if (/^\s*(#|$)/.test(line)) return null;
  const [kind, name, ref, sum, checked, platform, url] = line.trim().split(/\s+/);
  return { kind, name, ref, sum, checked, platform, url };
}

const format = (e) => [e.kind, e.name, e.ref, e.sum, e.checked, e.platform, e.url].join(" ");

// githubRepo: owner/repo of an entry whose releases are on GitHub, or null.
function githubRepo(e) {
  if (e.kind === "action") return e.name.split("/").slice(0, 2).join("/");
  if (!/tool$/.test(e.kind) || !e.url.startsWith(`${GITHUB}/`)) return null;
  const m = /^([^/]+\/[^/]+)\/releases\/download\//.exec(e.url.slice(GITHUB.length + 1));
  return m && m[1].replace(/\.git$/, "");
}

function recordSeen(list, file, today) {
  const seen = readSeen(file);
  const repos = new Set(readLines(list).map(parse).filter(Boolean).map(githubRepo).filter(Boolean));
  let status = 0;
  for (const repo of repos) {
    try {
      for (const [tag, commit] of tags(repo)) {
        const last = seen.get(`${repo} ${tag}`);
        if (!last || last.commit !== commit) fs.appendFileSync(file, `${today} ${repo} ${tag} ${commit}\n`);
      }
    } catch (e) {
      if (!(e instanceof Stuck)) throw e;
      status = 1;
    }
  }
  return status;
}

// waited: the release tags that the loop has seen at their present commit since the cutoff or longer, newest first.
function waited(repo, now, ctx) {
  const seen = readSeen(ctx.seen);
  return [...now.keys()]
    .filter((tag) => {
      const last = seen.get(`${repo} ${tag}`);
      return last && last.commit === now.get(tag) && last.day <= ctx.cutoff;
    })
    .sort(newestFirst)
    .map((tag) => ({ tag, day: seen.get(`${repo} ${tag}`).day }));
}

function moveAction(entries, ctx) {
  const e = entries[0];
  const repo = githubRepo(e);
  const now = tags(repo);
  const pinned = [...now.keys()].filter((tag) => now.get(tag) === e.ref).sort(newestFirst)[0];
  if (!pinned) throw new Stuck("固定しているコミットを指すリリースのタグが、上流に無い。タグが付け替えられたか、消えた");
  const candidates = waited(repo, now, ctx);
  if (!candidates.length) throw new Stuck("7日より前に見た記録のあるリリースが、まだ無い");
  const next = candidates[0];
  if (compare(next.tag, pinned) <= 0) return { same: pinned };
  const commit = now.get(next.tag);
  const old = `${e.name}@${e.ref}`;
  const dir = path.join(ctx.tree, ".github", "workflows");
  const files = fs.existsSync(dir) ? fs.readdirSync(dir).filter((f) => /\.ya?ml$/.test(f)) : [];
  return {
    old: pinned,
    new: next.tag,
    day: next.day,
    apply() {
      for (const f of files) {
        const file = path.join(dir, f);
        const text = fs.readFileSync(file, "utf8");
        if (text.includes(old)) fs.writeFileSync(file, text.split(old).join(`${e.name}@${commit}`));
      }
      e.ref = commit;
    },
  };
}

// sha256Of: the sha256 of what URL gives.
function sha256Of(url, ctx) {
  const file = path.join(ctx.work, "download");
  curl("-o", file, url);
  const sum = crypto.createHash("sha256").update(fs.readFileSync(file)).digest("hex");
  fs.rmSync(file);
  return sum;
}

// putUp: the day the file of URL was put up, from the server that holds it.
function putUp(url) {
  const all = [...curl("-I", url).matchAll(/^last-modified: *(.+?)\r?$/gim)];
  const time = all.length ? Date.parse(all[all.length - 1][1]) : NaN;
  if (Number.isNaN(time)) throw new Stuck("配布されたファイルの日付を、上流が答えない");
  return new Date(time).toISOString().slice(0, 10);
}

function toolRelease(entries, release, sums) {
  return {
    old: entries[0].ref,
    new: release.version,
    day: release.day,
    apply() {
      entries.forEach((e, i) => {
        e.url = urlFor(e, release.version);
        e.sum = sums[i];
        e.ref = release.version;
      });
    },
  };
}

const urlFor = (e, next) => e.url.split(e.ref).join(next);

function moveGithubTool(entries, ctx) {
  const ref = entries[0].ref;
  const repo = githubRepo(entries[0]);
  const candidates = waited(repo, tags(repo), ctx);
  if (!candidates.length) throw new Stuck("7日より前に見た記録のあるリリースが、まだ無い");
  let failure = null;
  for (const { tag, day } of candidates) {
    if (compare(tag, ref) <= 0) break;
    const next = tag.replace(/^v/, "");
    try {
      const urls = entries.map((e) => urlFor(e, next));
      // Every platform's file is there and has been for the days; one put up again later is not taken.
      if (urls.some((url) => putUp(url) > ctx.cutoff)) continue;
      return toolRelease(entries, { version: next, day }, urls.map((url) => sha256Of(url, ctx)));
    } catch (e) {
      if (!(e instanceof Stuck)) throw e;
      failure = failure || e;
    }
  }
  if (failure) throw failure;
  if (!candidates.some(({ tag }) => compare(tag, ref) === 0)) throw new Stuck(WITHDRAWN);
  return { same: ref };
}

function moveNode(entries, ctx) {
  const ref = entries[0].ref;
  const major = version(ref)[0];
  const releases = json(`${NODE}/index.json`);
  const next = releases
    .filter((r) => version(r.version) && r.date <= ctx.cutoff && (r.lts || version(r.version)[0] === major))
    .sort((a, b) => newestFirst(a.version, b.version))[0];
  if (!next || compare(next.version, ref) <= 0) {
    if (!releases.some((r) => r.version === `v${ref}`)) throw new Stuck(WITHDRAWN);
    return { same: ref };
  }
  const plain = next.version.replace(/^v/, "");
  const listed = curl(`${NODE}/${next.version}/SHASUMS256.txt`).split("\n");
  const sums = entries.map((e) => {
    const url = urlFor(e, plain);
    const sum = sha256Of(url, ctx);
    if (!listed.includes(`${sum}  ${path.posix.basename(url)}`)) throw new Stuck("取ってきたファイルが、配布元のチェックサムと合わない");
    return sum;
  });
  return toolRelease(entries, { version: plain, day: next.date }, sums);
}

// npmRelease: the newest release of a package out before the cutoff, not above `latest` and not deprecated, when it
// is newer than OLD, the one in use; undefined when OLD is the newest.
function npmRelease(name, old, cutoff) {
  const p = json(`${NPM}/${name}`);
  const latest = p["dist-tags"].latest;
  if (!version(latest)) throw new Stuck("npmの最新の版が、ふつうの版の番号でない");
  // `npm --before=<day>` takes what was out when that day began.
  const found = Object.keys(p.versions)
    .filter((v) => version(v) && compare(v, latest) <= 0 && !p.versions[v].deprecated && p.time[v].slice(0, 10) < cutoff)
    .sort(newestFirst)[0];
  if (found && compare(found, old) > 0) return { version: found, day: p.time[found].slice(0, 10) };
  if (!p.versions[old] || p.versions[old].deprecated || compare(old, latest) > 0) throw new Stuck(WITHDRAWN);
  return undefined;
}

function moveNpm(entries, ctx) {
  const e = entries[0];
  const dir = path.join(ctx.tree, e.url);
  const manifest = JSON.parse(fs.readFileSync(path.join(dir, "package.json"), "utf8"));
  const main = Object.keys(manifest.dependencies).find((n) => manifest.dependencies[n] === e.ref);
  if (!main) throw new Stuck("package.jsonに、固定している版のパッケージが無い");
  const others = [];
  let day = "";
  for (const name of Object.keys(manifest.dependencies)) {
    const next = npmRelease(name, manifest.dependencies[name], ctx.cutoff);
    if (!next) continue;
    manifest.dependencies[name] = next.version;
    if (name !== main) others.push(`${name} ${next.version}`);
    if (next.day > day) day = next.day;
  }
  if (!day) return { same: e.ref };
  // npm writes the lock file in a scratch folder, without the person's configuration, and runs no package's scripts.
  const work = path.join(ctx.work, "npm");
  fs.mkdirSync(work);
  fs.writeFileSync(path.join(work, "package.json"), JSON.stringify(manifest, null, 2) + "\n");
  fs.copyFileSync(path.join(dir, "package-lock.json"), path.join(work, "package-lock.json"));
  try {
    run("npm", ["install", "--package-lock-only", "--ignore-scripts", "--no-audit", "--no-fund", `--before=${ctx.cutoff}`, "--registry=https://registry.npmjs.org/"], {
      cwd: work,
      timeout: 600000,
      env: { ...process.env, npm_config_userconfig: path.join(ctx.work, "npmrc"), npm_config_cache: path.join(ctx.work, "npm-cache"), npm_config_update_notifier: "false" },
    });
    const lock = fs.readFileSync(path.join(work, "package-lock.json"));
    const files = [["package.json", fs.readFileSync(path.join(work, "package.json"))], ["package-lock.json", lock]];
    const next = manifest.dependencies[main];
    return {
      old: e.ref,
      new: next + (others.length ? `（${others.join("、")}）` : ""),
      day,
      apply() {
        for (const [name, text] of files) fs.writeFileSync(path.join(dir, name), text);
        e.ref = next;
        e.sum = crypto.createHash("sha256").update(lock).digest("hex");
      },
    };
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
}

function find(entries, ctx) {
  const e = entries[0];
  if (e.kind === "action") return moveAction(entries, ctx);
  if (/npm$/.test(e.kind)) return moveNpm(entries, ctx);
  if (e.url.startsWith(`${NODE}/`)) return moveNode(entries, ctx);
  if (githubRepo(e)) return moveGithubTool(entries, ctx);
  throw new Stuck("この配布元の新しい版の調べ方を、スクリプトが知らない");
}

function move(tree, stale, seen, today, cutoff) {
  const list = path.join(tree, "versions.txt");
  const lines = fs.readFileSync(list, "utf8").split("\n");
  const parsed = lines.map(parse);
  const ctx = { tree, seen, cutoff, work: fs.mkdtempSync(path.join(os.tmpdir(), "uskn-find-versions.")) };
  const changed = new Set();
  try {
    for (const name of new Set(readLines(stale).map((line) => line.split(" ")[0]))) {
      // The lines of one tool, one a platform, move together.
      const entries = parsed.filter((e) => e && e.name === name && /^(action|(user-)?(tool|npm))$/.test(e.kind));
      try {
        if (!entries.length) throw new Stuck("この種類の項目を、スクリプトが知らない");
        const found = find(entries, ctx);
        if (found.apply) found.apply();
        for (const e of entries) {
          e.checked = today;
          changed.add(e);
        }
        process.stdout.write((found.same ? ["same", name, found.same] : ["moved", name, found.old, found.new, found.day]).join("\t") + "\n");
      } catch (e) {
        if (!(e instanceof Stuck)) process.stderr.write(`find-versions: ${name}: ${e.stack}\n`);
        process.stdout.write(["stuck", name, e instanceof Stuck ? e.message : "上流の答えを読めなかった"].join("\t") + "\n");
      }
    }
    fs.writeFileSync(list, lines.map((line, i) => (changed.has(parsed[i]) ? format(parsed[i]) : line)).join("\n"));
  } finally {
    fs.rmSync(ctx.work, { recursive: true, force: true });
  }
  return 0;
}

const [command, ...args] = process.argv.slice(2);
if (command === "seen" && args.length === 3) process.exitCode = recordSeen(...args);
else if (command === "move" && args.length === 5) process.exitCode = move(...args);
else {
  process.stderr.write("usage: find-versions.js seen LIST SEEN TODAY | move TREE STALE SEEN TODAY CUTOFF\n");
  process.exitCode = 2;
}
