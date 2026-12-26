# CI execution time

One conditional win in .github/workflows/test.yml is PR-scoped cancellation. Group by workflow and PR number with a unique run ID fallback for other events. Cancel superseded PR runs only. For a stale run with all six matrix jobs about to start tests, the local median implies 6 x 0.469387694 = 2.816326164 runner-seconds of avoidable suite execution at VM speed. A single remaining test step represents 0.469387694 seconds. With no overlap the saving is zero. These estimates exclude queue time, setup, Cask, compilation, lint and cancellation overhead. Hosted timings and overlap rates are unknown.

There is no explicit job timeout. A timeout bounds stalled jobs and saves zero seconds on normal runs. Each fresh job installs Cask dependencies without an explicit project cache. Cache keys would need the Emacs build, platform, Cask and package metadata, with a refresh policy for unpinned dependencies. No measured cache win.

The six Emacs versions exercise distinct targets. Only 31.1 runs lint. Make reuses the existing .cask and .elc targets for test after lint. No Nix, Cargo, forced single-job flag or explicit CI tool compilation appears. All four action references use release tags. Workflow and actions.lock remain unchanged.
