---
name: ui
description: Guidelines for building and changing user interfaces - states, accessibility, layout, and checking the result on a real screen. Use when creating or modifying a screen, component, or style in a web or mobile app.
---

# UI guidelines

## Before you build

- Find the design system or existing components and use them. Add a new component only when none fits, and say so.
- List the states the screen has: loading, empty, error, partial data, success, and long content. Build each one.

## Building

- Layout follows the existing spacing and type scales. Do not invent new sizes or colors; use the tokens.
- Text: say what happens, in the product's voice. Buttons name the action ("Save draft"), not "OK".
- Errors say what went wrong and what the user can do next. Keep the user's input.
- Every action gives feedback within 100 ms: a pressed state, a spinner, or the result.
- Destructive actions ask for confirmation or can be undone.

## Accessibility

- Every interactive element is reachable and usable by keyboard, with a visible focus.
- Images and icon buttons have text alternatives. Form fields have labels.
- Text contrast is at least 4.5:1 (3:1 for large text). Information is not carried by color alone.
- Touch targets are at least 44 by 44 points.
- Respect reduced motion and the system text size.

## Checking

- Run the app and look at each state on a real screen or simulator, in light and dark mode, at a narrow and a wide
  size. Take screenshots and look at them; a passing test does not show layout.
- Run the pinned detector on the screen files you changed, not on the whole tree. `uskn-harness install` puts it in
  the user layer; put the tools folder first on `PATH`, because it starts the `node` installed beside it:
  `PATH="$HOME/.claude/uskn-harness/tools/bin:$PATH" IMPECCABLE_NO_UPDATE_CHECK=1 IMPECCABLE_NO_ENGINE_CONSOLIDATION=1 impeccable detect <files>`.
  Exit `0` means no findings, `1` means it could not check a file, and `2` means findings. Fix each finding, or
  leave it and give the reason in one line in the pull request. Do not install impeccable's skills or hooks.
- When a change is only visual and has no test, commit it with `Test-Exempt: ui-visual: <what changed>` and attach
  the before and after screenshots to the pull request.
