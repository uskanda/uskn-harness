---
name: notify-kana
description: Fix how spoken notifications read an English word by writing its katakana reading into the dotfiles dictionary. Use when the user says a word in a notification sounded wrong or names words to add.
argument-hint: "<word> [reading] ..."
allowed-tools: Bash, Read, Edit
---

# notify-kana: add readings to the spoken-notification dictionary

`claude-notify` passes every message through `claude-notify-kana` before speaking. An English word gets the first
reading that settles it: the dictionary, the letter names for an upper-case word of 2 to 6 letters, then kanalizer's
estimate when it is installed, else the word stays in letters. This skill writes dictionary lines, so the next
notification reads the word the way the user wants.

## Arguments

One or more words, each optionally followed by the reading the user wants (`Kubernetes クバネティス`). With no
arguments, ask which word sounded wrong.

## Steps

### 1. Find the dictionary

```bash
chezmoi source-path ~/.config/claude-notify/kana-dict.tsv
```

- It prints a path: that file in the dotfiles source is the dictionary to edit (managed).
- It fails, or `chezmoi` is missing: edit `~/.config/claude-notify/kana-dict.tsv` directly (unmanaged). Create it,
  and its folder, when it does not exist.

The format is one `word<TAB>reading` per line; `#` starts a comment line. Matching tries the exact spelling first,
then ignores case, so write the word as it usually appears (`GitHub`, `Claude`).

### 2. Decide each reading

Show what the word reads as now:

```bash
claude-notify-kana '<word>'
```

When the user gave a reading, use it. Otherwise choose the katakana a Japanese engineer says aloud for that word
(`Kubernetes` → `クバネティス`, `nginx` → `エンジンエックス`), and state the choice in your report so the user can
correct it. Write the reading in katakana only, no spaces.

### 3. Write the lines

For each word, if a line with the same spelling (ignoring case) exists, replace its reading on that line; otherwise
append a line. Keep the file's other lines and their order untouched. Use the Edit tool, or append with `printf` for
a new word; a TAB must separate word and reading.

### 4. Apply and check

Managed: `chezmoi apply ~/.config/claude-notify/kana-dict.tsv`. Then, for each word, run
`claude-notify-kana '<word>'` and confirm it prints the new reading. Offer `claude-notify '<word>'` so the user can
hear it.

## Report

The words with their old and new readings, the file you edited, and, when managed, that the dotfiles change is not
committed yet: the user commits it in the dotfiles repository.
