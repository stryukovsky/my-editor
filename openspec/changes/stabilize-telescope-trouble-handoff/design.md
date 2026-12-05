## Current behavior

`lua/mappings/telescope/trouble_integration.lua` snapshots Telescope items, closes the picker, edits the selected file, and opens Trouble without focus. It already uses `view:wait()` before selecting a renderer row and attaching ripgrep actions.

In the installed Trouble version, `view:wait()` subscribes to `first_render`; it is not a sleep or a timeout. Trouble schedules that completion after rendering its buffer. Keep this readiness signal rather than replacing it with another timer.

`lua/configs/trouble.lua` has a separate shared Enter action. It edits the file and uses `vim.defer_fn(..., 50)` to set the cursor in window `0`. That window is resolved when the callback executes, so an intervening focus change can redirect the cursor.

Trouble also has a source-fetch timeout internally. This proposal does not assume that timeout caused the reported behavior or attempt to remove it.

`lua/mappings/ui-components.lua` delegates filesystem, document symbols, buffers, and Git status focus to `moonshine.nvim/utils/lua/moonshine/utils/focus_neotree.lua`. That helper executes focus immediately, waits 100 ms before optional reveal and another focus command, then waits another 200 ms before retrying if the current buffer is not Neo-tree. The final check does not identify the requested source or tab, and delayed retries can steal focus after intentional navigation.

Neo-tree exposes window-open and `after_render` events. `lua/configs/neotree.lua` already handles `after_render` for Git navigation attachments; preserve that handler.

## Decisions

### Use readiness and operation ownership

Keep the first-render subscription for a newly opened handoff view. Capture the selected location and transferred item snapshot before closing Telescope. Give each pending handoff an identity so a superseding handoff invalidates its predecessor.

Every transfer requests a fresh Trouble view. Reusing a view with an already fulfilled `first_render` would run completion before the new refresh has rendered.

Before a completion callback changes selection or attaches ripgrep actions, verify that its operation remains current and its captured view and window are still valid. A closed or superseded view must not be reopened by completion. Do not retain a callback that retries until a timeout.

The callback must select the matching rendered item without changing editor focus. Preserve the existing filename and position comparison and transferred subset behavior. If the focused Telescope entry is absent from an explicit multi-selection, do not select an unrelated row as if it matched.

Ripgrep attachment remains once per successful handoff. Its later highlighting render must preserve the selected row. This change does not redesign asynchronous replacement range recovery.

### Target editor windows explicitly

Capture the actual destination window for file editing and cursor placement. Verify its identity and displayed buffer before applying any deferred completion. Prefer synchronous cursor placement after successful editing; use a specific lifecycle callback only if focused verification demonstrates a remaining asynchronous dependency.

For the shared Trouble Enter action, remove the fixed 50 ms cursor delay and address the captured destination window directly. Preserve existing terminal protection, group folding, file escaping, and line/byte-column conventions.

### Complete Neo-tree focus through its lifecycle

Keep the existing helper signature and mapping behavior. Replace both delayed retries in `focus_neotree.lua` with the smallest source-specific lifecycle sequence supported by the installed Neo-tree API. Check whether the command already supports focus and reveal together before adding a completion hook. A ready existing source must not wait for a render that may never occur.

The installed command supports `action = "focus"` with filesystem reveal in the same request. Use one command, focus an already acquired matching window immediately, and retain a one-shot `after_render` subscription only when the target window is not ready. This also handles Git status acquiring a reused window without focusing it. Document symbols ignores filesystem reveal paths, so mark its state dirty to refresh symbols for the editor buffer rather than requesting a filesystem reveal that can prompt for a cwd change.

When asynchronous completion is necessary, register before executing the command so immediate events are not missed. Match the request identity, requested source, originating tab, and target state/window rather than checking only `filetype == "neo-tree"`. Complete and clean up once; ignore unrelated renders and avoid recursive command/render loops.

Superseding requests, target closure, command failure, and intentional navigation away invalidate pending work. Distinguish transitions caused by the focus operation itself from later user navigation so opening the panel does not cancel its own reveal. No callback may move the user back to a different tab or reopen a panel they closed.

Preserve filesystem path validation in `focus_filesystem()`, existing `reveal_file` and `reveal_force_cwd` parameters, document-symbol reveal, and non-reveal buffer/Git status focus. Keep existing mappings and unrelated event handlers unchanged.

### Keep compatibility work narrow

Keep orchestration in the existing Telescope mapping integration and any small Trouble extension helper in `lua/integrations/trouble/`. Do not create a general scheduler or monkey-patch Trouble. Continue using `mappings.map` for any repository-owned mappings.

Keep Neo-tree focus ownership in the existing `moonshine.utils.focus_neotree` helper. Add minimal setup wiring only if the lifecycle API requires it; do not build a shared UI scheduler or change Neo-tree source implementations.

## Verification

Use focused headless checks with controlled completion order to prove delayed rendering and superseded callbacks without wall-clock sleeps. Cover a focus change and destination invalidation during navigation. Check the installed Trouble integration as well as stubs so readiness assumptions match its actual first-render behavior.

Manually exercise files, current-buffer search, LSP results, and live grep, including multi-selection and reopening an existing mode. Check editor focus, editor byte position, Trouble cursorline, and selected row after initial rendering and ripgrep highlighting.

For Neo-tree, control event ordering in focused checks: synchronous readiness, delayed rendering, unrelated source events, rapid source replacement, close-before-completion, and intentional window/tab changes. Verify completion cleanup and command failure without sleeps. Manually check all four sources and filesystem reveal with existing, missing, and empty paths; preserve the existing Git navigation render attachment.

## Related work

`openspec/changes/telescope-replacer/` owns ripgrep filtering and replacement behavior. Preserve that behavior; this proposal only stabilizes the handoff and immediate navigation lifecycle.
