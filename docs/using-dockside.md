# Using Dockside

Everything the dock does. [Settings](settings.md) has the options in its file, and [Concept](concept.md) explains the idea behind the workspaces.

## Workspaces

![Workspace 2 opened out, with a live picture of its two windows above it](screenshots/preview.webp)

Each workspace with an open app shows its number and its apps. The one you are on is open. The others fold into a stack of up to three icons. Empty workspaces stay off the dock. If you are on one, you see only its number, and with nothing open anywhere there are no numbers at all.

| Do this | What happens |
| --- | --- |
| Rest the pointer on a workspace | It opens out, and a live picture of it appears. Click a window in the picture to go to it. |
| Click a workspace’s number or its stack | You go there. |
| Click an app | Its window comes forward. Click again for its next window. |
| Middle-click an app | It launches again on the current workspace. An extra dot shows while it starts. A single-window app may bring its existing window forward. |
| Drag an app onto another workspace | Its windows move there. |
| Drag a workspace’s number | The whole workspace moves, and the others make room. |

**Marks under an icon.** Each open window has a dot, up to three. The dot of the window you are in is a bar.

**Moving a workspace.** Drop 4 before 1 and it becomes the new 1, while 1, 2 and 3 become 2, 3 and 4. Their windows and layouts go with them, and so do the bar and <kbd>Super</kbd> with a number. Let go outside the row to cancel.

**More than one display.** Omarchy gives each display its own ten workspaces. The dock on a display shows only those, numbered 1 to 10 as on the bar.

**When space runs out**, gaps shrink, workspaces fold and icons get smaller, in that order. What still doesn’t fit is behind **»**.

## Apps you keep

![The menu of an app, with its window, New window on workspace 1, Keep in dock, Minimize and Close](screenshots/menu.webp)

Right-click an app and choose **Keep in dock**. While it isn’t open, it has a place at the front, next to the apps button, and the place is the same on every workspace. Once it is open, you see it on its workspace instead.

You can also keep an app straight from Omarchy’s app grid. Right-click it and choose **Keep in Dock**, or drag it onto Dockside. A line shows where it will go. **Remove from Dock** in that grid takes it off Dockside. Each dock keeps its own list.

- Click it to start it on the workspace you are on. A colored dot shows while it starts, for up to ten seconds.
- Drag it along the row to change its place, or off the dock to remove it. **Keep in dock** in its menu removes it too, also while the app is open.
- With more than one display, an app that is open on another one stays at the front, with a dot. A click goes to it.

You can keep up to 24 apps. One you uninstall disappears from the dock, and is back when you install it again.

As in Omarchy, if you keep **Terminal** or **Browser**, that icon groups the windows of apps in that category. Keep a particular terminal or browser as well to give it its own icon. A left click always cycles through the windows in the group, even for a launcher that opens a new window on every click in Omarchy’s dock.

An app’s menu also lists its windows by name. You can go to one, open a new one, or minimize and close them.

## Minimized windows

A minimized window becomes a small picture at the end of the dock. Three or more fold into a stack, which opens when you point at it.

- Click a picture to bring the window back on the workspace you are on.
- Right-click it to send the window back to the workspace it came from, or to close it.

There are three ways to minimize a window.

- Right-click its app in the dock and choose **Minimize**.
- Press <kbd>Super</kbd> <kbd>M</kbd> or click **−** in a floating window’s title bar. This doesn’t work while [Omarchy’s own dock](setup.md#omarchys-own-dock) is set to **Hidden**.
- Run `omarchy-shell dockside minimize`, for a key of your own.

## Folders

![The Downloads folder open as a grid, with Quick Look showing a picture beside it](screenshots/folder.webp)

Drag a folder from Files onto the dock to add it. Dockside starts with Downloads.

| Do this | What happens |
| --- | --- |
| Click a folder on the dock | You see its files. |
| Click a file | It opens in its app. |
| Click a folder inside | You step into it. The path on top leads back, and so do <kbd>Backspace</kbd>, <kbd>Alt</kbd> <kbd>←</kbd> and the mouse’s back button. |
| Point at a file and press <kbd>Space</kbd> | Quick Look shows it. Point at another file to see that one. <kbd>Space</kbd> or <kbd>Esc</kbd> closes it. |
| Press <kbd>↵</kbd> | The folder opens in Files. |
| Drag a file out | You can drop it on an app’s window or another folder. |
| Drop files on a folder on the dock | They are copied into it, also if you take the folder off the dock meanwhile. If a name is taken, the copy gets a number. |
| Drag a folder off the dock | It leaves the dock. Your files stay where they are. |

Right-click a folder to choose how it is sorted and shown.

- **Sort by** the date added, modified or created, the name or the kind.
- **Display as** a folder, or a stack of its three newest files.
- **View content as** a fan, a grid or a list. **Automatic** is a fan for up to ten files and a grid for more.

An open folder shows up to 120 files. **Open in Files** has them all. You can drop up to 1,024 files at once.

## The apps button

The first button opens the app launcher. That is Hatchway, Deck’s optional launcher, if you have it, or else Omarchy’s own. It can open the Omarchy menu instead, or be hidden. `omarchy-shell dockside apps` opens the launcher either way, and you can [give it a key](setup.md#a-key-for-the-launcher).

Drag the apps button toward another edge to move the dock. An outline shows where it will land. The edge with Omarchy’s bar stays free.

Right-click the button or an empty part of the dock to choose an edge, turn smart hiding on or off, or open the settings.

## Hiding

**Smart** hides the dock while a window is where it would be. **Always** hides it until you need it, and **Off** keeps it there and gives it its own space. Rest the pointer on the edge of the screen to bring it back.

## Coding agents

A terminal that runs a coding agent shows the agent’s icon, and a badge can show whether it is working, waiting for you or done. T3 Code shows its threads the same way. [Agent badges](agent-badges.md) has the details.

## Settings

![Dockside settings, open on the Appearance page](screenshots/settings.webp)

Right-click an empty part of the dock and choose **Dockside settings**, or run `omarchy-shell dockside settings`. Every change shows at once.

- **Appearance** has the background, blur, border, corners and spacing.
- **Icons** has their size, the icon set, what happens when you point at one or it asks for attention, and the agent badges.
- **Behavior** has the edge, hiding, the apps button, animations, Omarchy’s own dock and the launcher’s key.
- **Workspaces** has folding, previews, and whether the first five show even when they are empty.
- **Folders** lists the folders on the dock and adds one by its path.

You can do all of it with the keyboard. <kbd>↑</kbd> and <kbd>↓</kbd> change the page, and <kbd>Tab</kbd> goes through it. <kbd>Space</kbd> picks a choice or flips a switch, <kbd>←</kbd> and <kbd>→</kbd> move a slider, and <kbd>Esc</kbd> closes the settings.

The pictures on this page are of Dockside in Starship Dawn, with example windows and files.
