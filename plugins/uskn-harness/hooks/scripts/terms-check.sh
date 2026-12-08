#!/usr/bin/env bash
# terms-check.sh: the sensor for the terminology guard (openspec: terminology-guard). Two checks over prose:
#   names   every `backticked` name must exist as a path, a path element, or text in a tracked file
#   terms   every katakana word and 「quoted」 term must be in openspec/glossary.yml or the common-word list
#
#   terms-check.sh <file.md> ...        CLI: print findings, exit 1 when there are any (make verify)
#   (stdin JSON)                        PostToolUse hook on a .md file: findings as additionalContext
#
# Contract: exit 0 in hook mode whatever happens; silent when there is nothing to report; skipped entirely
# when USKN_SKIP_TERMS=1. Code fences, code spans, links and English documents are out of scope.
# Each file is checked against the repository it belongs to: the git root of its directory (symlinks resolved)
# gives the glossary, the known names, and the tracked files, whatever cwd or CLAUDE_PROJECT_DIR say. A file outside
# every repository, or one that the root's .textlintignore matches, is not checked.
# CLI mode never hides a failure of the check itself: a python error exits 2, and a missing python3 exits 1 under
# VERIFY_STRICT=1 (0 with a note otherwise). Tracked files that hold NUL bytes are left out of the name corpus.
set -u
# shellcheck source=lib/common.sh
. "$(dirname "$0")/lib/common.sh"

# Hook mode (no arguments) reads the whole input before any early exit, so the writer never meets a closed pipe.
INPUT=""
[ $# -gt 0 ] || INPUT="$(cat 2>/dev/null || true)"
[ "${USKN_SKIP_TERMS:-0}" = 1 ] && exit 0

MODE=cli
FILES=()
if [ $# -gt 0 ]; then FILES=("$@")
else
  [ -n "$INPUT" ] || exit 0
  [ -z "$(json_field "$INPUT" '.agent_type' agent_type)" ] || exit 0
  MODE=hook
  F="$(json_field "$INPUT" '.tool_input.file_path' file_path)"; [ -n "$F" ] || exit 0
  case "$F" in *.md) ;; *) exit 0 ;; esac   # the same filter as the if in hooks.json, for versions without it
  CWD="$(json_field "$INPUT" '.cwd' cwd)"
  case "$F" in /*) ;; *) F="${CWD:-$PWD}/$F" ;; esac
  FILES=("$(realpath_m "$F")")
fi

COMMON="${USKN_COMMON_WORDS:-$(harness_dir)/skills/ja-writing/common-words.txt}"

# The whole check is one awk-free python pass: the text work (fences, spans, katakana runs) is beyond
# what bash and jq do well, and python3 is already a dependency of the harness helpers.
if ! have python3; then
  [ "$MODE" = cli ] || exit 0
  if [ "${VERIFY_STRICT:-0}" = 1 ]; then echo "terms-check: python3 not found -- VERIFY_STRICT=1: this check is required" >&2; exit 1; fi
  echo "terms-check: python3 not found; skipped" >&2; exit 0
fi

# A hook in a confined environment runs git on the repository under the rules (lib/confined.sb): .git/config can
# name programs. Without the rules it checks nothing. The CLI is run by make verify, already inside them.
# The git that finds the root may write only in the file's directory; the checks after it, in the root it found.
RUN_PREFIX=()
if [ "$MODE" = hook ]; then
  D="$(dirname "${FILES[0]}")"
  run_prefix "$D" || exit 0
  T="$(confined_run "$D" git -C "$D" rev-parse --show-toplevel 2>/dev/null || true)"
  run_prefix "${T:-$D}" || exit 0
fi

ERR="$(mktemp "${TMPDIR:-/tmp}/terms-check.XXXXXX")" || exit 0
trap 'rm -f "$ERR"' EXIT
OUT="$(python3 - "$COMMON" ${RUN_PREFIX[@]+"${RUN_PREFIX[@]}"} -- "${FILES[@]}" <<'PY' 2>"$ERR"
import os, re, subprocess, sys

args = sys.argv[1:]
common_path = args[0]
sep = args.index("--", 1)
prefix, files = args[1:sep], args[sep + 1:]
if not files:
    sys.exit(0)

def read(p):
    """The file as text. Binary files (NUL bytes) read as empty; bytes that are not UTF-8 are replaced."""
    try:
        with open(p, "rb") as fh:
            data = fh.read()
    except OSError:
        return ""
    if b"\0" in data:
        return ""
    return data.decode("utf-8", errors="replace")

def git_root(f):
    """The resolved git top level of the file's directory, or None outside every repository."""
    d = os.path.dirname(os.path.realpath(f))
    while d and not os.path.isdir(d):
        d = os.path.dirname(d)
    try:
        r = subprocess.run([*prefix, "git", "-C", d, "rev-parse", "--show-toplevel"], capture_output=True, text=True,
                           timeout=20)
    except Exception:
        return None
    top = r.stdout.strip()
    return os.path.realpath(top) if r.returncode == 0 and top else None

def glob_re(pat):
    """A .textlintignore line as textlint reads it: a glob over the path from the root; ** spans directories."""
    out, i = "", 0
    while i < len(pat):
        if pat.startswith("**/", i):
            out += "(?:.*/)?"; i += 3
        elif pat.startswith("**", i):
            out += ".*"; i += 2
        elif pat[i] == "*":
            out += "[^/]*"; i += 1
        elif pat[i] == "?":
            out += "[^/]"; i += 1
        else:
            out += re.escape(pat[i]); i += 1
    return re.compile(out + r"\Z")

def ignored(root, rel):
    for ln in read(os.path.join(root, ".textlintignore")).splitlines():
        ln = ln.strip()
        if not ln or ln.startswith("#") or ln.startswith("!") or ln.endswith("/"):
            continue      # a line that ends in / names a directory, and matches no file
        if glob_re(ln.lstrip("/")).match(rel):
            return True
    return False

common = {ln.strip() for ln in read(common_path).splitlines() if ln.strip() and not ln.startswith("#")}

def load(root):
    """What the repository at root counts as existing names and known terms."""
    def git(*a):
        try:
            return subprocess.run([*prefix, "git", "-C", root, *a], capture_output=True, text=True,
                                  timeout=20).stdout.split()
        except Exception:
            return []

    def real_entry(rel):
        # a regular file or a directory; the Claude Code sandbox lays /dev/null over some names (.mcp.json, .bashrc)
        full = os.path.join(root, rel)
        return os.path.isfile(full) or os.path.isdir(full)

    # untracked files count too: a document may name a file added in the same change
    tracked = git("ls-files") + [p for p in git("ls-files", "--others", "--exclude-standard") if real_entry(p)]
    paths = set(tracked)
    for p in tracked:
        paths.add(os.path.basename(p))
        paths.update(p.split("/"))
    corpus = []
    for p in tracked:
        if p.endswith((".md", ".markdown")):
            continue
        if "/tests/" in p or p.endswith((".bats", ".test.ts", ".test.js", "_test.py")):
            continue     # a fixture names things that deliberately do not exist
        corpus.append(read(os.path.join(root, p)))
    allow = {ln.strip() for ln in read(os.path.join(root, "openspec", "known-names.txt")).splitlines()
             if ln.strip() and not ln.startswith("#")}
    canonical, alias_of = set(), {}
    gl = read(os.path.join(root, "openspec", "glossary.yml"))
    if gl:
        term = None
        for line in gl.splitlines():
            m = re.match(r'\s*-\s+term:\s*"?([^"\n]+)"?\s*$', line)
            if m:
                term = m.group(1).strip()
                canonical.add(term)
                continue
            m = re.match(r'\s*aliases:\s*\[(.*)\]\s*$', line)
            if m and term:
                for a in re.findall(r'"([^"]+)"', m.group(1)):
                    alias_of[a] = term
    return dict(paths=paths, corpus="\n".join(corpus), allow=allow, canonical=canonical, alias_of=alias_of,
                known_terms=canonical | common | set(alias_of), gl=gl, top={p.split("/")[0] for p in tracked},
                real_entry=real_entry)

def prose(text):
    text = re.sub(r"^```.*?^```", "", text, flags=re.S | re.M)   # fenced code
    text = re.sub(r"^(?:    |\t).*$", "", text, flags=re.M)      # indented code
    return text

NAME_SPAN = re.compile(r"`([^`\n]+)`")
KATAKANA = re.compile(r"[ァ-ヶー]{3,}")
QUOTED = re.compile(r"「([^」\n]{2,20})」")

def is_name_like(tok, ctx):
    """A name this repository is responsible for. Anything that names another system is out of scope:
    the check cannot tell a real foreign name from an invented one, and guessing would drown the signal."""
    if re.search(r"[^\x00-\x7F]", tok):      # holds non-ASCII: it is prose, not a name
        return False
    if len(tok) < 2 or len(tok) > 60:
        return False
    if any(c in tok for c in " =<>…*@$"):     # prose, placeholders, globs, addresses, shell variables
        return False
    if tok.startswith(("-", "/")) or tok.endswith(":"):   # flags and slash commands
        return False
    if re.fullmatch(r"v(?:\d{2}|YY)\.(?:\d{2}|MM)\.[\dX]+", tok):   # version examples
        return False
    if "/" in tok:                            # a path: ours only when it starts at a top-level entry
        return tok.lstrip("~/").split("/")[0] in ctx["top"]
    if re.fullmatch(r"[\d.]+", tok):          # section and version numbers
        return False
    return "." in tok.lstrip(".")             # a bare word is not a name; a filename is

def name_exists(tok, ctx):
    if tok in ctx["allow"] or tok in ctx["paths"] or tok in ctx["canonical"]:
        return True
    bare = tok.strip("~/.")
    if bare in ctx["paths"] or bare.split("/")[0] in ctx["paths"]:
        return True
    # a file or directory that exists in the working tree counts even when git does not track it yet
    for cand in (tok, bare):
        if cand and not cand.startswith("/") and ctx["real_entry"](cand):
            return True
    if tok in ctx["corpus"] or bare in ctx["corpus"]:
        return True
    return False

def japanese(text):
    kana = len(re.findall(r"[぀-ゟ゠-ヿ]", text))
    return len(text) > 0 and kana * 100 // max(len(text), 1) >= 3

findings = []
repos = {}
for f in files:
    raw = read(f)
    if not raw:
        continue
    root = git_root(f)
    if root is None:
        continue                               # outside every repository: nothing to check it against
    rel = os.path.relpath(os.path.realpath(f), root)
    if ignored(root, rel):
        continue
    if root not in repos:
        repos[root] = load(root)
    ctx = repos[root]
    alias_of, known_terms = ctx["alias_of"], ctx["known_terms"]
    body = prose(raw)
    for tok in dict.fromkeys(NAME_SPAN.findall(body)):
        if is_name_like(tok, ctx) and not name_exists(tok, ctx):
            findings.append(f"{rel}: 実在しない名前 `{tok}`。"
                            f"実物の名前に直すか、仮名なら <> で囲むか、openspec/known-names.txt に足す")
    if not japanese(body):
        continue
    if not ctx["gl"]:
        continue
    text = re.sub(r"`[^`\n]*`", "", body)
    text = re.sub(r"\[([^\]]*)\]\([^)\s]*\)", r"\1", text)
    # aliases that hold kanji never appear as a katakana run, so look for them directly
    for a, canon in alias_of.items():
        if re.fullmatch(r"[ァ-ヶー]+", a):
            continue
        if a in text:
            findings.append(f"{rel}: 用語集は「{canon}」。「{a}」は避ける別名")
    for w in dict.fromkeys(KATAKANA.findall(text)) :
        if w in alias_of:
            findings.append(f"{rel}: 用語集は「{alias_of[w]}」。「{w}」は避ける別名")
        elif w not in known_terms:
            findings.append(f"{rel}: 用語集にも一般語リストにも無い語「{w}」。"
                            f"用語集に定義を足すか、既存の語に言い換える")
    for w in dict.fromkeys(QUOTED.findall(text)):
        if re.search(r"[ぁ-ゟ]", w) or len(w) < 4:   # ordinary Japanese phrases, not terms
            continue
        if not re.search(r"[^\x00-\x7F]", w):      # an English phrase in quotes is not a Japanese term
            continue
        if any(c in w for c in " /、。"):            # a phrase or a list, not a term
            continue
        if w in ctx["paths"] or w in ctx["allow"]:  # a file or a name that is already known
            continue
        if w in alias_of:
            findings.append(f"{rel}: 用語集は「{alias_of[w]}」。「{w}」は避ける別名")
        elif w not in known_terms:
            findings.append(f"{rel}: 用語集に無い語「{w}」。用語集に定義を足すか、既存の語に言い換える")

for line in dict.fromkeys(findings):
    print(line)
PY
)"; RC=$?
if [ "$RC" -ne 0 ]; then
  [ "$MODE" = cli ] || exit 0
  echo "terms-check: the check itself failed (python exit $RC):" >&2; cat "$ERR" >&2; exit 2
fi

[ -n "$OUT" ] || exit 0
N="$(printf '%s\n' "$OUT" | grep -c .)"

if [ "$MODE" = cli ]; then printf '%s\n' "$OUT" >&2; exit 1; fi

MAX=20
CAP=""; [ "$N" -gt "$MAX" ] && CAP=" (showing the first $MAX)"
MSG="uskn-harness terms: $N problem(s)$CAP. Names must exist; terms must be in openspec/glossary.yml. The rules are in the ja-writing skill.
$(printf '%s\n' "$OUT" | head -n "$MAX")"
if have jq; then jq -c -n --arg m "$MSG" '{hookSpecificOutput:{hookEventName:"PostToolUse", additionalContext:$m}}'
else printf '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"%s"}}\n' "$(printf '%s' "$MSG" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk '{printf "%s\\n", $0}')"; fi
exit 0
