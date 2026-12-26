# Stage 1 audit

Full review covers leaf-manager.el, leaf-manager-tests.el, Cask, Makefile and git-hooks/pre-commit. Findings are pending independent verification. No unconditional passes or fixed sleeps found. Both time-subtract calls set file timestamps without waiting. The older leaf-convert fallback has a targeted compatibility test.

## 1. Bug in leaf-manager.el lines 486-494

An external change with the original mtime is overwritten. In a temporary init containing (setq a 1), open (leaf-manager nil), replace the file with (setq a 2), restore leaf-manager--edit-file-time with set-file-times and accept commit. Reload returns ((setq a 1)). The second read validates syntax but discards the result. Compare disk contents with the opening snapshot before saving.

## 2. Unused helper in leaf-manager-tests.el lines 32-46

cort-deftest-with-equal occurs only in its definition and docstring. All Cort cases use cort-deftest directly.

## 3. Dead comment in leaf-manager-tests.el lines 429

The commented provide for leaf-manager-test has no consumer. The Makefile loads the plural filename directly.

## 4. Redundant wrapper in leaf-manager.el lines 235-247

Only --hash-keys calls --hash-map, always projecting the key. Check nil handling and key order before considering hash-table-keys.

## 5. Duplicate logic in leaf-manager.el lines 560-561

Two opposite filters look up every selected package twice for the header. A single partition must preserve selection order in both lists.

## 6. Duplicate logic in leaf-manager-tests.el lines 133-171

Both stale edit cases repeat the external write, timestamp adjustment, confirmation and result checks. Keep both paths because the symlink case distinguishes target and link metadata.

## 7. Repetitive comment in leaf-manager-tests.el lines 149

The link binding comment restates the target and link setup immediately below it.

## 8. Duplicate logic in leaf-manager.el lines 295-313, 600-601

The caller and --read-form both compute the same starting line before reading. Only failures need that number. See 10wh.md.
