# Explore scrolling CPU benchmark

This harness compares Explore scrolling across independent source worktrees. It
does not require the harness commit to be cherry-picked into the branch under
test: the runner temporarily symlinks one UI-test source into the synchronized
`HackersPubUITests` group and removes that exact symlink on every exit path.

The test opens Explore, warms it for 10 seconds, then uses a ready/start marker
handshake with the host. Only after `sample` is attached to the exact HackersPub
PID does it execute 12 scheduled gestures over 45 seconds. The default gesture
reuses two pre-resolved screen coordinates to limit accessibility snapshots.

## Run

The iPhone 17 Pro Simulator must already be booted and signed in to HackersPub.
Use a new, empty output directory for every repetition:

```sh
PerformanceBenchmarks/run_explore_scroll_benchmark.sh \
  --source-worktree /path/to/hackers-pub-ios-worktree \
  --output /tmp/explore-bench/baseline-1 \
  --label baseline-1
```

To reproduce the noisier original `XCUIApplication.swipeUp()` injection, add
`--gesture swipe-up`. To select another booted device, pass `--device-udid`.

Each run owns isolated DerivedData, Swift-package clones, xcresult, raw sample,
logs, JSON metrics, and a Markdown summary beneath its output directory. The
source worktree is left unchanged. The output directory must initially be empty
to prevent accidental mixing or replacement of measurements.

Compare a baseline followed by optimization runs with:

```sh
PerformanceBenchmarks/compare_metrics.py \
  /tmp/explore-bench/baseline-1/metrics.json \
  /tmp/explore-bench/anchor-1/metrics.json \
  /tmp/explore-bench/row-model-1/metrics.json
```

The comparison normalizes selected non-accessibility stack counts per 1,000
main-thread samples and shows baseline-relative deltas. A negative delta means
less sampled main-thread work. Treat small changes as noise until at least
three interleaved runs per branch show the same direction.

## Reported metrics

- Main-thread active share, with known wait primitives removed.
- Active share excluding stacks caused by XCTest accessibility.
- XCTest accessibility samples and their overlap with every selected category.
- AttributeGraph, `sizeThatFits`, `PostView.body`, Apollo equality, date parsing,
  HTML sizing, and feed-anchor reconciliation stacks.
- Requested duration/interval, observed sample count, and sampling coverage.

This is a Simulator CPU benchmark. It cannot report Animation Hitches or prove
physical-device frame times; use it to rank changes, then validate promising
changes with a Release build and Instruments on a device.
