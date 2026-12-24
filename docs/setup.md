# Set up Dockside

How to install Dockside, choose what happens to Omarchy’s own dock, give the launcher a key, update Dockside and remove it.

## Install

You need Omarchy 4. Dockside isn’t published yet, so install it from a checkout of this repository. Run this in the checkout.

```sh
omarchy plugin add "$PWD" --enable
```

Omarchy makes its own copy of what is committed there, so changes you haven’t committed are left out. There is nothing to build, and no other program to install.

## Update

Keep the checkout in place. Pull or commit the changes there, then run

```sh
omarchy plugin update starbay.dockside
omarchy restart shell
```

Don’t skip the restart. Until then the old version keeps running, and what you open for the first time, such as the settings, may not work. If you update all plugins at once, a notification reminds you, and a click on it restarts the shell.

## Omarchy’s own dock

Omarchy has a dock too. The first time Dockside runs next to it, a welcome dialog asks what to do with it. You can change your mind later under **Settings → Behavior → Omarchy dock**.

| In the dialog | In the settings | What it does |
| --- | --- | --- |
| **Turn it off** | **Off** | Turns off the `omarchy.dock` plugin, so only Dockside shows. <kbd>Super</kbd> <kbd>M</kbd> and the **−** button in title bars minimize windows to Dockside. |
| **Hide it** | **Hidden** | Hides Omarchy’s dock and leaves its plugin running. Omarchy brings minimized windows back, and turns off <kbd>Super</kbd> <kbd>M</kbd> and **−** while its dock is hidden. |
| **Keep both** | **Visible** | Changes nothing. |

You can always minimize a window from its app’s menu in Dockside.

If you turned off Omarchy’s plugin yourself while its dock was hidden, **Enable minimizing** on the same page makes <kbd>Super</kbd> <kbd>M</kbd> and **−** work again.

To hide Omarchy’s dock without being asked, for example when you set up a new computer, put `"onboardingHideDock": true` in `~/.config/dockside/config.json` before Dockside runs for the first time.

## A key for the launcher

Omarchy opens its menu with <kbd>Super</kbd> <kbd>Space</kbd> and the app launcher with <kbd>Super</kbd> <kbd>Alt</kbd> <kbd>Space</kbd>. The second one belongs to Omarchy’s dock, so it stops working when you turn off that plugin. Dockside never changes your keys. To take that key over, do this.

1. Choose **Settings → Behavior → Launcher shortcut → Copy binding**, or copy this line.

   ```lua
   o.rebind("SUPER + ALT + SPACE", "Dockside apps", hl.dsp.global("dockside:apps"))
   ```

2. Paste it at the end of `~/.config/hypr/bindings.lua`.
3. Run `hyprctl reload`.

To undo it, delete the line and run `hyprctl reload` again. If Hatchway has a key of its own, you don’t need this.

## Remove

First set **Settings → Behavior → Omarchy dock** back to **Visible**, so that Omarchy’s own dock returns as it was. Then run

```sh
omarchy plugin remove starbay.dockside
```

This leaves two folders, which you can delete.

| Folder | What is in it |
| --- | --- |
| `~/.config/dockside` | Your settings |
| `~/.cache/dockside` | Small previews of files, and the icons of a set chosen for the dock alone |

If you added a [key for the launcher](#a-key-for-the-launcher) or [hooks for an agent](agent-badges.md#other-agents-and-other-terminals), remove those too.

To turn Dockside off without removing it, show Omarchy’s dock again in the same way first. Then run

```sh
omarchy plugin disable starbay.dockside
```

With both docks off, nothing shows your minimized windows. They are still there. To get them back, turn Dockside on again, or Omarchy’s dock.

```sh
omarchy plugin enable omarchy.dock
omarchy dock visibility first-app
```

## What it uses

Everything Dockside needs comes with Omarchy. It runs inside Omarchy’s shell, and starts another program only when there is something to do.

| For | It runs |
| --- | --- |
| Finding icons and copying files into a folder | Bash |
| Listing a folder, making previews and finding coding agents | Python, with nothing beyond its standard library |
| Pictures of images and videos | `vipsthumbnail` and `ffmpegthumbnailer` |
| Starting apps and opening files | `uwsm-app` and `xdg-open` |
