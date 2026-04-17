# Multi Cursor Presence Lab

Standalone macOS SwiftPM experiment for putting several colored, labeled cursors
on screen at the same time, each with its own animated swoopy motion and fading
trail.

What it aims to do:

- render multiple cursors simultaneously with distinct colors and name labels
- animate layout changes with the same swoopy Bezier-plus-spring motion language
- make it easy to line them up, stack them, or scatter them around the desktop
- keep the nicer `wv-perf` cursor head while showing the label pill again
- provide a simple control surface for editing labels, colors, and visibility

Run:

```bash
./script/build_and_run.sh
```

Scatter them automatically on launch:

```bash
./script/run_scattered.sh
```
