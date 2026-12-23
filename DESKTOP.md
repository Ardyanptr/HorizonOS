# Horizon Desktop

## Installation

Boot the original HorizonOS volume to open the wizard. Choose a writable managed HDD and review the disk address before pressing **Install**. Easy uses all available space for a single root volume. Manual needs a root mount at `/` and allows additional logical volumes. The HDD needs room for both file payloads and filesystem overhead.

The installer copies the source tree, verifies the files, writes the boot entry last, checks the firmware boot address and requests a restart. Existing `/init.lua` and `/.horizon` paths on the destination block installation. Unrelated files on the physical HDD are preserved outside the mounted desktop. Avoid disconnecting the disk during setup. A power loss can leave incomplete files that require inspection before retrying.

The HDD stores the boot entry in `/init.lua`, the mount table in `/.horizon/partitions`, setup choices in `/.horizon/settings` and data under `/.horizon/volumes/<id>`. Use `df` to see the logical volumes. Language and keyboard choices are recorded for later use.

## Launching the desktop

Run `startx` or `desktop` in Horizon Shell. Run `finder` to open a file browser immediately. Click **H** or press **Esc** to open the system menu. Choose **Log Out** to return to the same shell session.

## Desktop controls

- Use **Start** on the bottom taskbar to open apps. Finder, Terminal and Browser stay pinned. Click a running app to focus or restore it, or click the active task to minimize it.
- Drag the title bar to move a window. The red, yellow and green buttons close, minimize and zoom. Click green again to restore the previous size.
- The global File, Edit, View and Go menus follow the focused window. Use the arrow keys and Enter in menus. Esc cancels a menu or dialog.
- In Settings, click a row to cycle through the options. **Save preferences** stores the wallpaper, appearance, startup choice and motion setting in `/.horizon-desktop` on the boot filesystem. Minimal starts in the shell and Desktop opens the desktop environment. Settings can override this after installation.
- The clock uses the environment's time when available and otherwise shows elapsed hours and minutes.

## Settings

Use **Start > Settings**. Click **General** or **Hardware**, or press Tab to switch pages. The arrow keys and Enter select and change values. Click **Save** or press Ctrl+S to keep changes. Older preferences are read automatically.

- **Low power** uses a solid background and pauses opening animations. It reduces window drag updates, network polling and status refreshes. Your preferred wallpaper and animation settings return when you turn it off.
- **Hardware** shows resolution, current renderer, free memory and Internet Card status. Click a readout to refresh it. Internet access controls Browser and Store requests, including pending downloads. The renderer can use automatic GPU buffering with fallback, or software only. Save and reopen the desktop for renderer changes.

## Finder

Double-click or select a row and press Enter to open it. Backspace goes to the parent folder. The toolbar has back, forward, parent, view and new folder controls. Narrow windows put sidebar destinations in **Go**.

Right-click a file for actions. F2 renames, F5 refreshes, and Ctrl+C, Ctrl+X and Ctrl+V copy, cut and paste. Delete requests confirmation before moving a selection to `/.Trash`. To restore it, cut it in Trash and paste into a folder in Finder. Names already in use are rejected. A failed folder copy can leave a partial destination. The source stays in place.

### Running Lua

Double-click a Lua file or select it and press Enter. Confirm **Run** only for a script you trust. Right-click and choose **Edit source** to inspect the file. The Lua window displays printed output, a return value or an error. It also supports the interactive app format described below. Opening a second script replaces the first in that window.

The runner shares the Store's limited environment and the 16 KiB file limit. Scripts can use basic Lua functions and print, without raw filesystem or hardware access. It is not an isolated process. A runaway script can still stall the desktop.

## Sheets and Paint

Open **Sheets** or **Paint** from Start, or double-click a CSV or PPM document in Finder. Both apps keep up to 48 document states in RAM. Use Ctrl+Z to undo, Ctrl+Y to redo and Ctrl+S to save. File > Save As creates a new file. Documents can be up to 64 KiB.

**Sheets** supports 26 columns and 256 rows. Choose a cell with the mouse or arrow keys and press Enter to edit. Typing starts a replacement. Delete clears a cell. The formula bar shows the original text, and the grid shows the result. Try `=A1*B1` or `=SUM(C1:C12)`. Supported operations include one binary arithmetic operation, SUM, COUNT, AVG, AVERAGE, MIN and MAX. The CSV stores the formulas.

**Paint** starts with a 32 by 16 canvas. Select a swatch, then click or drag to draw. Right-drag erases to white. Use arrow keys or the mouse wheel to pan. Paint opens and saves plain P3 PPM images up to 64 by 48 pixels. Each stroke is one undo step.

## Editor and Terminal

The editor supports text files up to 16 KiB and 1,024 lines. Click to place the cursor, use the arrow keys to navigate and press Ctrl+S to save. Use **Save As** with an absolute path for a new copy. Opening another document prompts before discarding unsaved changes.

Terminal runs Horizon Shell commands with a separate working directory and command history. Type `exit` to close the window. Use Finder for removal inside the desktop. On an installed HDD, Terminal and Finder use the same mounted directories and logical partition quotas.

## Browser and Store

Install an OpenComputers Internet Card and enable HTTP in its environment. Both apps use the card's HTTP API. They can open offline, and Store can run local applications without a card.

Open **Browser** from the taskbar, or run `browser example.org` in Shell. Type or paste a URL and press Enter. The browser defaults to HTTPS, reads text and simple HTML, and follows links. Click a link or use Tab and Enter. Use the wheel or arrow keys to scroll. The toolbar includes back, forward, reload and stop. Ctrl+L clears the address. F5 reloads. JavaScript, images, forms, cookies and interactive logins are unsupported. Responses are limited to 64 KiB and the viewer displays up to 800 rows.

Open **Store** or type `store`. Choose **+ URL**, paste a direct HTTPS address for a raw Lua file, confirm its name and choose **Install**. Source files are limited to 16 KiB. Both download limits can be lower when free RAM is low. The Store checks syntax and never starts a download automatically as an app. Select **Source** to inspect the file. **Run** requires confirmation. Backspace returns from an app to the list. **Remove** moves the file to Trash.

Only run code from authors you trust. A syntax check cannot establish trust. Apps run in the desktop's Lua VM with a limited environment and can still hang the desktop or exhaust memory.

### Adding your own app

Save a single Lua file under `/home/Apps`, for example `/home/Apps/Hello.lua`. Use letters, numbers, hyphens or underscores in the name. Choose **File > Refresh apps** in Store. To distribute an app, share an HTTPS URL serving the file itself.

```lua
return {
    draw = function(view, theme)
        view.text(2, 2, "Hello, Horizon!", theme.accent)
    end
}
```

The app table must supply `draw(view, theme)`. Optional `key(char, code)` and `touch(x, y, button)` callbacks handle input. The view exposes `w`, `h`, `text(x, y, message, foreground, background)` and `fill(x, y, width, height, color)`. Coordinates start at 1. Drawing can be repeated for several screen regions, so change app state in input callbacks. See `/home/Apps/Counter.lua` for an interactive example.

## Memory and recovery

HorizonOS keeps a soft reserve of one eighth of installed RAM, bounded between 24 and 128 KiB. This is a planning margin, not a separate allocation. App launches do not require a free-memory check. When free memory falls, it drops optional drawing caches and closed-app code, pauses window animation and trims Terminal scrollback. Close unused windows to release more memory. Documents stay open.

The blue crash screen shows the failing stage and error. Press **Enter** after a desktop failure to return to the shell, **R** to restart or **S** to shut down. A fatal crash can lose unsaved work. Failures before the crash handler loads, a stopped virtual machine, complete memory exhaustion or an unavailable GPU can prevent the screen from appearing.

## Development

The desktop loads applications on demand. Its compositor clips repaints to damaged regions and skips the wallpaper for changes within the focused window. The gradient uses cached color tiles. When supported, the GPU draws into a private video buffer and presents finished regions. Without GPU buffers, HorizonOS composes small strips in RAM and writes finished color runs. When enough RAM is free, it also remembers the previous frame to skip unchanged cells.

From the boot volume directory, run the simulated desktop test with the following command.

```sh
nvim -i NONE -u NONE -l ../tests/desktop.lua
nvim -i NONE -u NONE -l ../tests/recovery.lua
nvim -i NONE -u NONE -l ../tests/install.lua
nvim -i NONE -u NONE -l ../tests/internet.lua
```

The test supplies an in-memory filesystem, keyboard and mouse signals, and a bounds-checking display. Check colors, font glyphs, hardware memory use and animation timing separately in Ocelot.
