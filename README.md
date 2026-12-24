<h1 align="center">
  <img src="branding/cover.svg" width="100%" alt="Dockside for Deck. Your dock. Everything in its place. Beside the words, the sun rises behind a pier with three posts along its edge.">
</h1>

<p align="center">
  <a href="#try-it">Try it</a> &nbsp; ✦ &nbsp;
  <a href="#things-to-do">Things to do</a> &nbsp; ✦ &nbsp;
  <a href="#make-it-yours">Make it yours</a> &nbsp; ✦ &nbsp;
  <a href="#what-it-looks-at">What it looks at</a> &nbsp; ✦ &nbsp;
  <a href="#guides">Guides</a>
</p>

<p align="center">
  <em>Which workspace did you leave that window on?</em>
</p>

**Dockside for Deck** shows you. It is an optional dock for
[Deck](https://deck.starbayhq.com/) that groups your open apps by workspace. The
workspace you are on is open, and the others fold into small stacks beside it.
Point at one to see it live, and click a window to go to it.

It runs inside [Omarchy](https://omarchy.org/)’s own shell and follows your
theme. Your settings are in one file on your computer.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/dock-dawn.png">
  <img src="docs/screenshots/dock-day.png" width="100%" alt="Dockside with five workspaces in a row. Workspace 3 is open and shows three apps. The others are folded.">
</picture>

<p align="center">
  <sub>Dockside in Starship Dawn or Starship Day, with example apps. This page shows the one that matches your GitHub theme.</sub>
</p>

## Try it

You need Omarchy 4.

```sh
omarchy plugin add https://github.com/starbayhq/dockside.git --enable
```

1. Run that in a terminal. The dock appears at the bottom of the screen.
2. In the welcome dialog, choose what happens to [Omarchy’s own dock](docs/setup.md#omarchys-own-dock).
3. Right-click an app you use a lot and choose **Keep in dock**.
4. Right-click an empty part of the dock and choose **Dockside settings** to change the rest.

<details>
<summary>Remove it</summary>

First set **Settings → Behavior → Omarchy dock** back to **Visible**, so that
Omarchy’s own dock returns. Then run

```sh
omarchy plugin remove starbay.dockside
```

Your settings stay on disk. [What to delete](docs/setup.md#remove)

</details>

## Things to do

| Do this | What happens |
| --- | --- |
| Point at a folded workspace | It opens out, and you see its windows live. Click one to go to it. |
| Drag an app onto another workspace | Its windows move there. |
| Drag a workspace’s number | Its windows and layout move with it, and the other workspaces make room. |
| Right-click an app and choose **Keep in dock** | When it isn’t open, it waits at the front of the dock on every workspace. A click starts it. |
| Right-click an app and choose **Minimize** | Its window becomes a small picture at the end of the dock. Click it to bring the window back. |
| Drag a folder onto the dock | It gets a place there, as an icon or a stack of its newest files. |
| Drop files on that folder | They are copied into it. |
| Open a folder, point at a file and press <kbd>Space</kbd> | You see a preview. |
| Run a coding agent in a terminal | Its icon appears on the terminal. A badge can show that it is working, waiting for you or done. |

[Everything Dockside can do →](docs/using-dockside.md)

## Make it yours

- **Put it on any edge** of the screen, and let it hide when a window needs the room.
- **Keep folders in it**, as a fan of recent files, a grid or a list.
- **Give it its own icons**, or let it use the set you chose in Omarchy.
- **Change how it looks**: its size, spacing, background, blur and corners.

The interface is in English and Polish. [Edit the settings file →](docs/settings.md)

## What it looks at

Dockside has no account and no telemetry, and it never goes online.

It looks at more than your windows, to show what your coding agents are doing.
It checks which programs run in your terminals and reads the state of your
threads from T3 Code’s database. You can turn both off under **Icons** in the
settings. It lists the folders you put on the dock, and keeps small previews of
their files on your computer.

## Guides

| Guide | Read it to |
| --- | --- |
| [Setup](docs/setup.md) | Install, update and remove Dockside, or open the app launcher with a key |
| [Using Dockside](docs/using-dockside.md) | Learn the workspaces, kept apps, minimized windows and folders |
| [Settings](docs/settings.md) | Edit the settings file |
| [Agent badges](docs/agent-badges.md) | See what your coding agents are doing |
| [Concept](docs/concept.md) | See why the dock works this way and what may come next |
| [Development](docs/development.md) | Find your way in the code, run the tests or translate Dockside |
| [Changelog](CHANGELOG.md) | See what changed |

## Part of Starbay

Dockside is part of [**Deck**](https://deck.starbayhq.com/), a personal Linux
workstation built on Omarchy. Deck installs it turned off, and
`./enable.sh dockside` in the Deck folder turns it on.

[Starbay](https://www.starbayhq.com/) is a home for independent, open-source
projects for personal computing, developer productivity and AI. Its other
projects are [**Outpost**](https://outpost.starbayhq.com/), your always-on
server, [**Pilot**](https://pilot.starbayhq.com/), your AI agent, and
[**Logbook**](https://logbook.starbayhq.com/), your notebook.

## License

Dockside is available under the [MIT License](LICENSE). It doesn’t cover the
Starbay and Dockside names and logos.

Ready? [Try it ↑](#try-it)
