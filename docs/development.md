# Development

Dockside is a plugin for Omarchy’s shell, written in QML for [Quickshell](https://quickshell.org/). There is nothing to build.

## Find your way in the code

| Folder | What is in it |
| --- | --- |
| `Dockside.qml` | The entry point. It ties the rest together, and every other file asks it, as `dock`, for what it needs. |
| `core/` | Rules without a screen: what a workspace shows, how the dock fits its space, what each setting may be. Plain JavaScript. |
| `services/` | What the dock knows and does: windows, workspaces, icons, folders, agents, the settings file. |
| `ui/` | What it shows. `Look.qml` holds the sizes and colors that menus, cards and settings share. |
| `scripts/` | Programs for work on files and processes, each started when it is needed. Those in Lua run inside Hyprland. |
| `hooks/` | What a coding agent runs to report its state. |
| `i18n/` | The words of the interface. |
| `tests/` | The tests, in folders like those above. |

A few rules keep it light.

- The dock waits for Hyprland, the file system or a program to tell it something. It looks again by itself only where nothing would tell it, and only while that can matter:
  - **For a coding agent**, while a dock is out and a terminal or an editor has the focus, or an agent is known: after 5 seconds, then less and less often, down to every 30 seconds while nothing changes. With herdr it is every 3 or 6 seconds, and a badge set by a hook is checked every 20 seconds.
  - **For a floating window that is moved**, every second while one has the focus and the dock hides from windows.
  - **For a display that sleeps or wakes**, every second while the screen is locked or off, or a menu or folder is open, and twice a second while a live preview shows.
- What most people don’t have open, such as the settings, a menu or a folder, is loaded when it is first needed.
- Helpers run on demand. A burst of T3 Code updates can share a Python reader for a few seconds. It closes SQLite between reads, shuts down after 1.5 seconds of inactivity and has a five-second lifetime limit. Hiding the dock or locking the session stops it immediately.
- After a complete scan finds only simple, idle terminals, `scripts/agents-idle.pl` checks the current windows on the same schedule, including after a reveal. It reads the process names and child lists again, allowing up to 16 direct idle shells per terminal across all its tasks. Nested jobs, unfamiliar processes, window boundaries and unreadable trees send the request to the full scanner. Oversized lists and rotating scans go straight to Python. The check uses the Perl interpreter installed with Git on Arch. Without it, the normal Python scanner handles every check.
- A folder stack keeps its directory watch and sample through unrelated settings changes and turns of the dock. A stack that no longer fits releases the reader until opened. A delayed check for a growing file follows only the directory that changed.
- Quick Look watches just the previewed file for writes in place. The watch never reads the contents. After writes settle, the folder scan supplies a new version and the preview helper checks it before returning an image or up to 32 KiB of text.
- It uses only what Omarchy installs.

## Run your changes

Install the dock from your checkout. If you have it from GitHub, remove that one first with `omarchy plugin remove starbay.dockside`. Your settings stay.

```sh
omarchy plugin add "$PWD" --enable
```

Omarchy makes its own copy of what is committed there. After your next commit, update that copy.

```sh
omarchy plugin update starbay.dockside
omarchy restart shell
journalctl --user --since "-10 s" | grep dockside
```

## Tests

```sh
node --test tests/
```

This uses Node.js and Python, and what Omarchy installs. Tests that need something you don’t have are skipped. On GitHub, those that need no desktop run for every push.

| Folder | What it tests |
| --- | --- |
| `tests/core/` | The rules in `core/` |
| `tests/scripts/` | The programs in `scripts/`, on files of their own |
| `tests/services/` | Services in a real Quickshell without a screen |
| `tests/desktop/` | The whole dock on a real Hyprland, with windows, a pointer and keys |

The desktop tests are stories, one file each in `tests/desktop/stories/`. They run in a sandbox with an empty home folder and no network, so they never touch your own desktop. They need `bubblewrap`, `sway`, `foot`, `wtype` and `grim`, and a graphics card that isn’t from NVIDIA. Up to two run at once by default. On a smaller machine, use `DOCKSIDE_DESKTOP_JOBS=1 node --test --test-concurrency=1 tests/`. To see what happened in one, keep its pictures and logs.

```sh
out=$(mktemp -d "$HOME/.cache/dockside-test.XXXXXXXX")
tests/desktop/run.sh stories/folders "$out"
```

## Measurements

```sh
tests/desktop/run.sh measure
tests/desktop/run.sh measure-stock
```

The first command measures Dockside and the second measures the installed Omarchy dock. Each starts a fresh Quickshell with Omarchy’s app library in the same sandbox. Both start with 24 windows across six workspaces and no pins. Dockside also shows a stack from a folder with 300 files and has agent detection enabled.

Run the commands separately on the same machine and compare the middle result of several runs. Set `DOCKSIDE_HZ` to 60, 120 or 144 and `DOCKSIDE_SCALE` to 2 or 1.5. The runner verifies the nested display mode. “Until it shows” measures elapsed time to the first dock surface. The other timings are CPU time for the shell and its completed helpers. These numbers include the test shell and exclude the compositor. A reading of zero can mean the measurement was below the resolution of the system clock.

The test averages CPU time over 60 window focus requests, 40 workspace changes and 12 open-and-close cycles. It runs once with the dock out and again with tiled windows covering the edge. The second pass uses Dockside’s smart hiding and Omarchy’s first-app setting. The first focus request can select the current window. Idle readings are per second. The shell’s process clock includes all its threads. Completed helpers are counted in whole clock ticks.

The CPU run also repeats the 12 visible open-and-close cycles outside the 112-action totals. Compare shell and helper time in `measure.json` and the change in memory between the first visible pass and this replay. Private memory belongs to the shell. Resident graphics buffers can be shared, so keep the figures separate. One replay measures the change after warming up. Use the longer retention test to investigate continuing growth.

To count dock frame swaps for the same actions, run `tests/desktop/run.sh measure-frames` and `tests/desktop/run.sh measure-stock-frames`. The counter must see the dock appear before the test begins. A swap can include an empty surface while hidden. These runs print counts and skip writing `measure.json` so the recording overhead stays out of CPU comparisons.

Switching focus changes Dockside’s window marks, and changing workspaces moves its rows. Omarchy’s dock can keep the same picture throughout because the extra windows belong to apps already in its list.

### Check for regressions

Run the same harness against two copies of Dockside on an idle machine. Each comparison runs three pairs in alternating order and prints the private folder where it saved the results. The first command measures full-motion CPU and GPU time, the second checks frame timing, and the third checks the 112-action workload above.

```sh
tests/desktop/check-performance.sh /absolute/path/to/before
DOCKSIDE_HZ=120 tests/desktop/check-performance.sh /absolute/path/to/before refresh
tests/desktop/check-performance.sh /absolute/path/to/before measure
DOCKSIDE_HZ=144 tests/desktop/check-performance.sh /absolute/path/to/before scale
DOCKSIDE_HZ=120 tests/desktop/check-performance.sh --stock measure
tests/desktop/check-performance.sh /absolute/path/to/before all
tests/desktop/check-performance.sh --stock all
```

Use `all` with a previous build to run the active and refresh checks at 60, 120 and 144 Hz, followed by one extended memory check on the current build. With `--stock all` it runs only the shared active comparisons at those rates. Each rate and workload gets three pairs. Let the commands finish in sequence. Running several headless desktops on the same GPU can inflate CPU times and delay frames even when the desktops use different CPU cores.

For a single run, set `TREE` to the copy to measure and pass an output folder to `run.sh`. To check saved measurements again, set `out` to a folder printed above and use the corresponding file name (`active.json`, `per-frame.json`, `refresh.json`, `scale.json` or `measure.json`). Add `--stock` when the first group came from Omarchy’s dock. Stock comparisons report differences without applying thresholds.

```sh
python3 tests/desktop/compare.py --before "$out"/before/*/measure.json --after "$out"/after/*/measure.json
```

The checker requires at least three distinct results per group with matching workloads and available counters. It exits with status 1 if a median increases by more than both 20% and the absolute margin. Change the percentage with `--tolerance`. Invalid input exits with status 2.

- The 112-action check uses a 10 ms margin for the visible and hidden totals. Idle readings, individual actions and private memory help diagnose a change.
- The active check uses the same margin for each action, each edge’s keyboard total and the combined totals. It checks GPU time when the driver reports it. A missing counter is different from zero GPU time.
- The refresh check compares the 95th percentile in each run. It allows one frame for time to first swap and 2 ms for frame intervals at both scales.
- The scale check applies those timing margins to the grid, with 10 ms for shell and total CPU, 50 µs for GPU time per swap and two swaps for a drop in frame count. All margins use the same percentage tolerance. Preview and pulse sweep readings are diagnostic.

### Active rendering

The 112-action workload uses the test desktop’s default of disabled compositor animations. To measure Dockside at full speed with animations on, run `tests/desktop/run.sh measure-motion`. This uses a larger display so the workspace rows can unfold. It checks the motion settings, clicks between two apps 16 times and records the time from button release to the dock’s first frame swap and the intervals between swaps. These timings stop before physical display scanout.

The same run repeats five cycles of workspace switches and app launches. Once every workspace has opened, it measures switching alone. The rapid pass changes workspace 24 times at 120 ms intervals, interrupting the 220 ms fold. The settled pass switches 12 times at 340 ms intervals. Six more switches sample frame intervals separately so recording the swaps doesn’t add to either CPU reading. Finally it measures a minute with an idle interactive shell in focus and 12 seconds hidden.

For a shorter comparison of active rendering, run `tests/desktop/run.sh measure-active`. A square display gives the bottom and right docks equal space. Each pass warms all six workspaces, reports the dock surface dimensions in logical pixels and measures 30 focus requests, 24 rapid switches and 12 settled switches. The test times 4.35 seconds of Dockside’s attention pulse separately. It then verifies that hovering over two apps draws intermediate frames and times 20 pointer jumps between them. Frame recording stays off during CPU measurements. The width of a side dock depends on the names it may need to show, so use the same apps and theme for both builds.

Each sample in `active.json` splits CPU time into `shell` and `helpers` in milliseconds. A background scan that finishes during a pulse can add a whole clock tick to the total. Use the shell reading to investigate rendering and the combined `cpu` value to check the cost of the dock as a whole.

During a single pulse or bounce on a settled dock, the moving icon can draw above a cached card and shadow. The card still updates when its contents change. Moving the pointer into the dock, a second pulse or an overlapping badge can put the icon back in the regular row. Fractional scales also use the regular row when the panel spans a fractional number of device pixels. Compare the same edge and panel dimensions across runs. The `pulse` desktop story checks the glow in captured frames and the pause between hops. The `attention` story checks the handoff to hover and cancellation.

During zoom and lift the card can cache its shadow and the icons the pointer has yet to visit. Each visited icon stays above the card until the pointer leaves the row, so one can shrink while its neighbor grows. Rows with overlapping artwork or terminal logos keep all their icons together. The cells keep their original hit targets. The app name can reuse its own texture at whole display scales if the font fits.

The `hover` story measures two colored icons, checks that leaving and returning clears the visited set, reverses a fold and clicks the restored icon. Run it alongside `switching`, `painting` and `indicators` to check the crossfade, clipping and interrupted focus marks.

Run `tests/desktop/check-performance.sh --stock` for three pairs against the installed Omarchy dock, or `tests/desktop/run.sh measure-stock-active` for one stock run. This comparison excludes the pulse and reports differences without applying thresholds. The hover test exercises animation on both docks. Keyboard actions can leave the stock row unchanged while Dockside animates focus marks and folds.

### Crowded desktops

Run `DOCKSIDE_HZ=120 tests/desktop/run.sh measure-scale "$out"` in its own results directory. This separate workload opens 108 terminals on two virtual displays and creates 10,000 files in the sandbox. It runs two CPU workers during the second set of folds. Use the same CPU affinity for both builds and leave other benchmarks stopped.

The first display has four workspaces with six apps each. The second has 84 different apps on one workspace. Compare `second.fitted` and `second.built` in `scale.json`. The overflow list reads the whole workspace, so the row only needs a delegate for each app that fits. A menu can keep its anchor alive if a resize hides the app.

The test records twelve full folds with and without the workers. Each sample includes every swap time, measured in milliseconds from the switch request. Check where long intervals occur. The rounded width can reach its last pixel before the 220 ms animation releases its clip. The test also checks that swaps stop at rest.

After disconnecting the second display, the test visits its workspace, crosses three stacks 24 times in total, then waits for a preview. It repeats the sweep during an attention pulse. Compare `sweepCpuMs`, `previewOpen` and `pulseSweep` across builds. The preview sample includes the remaining dwell and capture startup. It counts popup swaps while the sweep counts dock swaps. CPU and GPU counters cover the shell, including other work during that interval. Total CPU includes completed shell helpers and excludes the load workers and compositors.

The final samples cover a short context menu, a large folder and cleanup. The test waits for the menu overlay to be released before opening the grid. This exercises creating a new surface. Reopening a folder within two seconds can reuse the existing surface and costs less on some systems.

`gridOpen` records shell, helper and thread CPU for 700 ms from the request to open the grid. The test checks the 120 entries and the total count after that interval. Report medians across fresh processes and keep the individual samples. Compare `gridOpen.frames` (popup swap times in milliseconds) with `gridOpen.threads`, `gridOpen.switches` and `gridOpen.helpers`. Large increases in GUI and Wayland thread activity while the directory scan stays cheap can indicate that the compositor is holding on to buffers.

The overlay requests blur only while a popup or drag is visible. Hyprland's layer rule supplies the alpha threshold so blur follows the artwork. Forcing blur on the whole layer keeps it active through the empty two-second reuse period and can stall drawing the next popup.

Workspace previews, menus, grids and lists lay out against the full available strip. The overlay can omit empty space around a single card while keeping room for the whole slide. It grows when another popup needs more space and keeps that allocation until release. Check `preview.overlay`, `menu.overlay` and `folder.overlay` for the actual size in logical pixels. Fans, Quick Look, drags and overlapping popups can require the full span.

### CPU per frame

Use `per-frame` to count swaps and measure CPU during the same actions. The first command compares two builds at a single display setting. The second runs three pairs at each combination of 60, 120 and 144 Hz with 2× and 1.5× scaling. Use `--stock` in place of a previous build for either check.

```sh
DOCKSIDE_HZ=120 DOCKSIDE_SCALE=1.5 tests/desktop/check-performance.sh /absolute/path/to/before per-frame
tests/desktop/check-performance.sh --stock per-frame-all
```

For a single sample, use `tests/desktop/run.sh measure-per-frame` or `measure-stock-per-frame` with an output directory. Each edge gets 12 focus requests, 12 rapid switches, six settled switches and eight hover changes. Dockside also runs eight lifts, a pulse cycle and a pair of hops. The checker compares only shared actions against stock.

Each sample in `per-frame.json` records shell and helper CPU separately, in milliseconds, and the number of swaps of the dock window. The checker divides shell CPU and, where available, GPU render time by swaps within each run. It reports the medians in microseconds. For a combined reading it sums both edges before dividing. When any run produces zero swaps the ratio is unavailable. Total CPU still includes that action.

The counter adds some work on every frame. The counter reads bracket the CPU measurements, so the continuous pulse can include an extra frame at either end. Other actions settle before the final read. Compare counted runs with one another, then confirm changes with `active` and check motion with `refresh`. A lower total can hide a shorter animation or missed frames. The swap count and per-frame cost are diagnostic, while the CPU and GPU thresholds apply to elapsed processor time.

### Thread and graphics counters

Where Linux exposes the counters, `threads` and `threadSwitches` group CPU milliseconds and voluntary context switches by thread name. The main thread appears as `GUI` and Qt Quick’s render thread as `QSGRenderThread`. Wayland dispatch and graphics driver workers can both take substantial CPU time. Driver thread names vary by machine and Linux can truncate them. These times are already included in `shell`.

Only threads with the same ID, start time and name at both ends of a sample contribute. `unattributed` is the remaining shell time, including short-lived workers. The snapshots slightly bracket the process clock, so the remainder can round down to zero. GPU time comes from the shell’s DRM render counters where available. Voluntary context switches approximate wakeups. Neither counter measures battery drain directly.

To compare a group, use the exact names from `active.json`. For example, after a single-rate active check, these names select three Mesa workers on one AMD system.

```sh
python3 tests/desktop/compare.py --before "$out"/before/*/active.json --after "$out"/after/*/active.json \
  --threads quickshell:cs0 quickshe:gdrv0 quickshell:gl0
```

The checker sums the selected threads within each sample before comparing medians. It applies the same limits as for process CPU and rejects missing readings. An idle worker with a measured zero is valid. A lower worker total alone does not establish a lower process cost.

### Frame timing and long sessions

```sh
for hz in 60 120 144
do
  DOCKSIDE_HZ=$hz tests/desktop/run.sh measure-refresh
done
tests/desktop/run.sh measure-soak
tests/desktop/run.sh measure-replay
tests/desktop/run.sh measure-retention
```

`measure-refresh` checks both the outer Sway output and the nested Hyprland monitor. At 2× and 1.5× scale it times eight clicks, eight scale changes, eight lifts, nine folds, all four cycles of a 4.8-second pulse and three pairs of hops. It checks the pauses between hops separately from frame intervals, verifies intermediate frames and checks that swaps stop at rest.

The test timestamps swap notifications as QML receives them, with millisecond resolution. The GUI thread can receive two notifications together after a delay. If a long interval is followed by a zero interval, repeat the run and check frame submissions before concluding that the dock skipped a frame.

`measure-soak` keeps one shell alive for a warm-up and ten measured cycles. Each cycle switches workspace and opens and closes an app 24 times, checks a minimized window’s picture and restores it, updates an open folder and follows four agent reports. The pictured window is alone on its workspace so a concurrent compositor resize cannot interrupt capture.

The test checks the number of app and tile delegates after each cycle and verifies that only the stack reader and its three sample entries remain. It records private memory while the overlay is still available to reopen and again after the two-second cleanup timer. The summary compares the first and last three readings after cleanup. Qt and the graphics driver may retain allocations for reuse.

`measure-replay` repeats those ten cycles with the same app IDs and filenames in the same shell. Compare the growth within each pass and check whether file descriptor and thread counts settle. This helps distinguish first-use costs from growth that continues on repeated visits.

When Qt names its JavaScript heap mappings, the replay also reports their private pages. This is part of the process total and includes space Qt can reuse. The test samples memory before walking the item tree to check delegates. Repeat a run if the totals drift, since allocator behavior and shared pages can vary between processes.

`measure-retention` repeats four batches of app IDs and filenames three times. Each cycle also opens a context menu and a workspace preview. With `vipsthumbnail` installed it checks three pictures in the stack and grid and opens one in Quick Look. The test enables Qt’s `qt.qml.gc.allocatorStats` logging and samples the bytes occupied by regular JavaScript heap items after the overlay’s normal cleanup. This diagnostic requires a Qt build that reports those statistics. Use the other workloads for CPU comparisons.

Run the short check for 12 cycles or the extended one for 24. Both save `retention.json` in the printed results folder under the name of the check. To check a saved extended run again, use the last command below.

```sh
tests/desktop/check-performance.sh --retention
tests/desktop/check-performance.sh --extended
python3 tests/desktop/retention.py "$out"/extended/retention.json
```

The checker skips the first pass to let caches fill. It compares each batch in the last pass with the same batch in the second pass. At least three of the four batches must exceed a limit for the check to fail. In the extended run those same batches must also grow by more than half that limit between passes four and six.

The limits are 4 MiB each for private and anonymous memory, 1 MiB for private QML heap pages, 16 MiB for resident graphics buffers, 2,048 bytes for live regular heap items, two file descriptors and two threads. Some drivers omit graphics counters and some Qt builds leave heap mappings unnamed. Missing counters are reported as unavailable. The memory readings overlap and graphics buffers can be shared, so avoid adding them together.

### Helper processes

Use `--helpers` with saved `active.json` or `per-frame.json` reports to distinguish a rendering change from an occasional background scan. The comparison shows the median shell CPU time and the largest helper reading for any action that recorded helper time. The usual total CPU limits still apply. Helper readings count completed processes in whole clock ticks, so a short scan can appear as zero in one run and a full tick in another.

```sh
python3 tests/desktop/compare.py --helpers --before "$out"/before/*/active.json --after "$out"/after/*/active.json
tests/desktop/run.sh measure-helpers
```

`measure-helpers` opens 24 idle terminals across six workspaces. It records the commands the dock actually launches for a full scan and a subsequent idle probe, then replays those commands directly against the same terminals. After a warm-up it alternates their order for 20 pairs and checks that the probe never falls back to the full scan. It uses child resource usage to measure CPU at finer resolution than clock ticks. Compare runs with the same terminal and thread counts. The median and 95th percentile describe a single invocation on warmed process data. The raw times are in `helpers.json`.

Run `node --test tests/services/measure-t3.mjs` with a Node.js version that includes `node:sqlite`. An offscreen shell watches a temporary database with 1,000 threads and 8,000 runs. The benchmark checks that each of 15 updates appears within 740 ms, waits for readers to exit and reports their launch count and the total CPU time of the shell and its helpers.

The reader uses an existing index on `(thread_id, ordinal)` when SQLite can seek to the latest run for each visible thread. It falls back to grouping the runs if the query plan or schema is unfamiliar. Run `node --test tests/scripts/agents.test.mjs` to check both layouts and test the terminal scanner against synthetic process trees.

For short-lived helpers, count launches as well as CPU ticks. The agent service tests count probes and full scans separately. The icon tests count file operations for a set of 300 icons and check that a failed copy preserves the previous set.

## Pictures

```sh
tests/desktop/pictures.sh
```

This makes all the pictures in `docs/screenshots/` and `preview.webp` again, from the dock itself. The scenes are in `tests/desktop/pictures/`. Never draw or edit a picture of the dock by hand. The drawings in `branding/` are copies too. Don’t edit them here.

## Translations

Copy `i18n/en.json` to `i18n/<code>.json`, with the code that Omarchy has in `~/.config/omarchy/language`, and translate the values. Keep `%1` and `%2`, which stand for a name or a number. The tests check that no line is missing.

## Releases

1. Add what changed to `CHANGELOG.md` under a new version, and put the same version in `manifest.json` and `Dockside.qml`. A test checks that they match.
2. Run the tests, and make the pictures again if the dock looks different.
3. Commit, and tag the commit with `v` and the version.
