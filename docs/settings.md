# Settings

Everything has a place in **Dockside settings**. Right-click an empty part of the dock to open them, or run `omarchy-shell dockside settings`. This page is about the file behind them.

The file is `~/.config/dockside/config.json`. It holds only what you changed, and it is there once you change something. You can edit it while Dockside runs. The dock follows as soon as you save.

```json
{
  "position": "left",
  "iconSize": 40,
  "pins": ["org.omarchy.folio", "firefox"],
  "folders": [
    { "path": "~/Downloads" },
    { "path": "~/Pictures/Screenshots", "name": "Shots", "display": "stack" }
  ]
}
```

If the file has a mistake in it, or you empty it, Dockside keeps the settings it had and saves nothing until you fix it. To go back to the defaults, delete the file. If you change a setting in the file just before the dock saves the same one, the file wins and the dock tells you. Keys it doesn’t know stay in the file.

## Appearance

| Key | Values | Default |
| --- | --- | --- |
| `background` | `theme`, `bar`, `black`, `accent`, `none` | `theme` |
| `opacity` | 0 to 100 | 36 |
| `blur` | `true`, `false` | `true` |
| `shadow` | `true`, `false` | `true` |
| `border` | `true`, `false` | `false` |
| `corners` | `theme`, `rounded`, `square` | `theme` |
| `radius` | 0 to 32, used with `rounded` | 12 |
| `density` | `relaxed`, `compact`, `dense` | `compact` |

`blur` needs Hyprland’s own blur. If that is off, Dockside turns it on, with the values that Omarchy’s see-through bar and dock use, and other see-through windows are blurred too. Hyprland gets its own values back when you turn off `blur`, choose the background `none` or turn off Dockside, unless you changed them in the meantime.

## Icons

| Key | Values | Default |
| --- | --- | --- |
| `iconSize` | 24 to 64 | 36 |
| `iconSet` | the name of an Omarchy icon set, `original` for each app’s own icon, or empty for the set you chose in Omarchy | empty |
| `hover` | `scale`, `lift`, `glow`, `none` | `scale` |
| `attention` | `bounce`, `pulse`, `off` | `bounce` |
| `agentStatus` | `true`, `false` | `true` |
| `agentIcons` | `true`, `false` | `true` |

## Behavior

| Key | Values | Default |
| --- | --- | --- |
| `position` | `top`, `bottom`, `left`, `right` | `bottom` |
| `autohide` | `smart`, `always`, `off` | `smart` |
| `menuButton` | `grid` for the app launcher, `menu` for the Omarchy menu, `hidden` | `grid` |
| `motion` | `theme`, `reduced`, `off` | `theme` |

If the bar is on the edge you chose, the dock goes to the opposite one until that edge is free.

## Workspaces

| Key | What it does | Default |
| --- | --- | --- |
| `defaultSpaces` | Shows workspaces 1 to 5 even when they are empty | `false` |
| `collapse` | Folds the workspaces you are not on | `true` |
| `collapseSingle` | Folds a workspace that has one app | `false` |
| `previews` | Shows a workspace live when you point at it | `true` |
| `minimizedPreviews` | Shows a picture of each minimized window, not just its icon | `true` |
| `layoutIcons` | Marks each workspace’s layout under its number: a square tiles, a circle scrolls, a triangle floats | `false` |

## Apps you keep

`pins` is a list of apps, in the order they show. The dock shows the first 24 of those that are installed. Each is the name of the app’s `.desktop` file without its ending, such as `firefox` for `firefox.desktop`.

## Folders

`folders` is a list. Without it, Downloads is on the dock. For a dock without folders, make it empty: `[]`.

| Key | Values | Default |
| --- | --- | --- |
| `path` | an absolute path, or one that starts with `~/` | |
| `name` | what the dock calls it | the folder’s own name |
| `icon` | `folder`, `folder-download`, `folder-documents`, `folder-pictures`, `folder-music`, `folder-videos` | chosen by the path |
| `sort` | `added`, `modified`, `created`, `name`, `kind` | `added` |
| `display` | `folder`, `stack` | `folder` |
| `view` | `auto`, `fan`, `grid`, `list` | `auto` |

A folder that doesn’t exist yet keeps its place, and shows its files once it does. A path with `..` in it stays in the file, but isn’t shown.
