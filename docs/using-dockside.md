# Using Dockside

Everything the dock does. [Settings](settings.md) has the options in its file, and [Concept](concept.md) explains the idea behind the workspaces.

## Workspaces

![Workspace 2 opened out, with a live picture of its two windows above it](screenshots/preview.webp)

Each workspace with an open app shows its number and its apps. The one you are on is open. The others fold into a stack of up to three icons. Empty workspaces stay off the dock. If you are on one, you see only its number, and with nothing open anywhere there are no numbers at all.

| Do this | What happens |
| --- | --- |
| Rest the pointer on a workspace | It opens out, and a live picture of it appears. Move between the two to keep the picture open. Click a window in the picture to go to it. |
| Click a workspace’s number or its stack | You go there. |
| Scroll over a workspace’s number | Scroll down for the next window or up for the previous one. The order follows the icons and the windows of each app, then wraps around. |
| Click an app | Its window comes forward. Click again for its next window. |
| Middle-click an app | It launches again on the current workspace. An extra dot shows while it starts. A single-window app may bring its existing window forward. |
| Drag an app onto another workspace | The windows you picked up move there. Windows opened during the drag stay where they opened. |
| Drag an app to **+** after the last workspace | Its windows move to a new workspace. You stay on the current one. |
| Drag a workspace’s number | The whole workspace moves, and the others make room. |

**Cancel a drag.** Press <kbd>Esc</kbd> before releasing the mouse button to leave an app, folder, workspace or the dock itself in its original place. Opening Settings or the app grid cancels the drag too. If the bar or display resizes the row, or a window change interrupts your drag, pick up the item again.

**Marks under an icon.** Each open window has a dot, up to three. The dot of the window you are in is a bar.

**Giving an app its own workspace.** While you drag a running app, **+** shows the number it will get. Dockside uses the next number after the last one, or the first gap if 10 is taken. It leaves room for minimized windows to return. The target appears only when both a number and space on the dock are available. If another window takes the number before you drop, your windows stay put.

**Moving a workspace.** Drop 4 before 1 and it becomes the new 1, while 1, 2 and 3 become 2, 3 and 4. Their windows and layouts go with them, and so do the bar and <kbd>Super</kbd> with a number. Let go outside the row to cancel. If a window opens, closes or moves between workspaces on the dock during the drag, Dockside cancels the move.

**More than one display.** Omarchy gives each display its own ten workspaces, numbered 1 to 10 as on the bar. Choosing an empty slot creates the workspace on that display. If you unplug a display, its workspaces stay reachable on the remaining one. A workspace that arrives when all ten slots are taken keeps its old number in brackets. For example, **[2]** is visiting and **2** belongs to this display.

If you send a workspace to another display and its number still shows at home, hover over that number to see where it went. Click to bring it back. Until then, you can’t drop apps on its home number or move other workspaces through it.

**When space runs out**, gaps shrink, workspaces fold and icons get smaller, in that order. On short edges the dock makes room for an app on the current workspace and one in the stack you point at before showing other workspace numbers. What still doesn’t fit is behind **»**.

**Using the dock from the keyboard.** Run `omarchy-shell dockside menu` or bind it to a key of your choice. It lists the dock on the focused display, including folded workspaces, even when the dock is tucked away. It starts on the current app or its workspace number. Run it again to close the list.

In any menu, use <kbd>↑</kbd> and <kbd>↓</kbd> to move one row, <kbd>Page Up</kbd> and <kbd>Page Down</kbd> to move a page, or <kbd>Home</kbd> and <kbd>End</kbd> to jump to either end. Press <kbd>Enter</kbd> or <kbd>Space</kbd> to choose. Scrolling with the wheel or touchpad clears the selection so you can’t trigger a command that scrolled out of sight. The arrow keys pick up on the page you scrolled to.

In the full list or **»**, a check mark shows the current app. If it’s behind **»**, the list opens on it. Press <kbd>→</kbd>, <kbd>Menu</kbd> or <kbd>Shift</kbd> <kbd>F10</kbd> for the selected item’s menu. Use <kbd>←</kbd> or <kbd>Esc</kbd> to go back one level. The list keeps your place.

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
- Right-click it to send the window back to the workspace it came from, or to close it. If that workspace is on another display, the menu names it. Even if the workspace closed, Dockside can reopen it there while the display is connected.

There are three ways to minimize a window.

- Right-click its app in the dock and choose **Minimize**.
- Press <kbd>Super</kbd> <kbd>M</kbd> or click **−** in a floating window’s title bar. This doesn’t work while [Omarchy’s own dock](setup.md#omarchys-own-dock) is set to **Hidden**.
- Run `omarchy-shell dockside minimize`, for a key of your own.

## Folders

![The Downloads folder open as a grid, with Quick Look showing a picture beside it](screenshots/folder.webp)

Drag a folder from Files onto the dock to add it. Dockside starts with Downloads. If two folders share a name, their tips and the dock menu show enough of the path to tell them apart, such as **work/Reports** and **personal/Reports**.

| Do this | What happens |
| --- | --- |
| Click a folder on the dock | You see its files. |
| Click a file | It opens in its app. |
| Click a folder inside | You step into it. The path on top, <kbd>Backspace</kbd>, <kbd>Alt</kbd> <kbd>←</kbd> and the mouse’s back button return you to your place in the parent folder. |
| Use the arrow keys | Select a file. <kbd>Home</kbd> and <kbd>End</kbd> jump to the first and last files shown. <kbd>Page Up</kbd> and <kbd>Page Down</kbd> move a page. |
| Point at a file or select it and press <kbd>Space</kbd> | Quick Look follows the selection. Press <kbd>Space</kbd> or <kbd>Esc</kbd> to close it. In a grid or list you can also click **Quick Look**. |
| Scroll over a text preview | Read more of the excerpt. Hold <kbd>Ctrl</kbd> with <kbd>Page Up</kbd>, <kbd>Page Down</kbd>, <kbd>Home</kbd> or <kbd>End</kbd> to scroll it from the keyboard. |
| Press <kbd>Enter</kbd> | Open the file or step into the folder you selected with the keyboard. Go back with <kbd>Backspace</kbd> to pick up where you left off. |
| Press <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Open the current folder in Files. <kbd>Enter</kbd> alone does this too until you select a file with the keyboard. |
| Drag a file out | You can drop it on an app’s window or another folder. |
| Drop files on a folder on the dock | They are copied into it. If a name is taken, the copy gets a number. |
| Drag a folder off the dock | It leaves the dock. Your files stay where they are. |

If a different folder takes the destination’s place before you let go, drop again on the folder you want. Once a copy starts, you can take the folder off the dock. When dragging between two dock folders, pick up the file again if it changed during the drag.

Quick Look refreshes after you finish saving a file. It keeps your place when lines are appended. A note at the end of a long excerpt tells you when only the first 32 KiB are shown. To open a changed file with <kbd>Enter</kbd>, select it again.

When there’s no room beside the folder, Quick Look takes its place. You can still use the arrow keys to browse. Click **Close** or press <kbd>Esc</kbd> to return to the folder.

Right-click a folder to choose how it is sorted and shown.

- **Sort by** the date added, modified or created, the name or the kind.
- **Display as** a folder, or a stack of its three newest files.
- **View content as** a fan, a grid or a list. **Automatic** is a fan for up to ten files and a grid for more.

An open folder shows up to 120 files. **Open in Files** has them all. You can drop up to 1,024 files at once.

## The apps button

The first button opens the app launcher. That is Hatchway, Deck’s optional launcher, if you have it, or else Omarchy’s own. It can open the Omarchy menu instead, or be hidden. `omarchy-shell dockside apps` opens the launcher either way, and you can [give it a key](setup.md#a-key-for-the-launcher).

Drag the apps button toward another edge to move the dock. The outline shows how the row will fit there, even when the icons need to shrink. The dock leaves room for Omarchy’s bar.

Right-click the button or an empty part of the dock to choose an edge, turn smart hiding on or off, or open the settings.

## Hiding

**Smart** hides the dock when a window reaches the space the dock needs. A small window in a corner can leave the dock visible. If a floating window straddles two displays, each dock checks its own space. Omarchy’s Quake console counts while it’s open.

A fullscreen app hides the dock on its own display in every mode. Switching that display to another workspace brings the dock back under the usual hiding rules.

**Always** hides the dock until you need it, and **Off** keeps it there and gives it its own space. Rest the pointer on the edge of the screen to bring it back. You can also hold a file at the edge, then drag it onto a folder.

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

Use <kbd>↑</kbd> and <kbd>↓</kbd> to change pages and <kbd>Page Up</kbd> and <kbd>Page Down</kbd> to scroll within a page. <kbd>Tab</kbd> moves between controls. <kbd>Space</kbd> picks a choice or flips a switch. On a slider, <kbd>←</kbd> and <kbd>→</kbd> move one step, and <kbd>Home</kbd> and <kbd>End</kbd> jump to the minimum and maximum. <kbd>Esc</kbd> closes the settings.

The pictures on this page are of Dockside in Starship Dawn, with example windows and files.
