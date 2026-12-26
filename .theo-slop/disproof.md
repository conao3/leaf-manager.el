# Stage 2 independent disproof

Reviewed `d2e7cfbe243ab93805ed73e0fc1fcc5957d0262a`.

Static review via GitHub after Cloud provisioning failed. Timings were recalculated from Stage 1 samples. Emacs tests and benchmarks were not rerun.

**4 survived, 4 disproved, 0 vetoed.**

Preserve all symbols, signatures, settings, mode hook, feature and key bindings in api-surface.before.txt. No victim sleeps found. Tests at 138 and 161 adjust timestamps without waiting. Keep both. CI cancellation depends on overlap, caching lacks measurements and a timeout saves no normal runtime. No workflow or actions.lock change.

## 1. survived (leaf-manager.el 486-494)

Equal timestamps allow data loss. Opening (setq a 1) stores the parsed table and time at 550-552 and 573-574. Replace it with valid (setq a 2) and restore that time. On confirmation, 632-636 merges edits into a copy of the original table. The time check passes, 492 discards the fresh table, and 453-473 only checks the rendered copy against itself as parsed. The write restores a 1. Both stale tests change mtime, so neither catches this violation of the README guidance. Compare the active edit's opening file contents before replacement. Test same-time changes with the external file and edit buffer preserved. Retain the existing time guard and standalone force behavior.

## 2. survived (leaf-manager-tests.el 32-46)

The only mentions of cort-deftest-with-equal are its definition and its own example. All 17 Cort declarations use cort-deftest directly. The two ERT tests do not invoke it. Cask packages leaf-manager.el alone. This unused test macro is outside the package API. Keep the live fixture macro.

## 3. survived (leaf-manager-tests.el 429)

The commented singular provide is inert. Make loads leaf-manager-tests.el by filename and runs both frameworks. Cask and the tests use the production feature leaf-manager. Delete only the stale commented form, preserving the real provide and file footer.

## 4. disproved (leaf-manager.el 235-247)

The mapper is live. Its sole projection guards non-tables and pushes keys in reverse traversal order. Rendering sorts keys, but completion at 511 consumes them without that sort and validation at 463-472 can expose the first mismatch. A direct replacement has no demonstrated compatibility or performance benefit.

## 5. disproved (leaf-manager.el 560-561)

The two filters supply distinct ordered lists to the configurable %p and %P fields at 398-400. The deduplicated selection also drives %a and form creation. A partition would have to preserve all three orders. No measured edit-opening gain justifies changing the code.

## 6. disproved (leaf-manager-tests.el 133-171)

The regular case writes the managed path. The symlink case rebinds it, writes the target, and separately cleans up the link. This tests file-truename at 254 and can catch reading link metadata instead. Extracting shared assertions would save no test executions or waits. Retain both cases.

## 7. disproved (leaf-manager-tests.el 149)

The comment explains which path the editor manages and which the external writer uses across a dynamic rebinding. It clarifies the regression being tested. Removing it alone is low-value churn.

## 8. survived (leaf-manager.el 295-313, 600-601)

Both 312 and 297 count lines at the same point before read advances it. Only the error handlers at 302 and 334 need those lines. Recomputing from all ten 10wh.md pairs gives a minimum ratio of 66.385x, geometric mean of 103.986x and lower 95% paired t endpoint of 85.742x on log ratios after exponentiation. This clears 1.5x for 20,000 top-level forms only. Limit deferral to the measured parser and reader bindings. Save the original point and preserve the starting column, malformed-input line 3 column 3, semantic error locations and template reader behavior. The single edit read at 600 has no separate speed evidence. Keep the trailing-text check at 605 at its later position.
