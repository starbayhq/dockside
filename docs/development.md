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
- One small program in Python or Bash for a job, and none that keeps running.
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

This takes under a minute. It uses Node.js and Python, and what Omarchy installs. Tests that need something you don’t have are skipped. On GitHub, those that need no desktop run for every push.

| Folder | What it tests |
| --- | --- |
| `tests/core/` | The rules in `core/` |
| `tests/scripts/` | The programs in `scripts/`, on files of their own |
| `tests/services/` | Services in a real Quickshell without a screen |
| `tests/desktop/` | The whole dock on a real Hyprland, with windows, a pointer and keys |

The desktop tests are stories, one file each in `tests/desktop/stories/`. They run in a sandbox with an empty home folder and no network, so they never touch your own desktop. They need `bubblewrap`, `sway`, `foot`, `wtype` and `grim`, and a graphics card that isn’t from NVIDIA. To see what happened in one, keep its pictures and logs.

```sh
tests/desktop/run.sh stories/folders /tmp/folders
```

## Measurements

```sh
tests/desktop/run.sh measure
```

This shows how much processor time and memory the dock takes, in the same sandbox. Compare a change with the numbers before it.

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
