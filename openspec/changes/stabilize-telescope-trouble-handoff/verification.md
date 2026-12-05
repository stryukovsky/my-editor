## Automated checks

Run from the repository root:

```sh
nvim --clean --headless -l openspec/changes/stabilize-telescope-trouble-handoff/regression.lua
UI_HANDOFF_ALL=1 nvim --clean --headless -l openspec/changes/stabilize-telescope-trouble-handoff/integration.lua
nvim --headless -u NONE -i NONE -l tests/simply_buffers.lua
git diff --check
```

All four checks passed.

The deterministic regression uses real Neovim windows and file edits with controlled Trouble completion and Neo-tree source events. It covers delayed render completion, closed and superseded handoffs, once-only ripgrep attachment, four picker result modes, multi-selection ordering, absent/empty selections, failed edits, focus changes during editing, replaced/closed destinations, group folding, and filesystem mapping validation for existing/missing/empty paths.

Neo-tree event checks cover immediate and delayed readiness, unrelated renders, superseding requests, window navigation, tab navigation, closure, and command failure cleanup without timed retries.

The integration check uses installed Trouble and Neo-tree. It verifies actual first-render readiness, editor focus and byte position, ripgrep highlighting and action mappings after rerender, filesystem reveal outside cwd, and initial/repeated focus for all four Neo-tree sources.

An initial cross-source integration failure exposed a document-symbol filesystem-reveal prompt, not a focus timeout. Refreshing symbol state without requesting filesystem reveal removes that prompt; the complete cross-source check now passes.

StyLua checking found existing formatting drift in the two older Trouble modules and formatting differences in the test scripts. These do not affect execution; broad reformatting was not applied. The updated Neo-tree helper is checked separately.

## Remaining manual verification

- Exercise actual Telescope prompts in Normal and Insert mode.
- With an attached LSP, verify document-symbol selection follows the intended editor location after refresh. Headless checks cover symbol-source focus without an attached provider.
- Try slow external LSP responses and intentional navigation while Neo-tree itself is still loading. Repository-owned completion callbacks are guarded; cancellation of dependency-owned source requests was not changed.
- Visually confirm cursorline appearance and ripgrep `f`/`r` interactions in the normal UI.
