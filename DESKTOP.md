# Horizon Desktop

## Installation

Boot the original HorizonOS volume to open the wizard. Choose a writable managed HDD and review the disk address before pressing **Install**. Easy uses all available space for a single root volume. Manual needs a root mount at `/` and allows additional logical volumes. The HDD needs room for both file payloads and filesystem overhead.

The installer copies the source tree, verifies the files, writes the boot entry last, checks the firmware boot address and requests a restart. Existing `/init.lua` and `/.horizon` paths on the destination block installation. Unrelated files on the physical HDD are preserved outside the mounted desktop. Avoid disconnecting the disk during setup. A power loss can leave incomplete files that require inspection before retrying.

The HDD stores the boot entry in `/init.lua`, the mount table in `/.horizon/partitions`, setup choices in `/.horizon/settings` and data under `/.horizon/volumes/<id>`. Use `df` to see the logical volumes. Language and keyboard choices are recorded for later use.

## Launching the desktop

Run `startx` or `desktop` in Horizon Shell. Run `finder` to open a file browser immediately. Click **H** or press **Esc** to open the system menu. Choose **Log Out** to return to the same shell session.

## Desktop controls

- Click a Dock icon to launch, focus or restore its app. A dot marks an open app.
- Drag the title bar to move a window. The red, yellow and green buttons close, minimize and zoom. Click green again to restore the previous size.
- The global File, Edit, View and Go menus follow the focused window. Use the arrow keys and Enter in menus. Esc cancels a menu or dialog.
- In Settings, click a row to cycle through the options. **Save preferences** stores the wallpaper, appearance, startup choice and motion setting in `/.horizon-desktop` on the boot filesystem. Minimal starts in the shell and Desktop opens the desktop environment. Settings can override this after installation.
- The clock uses the environment's time when available and otherwise shows elapsed hours and minutes.

## Finder

Double-click or select a row and press Enter to open it. Backspace goes to the parent folder. The toolbar has back, forward, parent, view and new folder controls. Narrow windows put sidebar destinations in **Go**.

Right-click a file for actions. F2 renames, F5 refreshes, and Ctrl+C, Ctrl+X and Ctrl+V copy, cut and paste. Delete requests confirmation before moving a selection to `/.Trash`. To restore it, cut it in Trash and paste into a folder in Finder. Names already in use are rejected. A failed folder copy can leave a partial destination. The source stays in place.

## Editor and Terminal

The editor supports text files up to 16 KiB and 1,024 lines. Click to place the cursor, use the arrow keys to navigate and press Ctrl+S to save. Use **Save As** with an absolute path for a new copy. Opening another document prompts before discarding unsaved changes.

Terminal runs Horizon Shell commands with a separate working directory and command history. Type `exit` to close the window. Use Finder for removal inside the desktop. On an installed HDD, Terminal and Finder use the same mounted directories and logical partition quotas.

## Memory and recovery

HorizonOS keeps a soft reserve of one eighth of installed RAM, bounded between 24 and 128 KiB. This is a planning margin, not a separate allocation. The desktop checks for 32 KiB above that margin before starting and 16 KiB before opening a new app. When free memory falls, it drops optional drawing caches and closed-app code, pauses window animation and trims Terminal scrollback. Close unused windows to release more memory. Documents stay open.

The blue crash screen shows the failing stage and error. Press **Enter** after a desktop failure to return to the shell, **R** to restart or **S** to shut down. A fatal crash can lose unsaved work. Failures before the crash handler loads, a stopped virtual machine, complete memory exhaustion or an unavailable GPU can prevent the screen from appearing.

## Development

The desktop loads applications on demand. Its compositor clips repaints to damaged regions and skips the wallpaper for changes within the focused window. The gradient uses cached color tiles. When supported, the GPU draws into a private video buffer and presents finished regions. Without GPU buffers, HorizonOS composes small strips in RAM and writes finished color runs. When enough RAM is free, it also remembers the previous frame to skip unchanged cells.

From the boot volume directory, run the simulated desktop test with the following command.

```sh
nvim -i NONE -u NONE -l ../tests/desktop.lua
nvim -i NONE -u NONE -l ../tests/recovery.lua
nvim -i NONE -u NONE -l ../tests/install.lua
```

The test supplies an in-memory filesystem, keyboard and mouse signals, and a bounds-checking display. Check colors, font glyphs, hardware memory use and animation timing separately in Ocelot.
