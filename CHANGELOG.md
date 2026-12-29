# Changelog

What changed in Dockside, newest first.

## Unreleased

- Press Escape to cancel dragging a dock icon, moving a workspace or changing the dock’s edge. Keep shortcuts in place when a window interrupts a drag, and cancel a drop if a disappearing app or resizing bar shifts its destination.
- Keep the insertion line in sync when dragging from Omarchy’s app grid. Reordering a full row keeps the moved app visible, and dropping next to itself leaves running apps in their saved places.
- Catch quick folder drops on slow drives. Skip a copy if another folder takes the target’s place or a file dragged between dock folders changes during the copy.
- Release the keyboard when you leave a menu or folder by clicking another dock icon or opening the launcher.
- Keep a preview open when you return to its workspace. Cancel a workspace drag if its windows change under the pointer.
- Tell same-named folders apart by their paths in the dock’s tooltips and menus.
- Keep folded stacks in place as more windows join them and let a slow click finish before they unfold. On short edges, leave room to pick an app when you open a stack.
- Open **»** on the current app when it’s in the list. A check mark follows focus without moving the selection. Scrolling with the wheel or touchpad clears the selection so Enter can’t run a command off screen.
- Keep a smart dock visible when a window only reaches a distant corner. A floating window spanning displays can hide either dock where it overlaps.
- Preview the size of the dock on its new edge as you drag the apps button. Keep the row clear of Omarchy’s bar when switching hiding modes.
- Follow the new screen edges when you rotate, scale or move a display. Keep apps reachable when you unplug one. Restore the dock when a display leaves a fullscreen workspace without taking focus.
- Keep the dock open while you hold a file at the edge. A right click during a drag no longer leaves an icon, workspace or dock stuck to the pointer.
- Scroll the welcome message and its buttons together on short displays.
- Fit Quick Look on small screens and refresh the preview when you save a file. Scroll through wrapped text with the wheel or Ctrl+Page Up and Ctrl+Page Down.
- Keep the selected file when crossing other rows to reach Quick Look. Keep the current folder visible in deep paths, restore your scroll position on the way back and ignore accidental Enter presses while loading.
- Open the whole dock from the keyboard with `omarchy-shell dockside menu`. In that list or **»**, use Right, Menu or Shift+F10 for an item’s menu and Left or Escape to go back without losing your place.
- Close Omarchy’s app grid immediately on a second shortcut. A delayed launcher reply can no longer cover a menu, folder or settings page you just opened.
- Keep Settings in focus when a previous popup disappears. Fit the sidebar on shorter screens, scroll with Page Up and Page Down, and distinguish settings choices and same-named folders for screen readers.
- Browse folders with the arrow keys, preview a file with Space and open it with Enter. Keep your place when a download arrives, the grid resizes or you return from a subfolder.
- Update pin and smart hiding check marks while a menu is open. Dismiss the menu if another folder takes its place or the dock loses its last item.
- Trim unused drawing space around menus while leaving room to switch between dock icons.
- Drop queued updates when a display disconnects or a minimized window’s preview closes.
- Drag an app to **+** after the last workspace to give its windows a new workspace on that display.
- Keep up with rapid clicks on an app with several windows. Drag only the windows picked up, even if another one opens before the drop.
- Scroll over a workspace number to cycle through its windows. Dismiss its live preview as soon as that workspace comes to the front.
- Keep the focus mark current in window menus. Dismiss a menu when its windows or the destination for **Restore here** change.
- Open empty workspace slots on the display where you chose them. Honor quick switches back to the previous workspace.
- Follow windows when a workspace moves between displays. Brackets distinguish a visiting workspace from a local one with the same number.
- Restore a minimized window to its original display even if its workspace has closed.
- Show launch progress on the right icon when Terminal or Browser groups several apps. Clear the dot when the requested app opens.
- Navigate long menus with Home, End, Page Up and Page Down. Give assistive tools named actions for workspace numbers, app icons, folders and minimized windows.
- Keep apps from Omarchy’s app grid, middle-click to launch another window, and drag the apps button to move the dock.
- Show a dot while an app starts or opens another window. Refresh icons that were still loading when the theme changed.
- Group terminal and browser windows under their generic launchers when pinned. Switching tiled windows preserves their keyboard order.
- Drop stale scratchpad icons and release the space of an empty dock. Close popups and pause agent scans when a lock is reported.
- Reject copies of a folder into itself or its descendants. Cancel a click when a file is replaced under the pointer.
- Reuse icons when switching workspaces, defer layout while hidden and skip process scans for short-lived windows. Reduce work for folders in the overflow menu.
- Compare CPU time and frame counts with Omarchy’s dock both out and hidden by tiled windows.
- Reuse workspace number layouts and decoded icons across workspace changes. Group bursts of T3 Code updates and keep its database reader out of ordinary terminal scans.
- Keep unaffected workspace rows when windows change, center the focus mark with less layout work and run drag fades, launch pulses and attention glows on the render thread.
- Check idle terminals without repeatedly starting Python. Test full-motion switching, display reconnection and waking with a popup open.
- Cache folded icon stacks at whole display scales and let their badges and bounce animate independently. Avoid drawing a separate focus change just before folding a workspace.
- Reduce the area drawn around docks and workspace previews while preserving the full workspace lift. Keep the right name visible when moving directly between icons.
- Reuse the open-width calculation across folds and keep dividers aligned at fractional scales.
- Retire unused icon lookups, share process discovery with the T3 reader and check idle terminals with fewer helper processes.
- Compare saved CPU measurements, test motion at 60, 120 and 144 Hz, and exercise long sessions with window, folder and badge changes.
- Keep workspace fades in sync through quick reversals. Run hover scaling and window picture fades on the render thread and draw less empty space around horizontal docks at whole display scales.
- Release idle folder readers, completed scan snapshots and thumbnail command arguments. Check active rendering and frame timing across builds and compare hover animations with Omarchy’s dock.
- Run each attention glow, waiting badge and launch dot pulse as a single sine cycle. Keep the ordinary hover glow steady while an icon bounces.
- Release the model of a large folded app row and discard the full folder scan after reading it. Reuse hook badges when unrelated windows open or close.
- Stop retaining bindings when badges, menus, workspace previews and folders close. Measure live QML allocations after cleanup and report helper CPU time separately.
- Trim unused space from cached workspace stacks and skip corner masks for hidden minimized windows. Keep thumbnail results with the folders using them and release completed icon lookups.
- Check hover and attention animations alongside focus and folding at 60, 120 and 144 Hz. Track process and graphics memory through repeated visits to folders, previews and menus.
- Skip drawing app cells beyond a workspace fold and avoid clipping enlarged icons with verified transparent edges on high-density displays. Settle workspace changes while the dock is hidden.
- Report CPU time and voluntary context switches by thread name and compare selected graphics workers across builds.
- Keep folder stacks loaded across unrelated settings changes and dock turns. Batch icon-set redraws and lookups of original app icons.
- Check idle terminals with several tabs and recheck them on reveal without starting Python when possible. Use T3 Code’s run index to find the latest status for each visible thread.
- Move single focus marks and icon lifts on the render thread when possible. Reuse workspace numbers and layout marks together during folds at whole display scales.
- Measure CPU per frame at both 2× and 1.5× scaling. Check lift timing, bounce height, pauses and the return to rest after interrupted animations.
- Trim the transparent margins of folded icon stacks. Reduce space reserved for side labels when all workspaces can open without overflow.
- Reuse the idle scanner’s file handle and look up each terminal’s task directory once. Measure individual scans, helper CPU peaks and GPU time per frame.
- Cancel pending icon cleanup when its workspace disappears during an animation.
- Reuse the dock card while a single app pulses for attention. Keep the glow, icon and window marks together and leave the click target in place.
- Reuse the card, shadow and untouched icons while apps zoom or lift. Keep neighboring icons moving together when the pointer changes direction, and skip redundant checks while workspaces fold.
- Build only the app icons that fit, size short menus to their rows and share one corner mask across minimized cards. Run minimized card lifts and folder fan zooms on the render thread.
- Skip preview lookups during quick pointer sweeps, reduce repeated window searches and bound memory while sorting large folders by date. Exercise full motion with 108 windows on two displays and a 10,000-file folder.
- Release blur when the last popup closes so reopening a folder after cleanup needs less CPU. Keep the overlay available for quick reopens and restore blur with the next popup.
- Draw less empty space around workspace previews, folder grids and lists. Skip artwork outside a preview while keeping badges that reach into view.
- Reuse the dock and its shadow during a single attention bounce or pulse. Check popup frame timing, GPU time per swap and memory after repeated window launches.

## 0.1.1

24 December 2026.

- Edits to the settings file count at once on a fresh install too. Before, the dock could miss them until it saved a setting itself or started again.

## 0.1.0

24 December 2026. The first version.

- Your open apps, grouped by workspace. The workspace you are on is open and the others fold.
- Live previews of the other workspaces.
- Drag a workspace’s number to move it with its windows and layout.
- Keep the apps you use a lot at the front of the dock.
- Minimized windows as small pictures at the end of the dock.
- Folders as an icon or a stack, with a fan, a grid, a list and Quick Look.
- Badges for coding agents and T3 Code.
- Settings for the look, the icons, the edge and hiding, in English and Polish.
