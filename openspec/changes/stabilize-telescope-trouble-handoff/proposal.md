## Why

Telescope-to-Trouble navigation and Neo-tree focus must not depend on elapsed time to place cursors or finish opening panels. Trouble Enter delays cursor placement by 50 ms, while the Neo-tree focus helper retries after 100 ms and another 200 ms; these delayed actions can target stale UI state.

## Changes

- Complete the Telescope handoff when the intended Trouble view has rendered rather than after a fixed delay.
- Keep the selected file and byte position in the editor while highlighting the matching Trouble row without focusing Trouble.
- Make Trouble Enter navigation place the cursor in the captured destination window without the existing 50 ms delay.
- Ignore completion callbacks from closed or superseded handoffs instead of changing another view or window.
- Preserve transferred result ordering, multi-selection semantics, and ripgrep filtering and replacement setup.
- Replace Neo-tree focus retries used by `lua/mappings/ui-components.lua` with source-specific readiness handling.
- Preserve filesystem reveal and source selection without stealing focus after the user switches windows or tabs.

## Acceptance

- Files, current-buffer search, LSP results, and live grep open the chosen file at its expected line and byte column.
- After Trouble renders, its cursor identifies the chosen result when that result belongs to the transferred subset.
- A delayed first render still completes correctly without sleeps, fixed-delay retries, or polling for readiness.
- Closing or replacing a pending handoff prevents its callback from changing the newer view or attaching stale ripgrep actions.
- Trouble Enter navigation cannot move the cursor in a different window because focus changed.
- Ripgrep highlighting, `f` filtering, and `r` replacement setup still work after the handoff.
- Empty selections and failed file edits do not leave active handoff callbacks.
- Filesystem, document symbols, buffers, and Git status focus correctly without fixed-delay retries or readiness polling.
- Filesystem reveal still highlights an existing file and preserves the existing `reveal_force_cwd` behavior.
- Empty paths and nonexistent files still open the filesystem source without requesting file reveal.
- Rapid source switching, panel closure, or intentional window/tab navigation cancels stale Neo-tree completion work.
- Existing ready Neo-tree sources focus immediately; unrelated render events cannot refocus an old request.

## Out of scope

- Changing picker mappings, Trouble layouts, result formats, or replacement behavior.
- Removing unrelated timers or Trouble's internal throttling and source timeout.
- Updating or patching installed Telescope, Trouble, or Neo-tree dependencies.
