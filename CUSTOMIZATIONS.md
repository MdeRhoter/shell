# Caelestia Shell — Custom Fork Reference

## Overview

This is a personal fork of [caelestia-dots/shell](https://github.com/caelestia-dots/shell) with custom bar components.

| Item | Value |
|---|---|
| Fork | https://github.com/MdeRhoter/shell |
| Upstream | https://github.com/caelestia-dots/shell |
| Local path | `~/.config/quickshell/caelestia` |
| Working branch | `custom-workspace-name` |

The shell is started via a Hyprland keybinding that explicitly uses the local fork:
```
qs -p ~/.config/quickshell/caelestia/shell.qml
```

---

## How the configuration system works

Bar entries are driven by **`~/.config/caelestia/shell.json`** (`bar.entries`), not by the C++ defaults in `plugin/src/Caelestia/Config/barconfig.hpp`. When `shell.json` has an `entries` array, it fully replaces the C++ defaults. This means:

- Adding a new bar entry only requires editing `shell.json` — no plugin rebuild needed.
- `barconfig.hpp` is kept in sync as documentation and for fresh installs (before the user saves from Control Center), but has no effect on a machine where `shell.json` already defines entries.
- New QML files (services, components, popouts) are picked up automatically by Quickshell's file watcher (`settings.watchFiles: true`). A plugin rebuild is **only** needed when changing C++ config types (i.e. `barconfig.hpp`).

---

## Custom bar components

Both components follow the same integration pattern as upstream bar components:
1. A `services/` singleton provides data.
2. A `modules/bar/components/` file renders the bar pill.
3. A `modules/bar/popouts/` file renders the fly-out shown on hover.
4. `modules/bar/Bar.qml` routes hover events (`checkPopout`) and declares a `DelegateChoice`.
5. `modules/bar/popouts/Content.qml` registers the named `Popout`.
6. `shell.json` and `barconfig.hpp` both list the entry ID.

### WorkspaceName

Shows the active workspace **group** (W / M / P) based on waybar-style grouping:

| Letter | Workspaces |
|---|---|
| W | 1–3 (Work) |
| M | 4–6 (Music) |
| P | 7–9 (Personal) |

When windows are in `special:magic`, a count badge appears below the group letter. The fly-out lists those windows (`ClassName: Title`). Clicking toggles the special workspace.
**Files:**
- `modules/bar/components/WorkspaceName.qml` — bar component
- `modules/bar/popouts/WorkspaceInfo.qml` — fly-out content
- `services/WorkspaceNameConfig.qml` — configurable singleton (groups, labels, special workspace name)
**Optional config:** `~/.config/caelestia/workspacename.json` overrides defaults at runtime without touching QML:
```json
{
  "grouping": {
    "enabled": true,
    "groups":     [{"from": 1, "to": 3, "label": "W"}, {"from": 4, "to": 6, "label": "M"}, {"from": 7, "to": 9, "label": "P"}],
    "groupNames": [{"from": 1, "to": 3, "name": "Work (1–3)"},  {"from": 4, "to": 6, "name": "Music (4–6)"},  {"from": 7, "to": 9, "name": "Personal (7–9)"}]
  },
  "showIcon": true,
  "showSpecialCount": true,
  "specialWorkspace": "magic"
}

**Data source:** `Quickshell.Hyprland` (Hypr service, no custom singleton needed)

---

### PendingUpdates

Shows a `system_update` icon (highlighted when updates are available) with the pending package count below. The fly-out lists each package as `name  oldVer → newVer`, with AUR packages marked `(AUR)`. Clicking launches `garuda-update` in the configured terminal.

**Files:**
- `services/Updates.qml` — singleton; runs `checkupdates` on startup and every hour. Checks the exit code (0 = updates, 2 = none, anything else = error) and puts failures in `Updates.error`, so a broken repo (such as a rotated signing key) shows as an error instead of "up to date". Also runs `yay -Qua` in parallel, because `checkupdates` only covers the sync repos and AUR packages fell behind unseen (brave-bin was four releases behind on 2026-12-13). `yay -Qua` exits 1 with no output when nothing is outdated, so it only counts as failed when it exits non-zero and also writes to stderr. An AUR failure goes into `Updates.aurError` and is shown as a warning above the repo list, which stays visible
- `modules/bar/components/PendingUpdates.qml` — bar component
- `modules/bar/popouts/UpdatesInfo.qml` — fly-out content

**Dependencies:** `checkupdates` from `pacman-contrib` (already installed on Garuda), and `yay` for the AUR check (without it, the AUR check reports an error)

**Click action:**
```qml
Quickshell.execDetached([...GlobalConfig.general.apps.terminal, "-e", "garuda-update"])
```
Uses the terminal configured in `shell.json` → `general.apps.terminal` (currently `footclient`).

---

## Bar entry order (shell.json)

```
logo → workspaces → workspaceName → pendingUpdates → spacer →
activeWindow → spacer → tray → clock → statusIcons → power
```

---

## Network: Caelestia popout only, no nm-applet (both machines)

Until 2026-11-22 the bar showed **two** network icons:

- **Top, in the tray:** `nm-applet --indicator`, NetworkManager's own applet. Caelestia draws its menu with the generic tray-menu popout, and it was unusable: it closed when the pointer left on a diagonal and folded back while you navigated. The shell keeps a tray menu open only while a submenu is open, and nm-applet rebuilds its whole menu whenever the Wi-Fi list changes, which throws away any open submenu.
- **Bottom, above battery/Bluetooth:** Caelestia's own `StatusIcons` network icon with `modules/bar/popouts/Network.qml`. It's stable, but it had no way to reach the advanced options.

**Decision:** keep Caelestia's popout and retire nm-applet.

- The popout now has an **Open settings** button (commit `d630444a`, same pattern as the Bluetooth popout). It calls `popouts.detachRequested("network")`, which opens the Nexus **Network** page: saved networks, forget, autoconnect, hidden networks, connection details and VPN providers. `Wrapper.qml` already mapped `"network"` to that page; only the button was missing.
- nm-applet's autostart is commented out in `~/.config/hypr/hyprland.lua`. **That file is not in this repo, so make the edit on each machine by hand:**

  ```lua
  -- hl.exec_cmd("nm-applet --indicator")                       -- replaced by the Caelestia network popout (2026-11-22)
  ```

  Then run `pkill nm-applet`, or log in again. `/etc/xdg/autostart/nm-applet.desktop` also exists, but Hyprland does not run XDG autostart entries, so leave it alone.
- Keep the `nm-connection-editor` package (a separate package from `network-manager-applet`): it covers anything the Nexus page cannot do. `network-manager-applet` can stay installed too; it does nothing while it isn't started.

**What nm-applet did that nothing does now:** it was NetworkManager's *secret agent*. When NetworkManager itself needs a password (an auto-connect whose saved key has changed), nothing prompts any more; the auto-connect just fails. Reconnect from the popout, which asks for the password itself. That is acceptable here: every saved Wi-Fi profile uses a plain password or none (no WPA2-Enterprise/802.1x), and there are no NetworkManager VPN profiles (Caelestia's VPN toggle uses its own providers). If that ever changes, revisit this.

**Symptom it came back:** a second network icon in the tray. Check `pgrep -af nm-applet` to see what started it.

---

## Locking workflow
Session locking is handled by **Caelestia's built-in `WlSessionLock`** (in `modules/lock/Lock.qml`), not by a separate hyprlock process. All lock/unlock operations go through Quickshell IPC.
**`lock_cmd = qs ipc -p ~/.config/quickshell/caelestia/shell.qml call lock lock`**
Triggered by hypridle when the session should be locked. Calls Caelestia's IPC `lock` target directly. The `ext_session_lock_v1` protocol handles the case where the session is already locked — a second call is a no-op. No `pidof` guard needed and no zombie processes possible since there is no separate locker binary.
**`before_sleep_cmd`** uses the same IPC call — if the session was already locked by the idle timer this is a no-op, if not it locks before the system suspends.
**`after_sleep_cmd = ~/.config/hypr/scripts/resume-lock.sh`**
Also called by hypridle's `on-resume` for the 900 s display-off listener. Both paths can crash Caelestia: `wlopm --on` triggers a brief HDMI re-enumeration (even with direct HDMI, the monitors redo the handshake on power-up) which hits a Quickshell bug — `WlrLayershell::~WlrLayershell()` crashes in `ProxyWindowContentItem` when outputs are momentarily removed. Caelestia restarts via `Restart=on-failure`; `resume-lock.sh` polls `qs ipc call lock isLocked` in a loop (up to 15 s) until the IPC responds, then re-locks. A plain `systemctl is-active` check is insufficient — Quickshell uses a supervisor + rendering subprocess architecture; the supervisor never dies on a crash, so `is-active` passes immediately while the renderer is still mid-restart, causing the re-lock call to fail silently.
**Lock keybind** (`Super+Ctrl+L`) uses only `global caelestia:lock` — a duplicate `exec loginctl lock-session` bind on the same key sends two Lock signals per keypress, causing double invocations.
**`misc:allow_session_lock_restore = true`** — safety net for the brief window between Caelestia crashing and restarting: Hyprland shows a "locker died" info screen rather than an unlocked desktop. Caelestia re-creates lock surfaces when it restarts and `resume-lock.sh` re-locks via IPC.

Set in the `misc = { … }` block of `~/.config/hypr/hyprland.lua`. Confirm with `hyprctl getoption misc:allow_session_lock_restore` → `bool: true / set: true`.

> **History:** until 2026-08-07 this was documented here but never actually configured — the option was absent from the old `hyprland.conf` too, so it was never applied rather than dropped by the Lua migration. It reported `set: false` for as long as that note existed, leaving the crash window unprotected. Re-check the live value after Hyprland upgrades rather than trusting this paragraph.

**`session.commands.logout` must exit the compositor, not terminate the logind session.**
Keep it as `["hyprctl", "dispatch", "hl.dsp.exit()"]` in `~/.config/caelestia/shell.json`.

> ⚠️ **Do not "simplify" this to Caelestia's built-in `logout` token** (or `loginctl
> terminate-session`, or `SessionManager.logout()`). Those call
> `org.freedesktop.login1.Session.Terminate`, which SIGTERMs every process in
> `session-N.scope` — and under SDDM the **session leader in that scope is `sddm-helper`
> itself** (`loginctl show-session` → `Leader=975`, pid 975 = `sddm-helper`). Killing it
> makes SDDM log
>
> ```
> Auth: sddm-helper (--start /usr/bin/start-hyprland --user martijn) crashed (exit code 1)
> Authentication error: SDDM::Auth::ERROR_INTERNAL "Process crashed"
> ```
>
> classify the logout as a crash, and never run its show-the-greeter path. Its original Xorg
> stays up on vt2 with `-noreset -background none`, so you get **a bare cursor on a black
> screen and no login prompt**. Recovery: switch to a TTY (`Ctrl+Alt+F3`) and
> `sudo systemctl restart sddm`. Confirmed the hard way on 2026-08-07.
>
> Exiting the compositor instead unwinds the way SDDM expects: Hyprland exits →
> `start-hyprland` exits → `wayland-session` exits → `sddm-helper` exits 0 → greeter returns.
>
> Note the dispatcher syntax matters too: bare `hyprctl dispatch exit` is rejected since
> Hyprland 0.56 and fails *silently* when run detached. See `~/.config/hypr/POST_UPGRADE.md`.
**IPC syntax:**
```bash
# Lock
qs ipc -p ~/.config/quickshell/caelestia/shell.qml call lock lock
# Unlock (for scripting/TTY recovery)
qs ipc -p ~/.config/quickshell/caelestia/shell.qml call lock unlock
# Check state
qs ipc -p ~/.config/quickshell/caelestia/shell.qml call lock isLocked  # → true/false
```
---
## Restarting after changes

Caelestia runs as a systemd user service (`caelestia.service`) with `Restart=on-failure` so it
auto-recovers from crashes (e.g. the hyprlock/Wayland output-flap issue).

```bash
# Restart after config/code changes
systemctl --user restart caelestia.service

# Check status / recent logs
systemctl --user status caelestia.service
journalctl --user -u caelestia.service -f

# Stop permanently (won't auto-restart)
systemctl --user stop caelestia.service
```

Or use the Hyprland keybinding (`Super+Ctrl+Shift+Q` by default) — it restarts the process,
and systemd will bring it back up after the `RestartSec=2` delay.

Quickshell's `watchFiles: true` means many edits hot-reload automatically without a full restart.

---

## Updating from upstream

```bash
cd ~/.config/quickshell/caelestia

# Fetch upstream changes
git fetch upstream

# Preview what changed
git log HEAD..upstream/main --oneline

# Merge into custom branch
git merge upstream/main
```

### Likely conflict files

These files were modified locally and are the most likely sources of merge conflicts:

| File | What we changed |
|---|---|
| `modules/bar/Bar.qml` | Added `DelegateChoice` entries and `checkPopout` cases |
| `modules/bar/popouts/Content.qml` | Added `Popout` registrations |
| `plugin/src/Caelestia/Config/barconfig.hpp` | Added entries to C++ defaults |

### Components upstream may delete out from under us

Our custom files import shared components (e.g. `SwitchRow` from `qs.components.controls`).
Upstream occasionally removes a component it considers unused — but **a deletion is not a
merge conflict**, so it merges cleanly and only fails at load time with a fatal
`Type X is not a type` / `Type X unavailable` chain.

If that happens, restore the deleted file from history:
```bash
# Find the last commit that had it, then dump its contents back:
git log --all --oneline -- components/controls/SwitchRow.qml
git show <commit>^:components/controls/SwitchRow.qml > components/controls/SwitchRow.qml
```
Verify the restored file's token names still match the current API (`Tokens.padding.*`,
`Tokens.rounding.*`, etc.) before committing.

Known cases:
| Component | Deleted by | Used by our |
|---|---|---|
| `components/controls/SwitchRow.qml` | upstream PR #1625 ("remove unused components") | `modules/bar/popouts/KeepAwake.qml` |

### After a conflict-free merge

A plugin rebuild is needed if **either**:
- upstream (or you) changed `plugin/src/` C++ code, **or**
- the version bumped (`version.txt` / `git describe` shows a new `vX.Y.Z`) — new QML often
  references new C++ singletons. v2.1.0, for example, added `SessionManager`, which the
  installed 2.0.3 plugin lacked, producing `SessionManager is not defined` at runtime.

If neither applies, just restart Quickshell:
```bash
systemctl --user restart caelestia.service
```

### When a plugin rebuild is needed

```bash
cd ~/.config/quickshell/caelestia
# Configure with PREFIX=/ so output lands in /usr/lib/qt6/qml (where Qt searches).
# The cmake default prefix is /usr/local, which would install to /usr/local/usr/lib/...
# and be silently ignored — the plugin would appear "not rebuilt".
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/
cmake --build build
sudo cmake --install build
systemctl --user restart caelestia.service
```

Confirm the new types registered, e.g.:
```bash
grep -c SessionManager /usr/lib/qt6/qml/Caelestia/Services/caelestia-services.qmltypes
```

> The system plugin files are owned by the `caelestia-shell` pacman package. The
> `sudo cmake --install` overwrites them in place. A later `pacman -Syu` that upgrades
> `caelestia-shell` will revert the plugin to the packaged version — if the shell breaks
> after a system update, re-run the rebuild above.

---

## Adding a new bar component

1. Create `services/MyService.qml` (if data polling is needed):
   - `pragma Singleton` + `import Quickshell.Io`
   - Use `Process` + `StdioCollector` for shell commands
   - Use a `Timer` for periodic refresh

2. Create `modules/bar/components/MyComponent.qml`:
   - Extend `StyledRect`, set `implicitWidth: Tokens.sizes.bar.innerWidth`
   - Use `Colours.palette.m3*` for colours
   - `MouseArea` for click; hover is handled by `Bar.qml`'s `checkPopout`

3. Create `modules/bar/popouts/MyPopout.qml`:
   - Use `ColumnLayout` with `StyledText` rows
   - Access your service singleton directly (it's a global via `import qs.services`)

4. Register in `modules/bar/popouts/Content.qml`:
   ```qml
   Popout {
       name: "myComponent"
       sourceComponent: MyPopout {}
   }
   ```

5. Add `DelegateChoice` and `checkPopout` case in `modules/bar/Bar.qml` (follow the `workspaceName` pattern).

6. Add to `shell.json` entries and `barconfig.hpp` defaults.

---

## GPU, sleep and power (HX99G-specific)
### Hardware
Two AMD GPUs in a hybrid graphics configuration:
- `0000:e8:00.0` — Ryzen iGPU (Raphael, drives Hyprland)
- `0000:03:00.0` — RX 6600 XT / DIMGREY_CAVEFISH (discrete, drives the three monitors)
Driver stack: `amdgpu` kernel module, Mesa 26.x, `vulkan-radeon` (RADV). No proprietary AMD drivers.
### S3 sleep and the GPU mode1 reset
The amdgpu driver performs a **mode1 reset** of the RX 6600 XT during the S3 suspend path. On wake, GPU-accelerated apps that hold an active GPU context (Brave, etc.) will normally crash if the GPU is reset multiple times in quick succession.
The root cause of repeated resets was **`suspend-then-hibernate`**: systemd 260 maps `systemctl suspend` to `suspend-then-hibernate` by default on systems with a configured swap/resume partition. Each S3 cycle triggered a GPU reset; if the reset caused the system to wake immediately (before hibernation), systemd would retry, causing a reset loop.
**Fixes applied:**
- `/etc/systemd/logind.conf.d/sleep-operation.conf` — `SleepOperation=suspend` forces plain S3, no retry loop
- `suspend-then-hibernate.target`, `hibernate.target`, `hybrid-sleep.target` masked via `systemctl mask`
- With a single clean S3 cycle, GPU-accelerated apps survive the wake (Brave tested successfully)
### Caelestia lock screen on S3 wake
Caelestia's `WlSessionLock` (backed by Quickshell / Qt Wayland) is significantly more resilient to the DP monitor re-enumeration that occurs on S3 wake than standalone hyprlock was:
- **hyprlock** held raw Wayland output object pointers; when outputs were removed/re-added it hit a null-pointer assertion and crashed
- **Caelestia** re-creates lock surfaces for each new output ID automatically; the `WlSessionLock` object itself survives sleep intact
A brief (~3s) "locker died" info screen from Hyprland appears while Caelestia creates surfaces for the new output IDs. This is a cosmetic issue caused by Hyprland showing its fallback screen during the ~3s window between the output being re-created and Caelestia providing a lock surface for it. The session content is never exposed during this window.
### hypridle configuration
See `~/.config/hypr/hypridle.conf`. Key timers:
- **150s** — dim brightness
- **600s** — lock screen (via `loginctl lock-session` → lock_cmd → Caelestia IPC)
- **900s** — DPMS off (`Super+F12` toggles manually)
- **1800s** — `systemctl suspend` (plain S3)
### Idle power consumption (baseline, no special amdgpu params)
- iGPU / CPU package: ~12 W
- RX 6600 XT idle (three monitors active): ~22 W
- Estimated total system: ~44–48 W
Note: `amdgpu.runpm=0 amdgpu.gfxoff=0` kernel params halve dGPU idle power (~11 W) but are not needed for stability since the suspend-then-hibernate loop was the real cause of GPU resets.

---

## Sleep and power (Surface Laptop-specific)

> The section above is **HX99G only**. This machine is a Microsoft Surface Laptop: Intel Kaby Lake (i915, device ID 5916), a single eDP panel, `intel_backlight` with `max_brightness = 7500`. Config comments that migrated from the HX99G do not describe this hardware — the dim rule here carried the comment "avoid 0 on OLED monitor" for a panel that is not OLED.

### The black-screen-after-idle bug (fixed 2026-08-23)
Symptom: the screen goes dark after idle or suspend and "refuses to come back"; the only apparent recovery is the power button, which produces a clean shutdown.
The machine **never failed to wake**. Every incident shows the kernel reaching `PM: suspend exit`, wifi reassociating and the IPTS touchscreen re-enumerating, followed 12–35 s later by:
```
systemd-logind: Power key pressed short.
systemd-logind: Powering off...
```
`HandlePowerKey=poweroff` was doing exactly its job — which is why the clean shutdown masked the real fault. Three stacked causes:
1. **`brightnessctl -s set 10` was missing its `%`.** brightnessctl treats a bare number as a RAW value; raw 10 of max 7500 is **0.13%**, indistinguishable from a dead panel. (`hyprland.lua` gets this right with `set 40%`.)
2. **`after_sleep_cmd` restored DPMS but not brightness**, and hypridle's `on-resume` handlers do not fire on every resume path. Confirmed miss on a hibernate rollback: `dpms("on")` ran, `brightnessctl -r` never did.
3. **`brightnessctl -s` poisons its own save file.** `-s` overwrites the saved value with whatever is current, so one missed restore leaves the panel dim and the *next* `-s` saves that dim value. Every later `-r` then faithfully restores an invisible screen, surviving further suspends until logout. This is the state that "refuses to come back".

**Fixes applied:**
- `~/.config/hypr/hypridle.conf` — `set 10` → `set 10%`; the `rgb:kbd_backlight` listener removed (no such device here; it logged `Device 'rgb:kbd_backlight' not found.` every cycle)
- `~/.config/hypr/scripts/restore-brightness.sh` — restores the saved value, then floors it at 10% of `max_brightness` so a poisoned save file can never yield an invisible screen. Wired into `after_sleep_cmd` **and** the dim listener's `on-resume`
- `/etc/systemd/logind.conf.d/sleep-operation.conf` — `SleepOperation=suspend`, same as the HX99G. systemd 261 otherwise prefers suspend-then-hibernate, and hibernation is unreliable here (`PM: hibernation: Wakeup event detected during hibernation, rolling back`) — that rollback is one of the paths that skipped the restore
- Unlike the HX99G, the hibernate targets are **deliberately left unmasked**, so `modules/BatteryMonitor.qml`'s critical-battery `SessionManager.hibernate()` still works

**Recovery if it ever recurs:** tap brightness-up, not the power button. `XF86MonBrightnessUp` is bound with `locked = true`, so it reaches the compositor on the lock screen and writes an absolute value that re-latches the panel.

### Two idle stacks were racing
hypridle and Caelestia's own `modules/IdleMonitors.qml` were each running a complete idle stack. They fired ~150 ms apart on every cycle:
```
11:47:59.236  suspend requested from client PID 44340 ('systemctl')      <- hypridle
11:47:59.409  suspend-then-hibernate requested from PID 1198 ('qs')      <- caelestia
12:08:19.421  Call to Suspend failed: Action suspend-then-hibernate already in progress
```
hypridle is now the single owner: `"general": { "idle": { "timeouts": [] } }` in `~/.config/caelestia/shell.json` disables Caelestia's. `lockBeforeSleep` stays `true` — it is idempotent and harmless alongside hypridle's `before_sleep_cmd`. If you ever flip ownership, empty the listeners in `hypridle.conf` instead of re-adding both.

### Second failure mode: eDP panel does not scan out (CAUSE UNKNOWN)
Distinct from the backlight bug above, and it survived that fix. Symptom: a brief flash of the lock screen on resume, then black.

Do not confuse the two. The discriminator is that on this one *everything above the display works*:
```
13:11:28.62  hypridle[9150]: ok        <- hyprctl dispatch dpms("on") succeeded
13:11:28.62  hypridle[9153]: ok        <- restore-brightness.sh ran
12:49:31.70  quickshell.pam: Authenticated successfully.   <- a blind-typed password WORKED
```
Hyprland answers, backlight is at 40%, input reaches the lock screen and PAM authenticates — the panel just never scans out. That isolates it to the eDP output.

**PSR is RULED OUT.** `i915.enable_psr=0` is in `/etc/kernel/cmdline` and confirmed active in the driver (`enable_psr = 0`, `PSR mode: disabled`, panel advertises `Sink support: PSR = yes [0x01]`). The fault still occurred on the 15:35:50 resume afterwards. The parameter has been left in place — it is harmless and removes one variable — but it is **not** the fix and the root cause is **unknown**.

Untried next candidates, one at a time so the result is attributable: `i915.enable_dc=0` (display C-states), then `i915.enable_fbc=0`.

### Mitigation currently in force (2026-08-23)
Because recovery is blind and every incident followed a blank-and-resume, `hypridle.conf` is cut down to two rules — dim at 150s, lock at 300s. **DPMS-off at 330s and auto-suspend at 600s are commented out.** Lid close and manual suspend still work. This costs battery and prevents the failure state rather than fixing it; both blocks carry a comment explaining why. Restore them when the panel reliably comes back.

### Rescue keybind — and the v1 bug, which was self-inflicted
`CTRL + SUPER + SHIFT + D` → `~/.config/hypr/scripts/rescue-display.sh`. Bound `locked = true` so it works from the lock screen, and it calls `hyprctl` **directly** rather than through a `caelestia:*` global — the brightness keys do route through Caelestia, which is why they were useless during an incident. The password also works blind: type it, Enter, then the chord.

> **v1 of this script made things dramatically worse and the symptom looked like a hardware fault.** It was a bare `dpms off; sleep 1; dpms on`, so every press blanked the panel for a full second before restoring it. Pressing the chord twice meant run A's `on` lit the panel and run B's `off` killed it about a second later — reported from the field as "it comes on for 1 second and then goes black again", indistinguishable from the real fault. Mashing it oscillated indefinitely, and any run interrupted mid-sleep left DPMS off with no way back except a shell.
>
> v2 fixes all three: it reads `dpmsStatus` first and only performs the disruptive off/on cycle when Hyprland believes the panel is already on (if DPMS is off it just turns it on, blanking nothing); `flock` allows one instance at a time and extra presses only ever force *on*; and a `trap` forces DPMS on plus brightness 40% on every exit path including SIGTERM. Test any change to it with `DRYRUN=1`, which exercises the logic and writes to `$XDG_RUNTIME_DIR/rescue-display.log` without touching the display.

**Any blind-recovery tool must never be able to leave the panel dark.** That is the lesson worth keeping.

### systemd-boot entry selection
`/efi/loader/loader.conf` had `default 0051d653...*` — the bare machine-id prefix, which globs **every** entry including stock `linux`, and `LoaderEntryDefault` in EFI vars pointed at `6.19.8-arch1-1-surface.conf`, a version that no longer existed. So nothing actually pinned the Surface kernel; it was winning on sort order or by being picked off the 5 s menu.

Both `linux-surface` and stock `linux` are installed, and stock sorts higher (7.1.9 > 6.19.8), so an unattended reboot could have landed on a kernel with no IPTS support. Now:
```
default 0051d653d4504235ab8131def8ccedf1-*-surface.conf
```
No version number, so it survives the next `linux-surface` bump instead of going stale the way the EFI var did. It matches the Surface entry only — not `-surface-fallback.conf`, not either 7.1.9 entry. The stale `LoaderEntryDefault` was cleared with `bootctl set-default ""` so `loader.conf` is the single source of truth. Backup at `/efi/loader/loader.conf.bak`.

Note `/etc/kernel/cmdline` is shared by every generated entry, so `i915.enable_psr=0` applies to the stock kernel too. Harmless. `reinstall-kernels` regenerates entries for all installed kernels; it never installs or replaces one.

### hypridle timers (this machine)
Not the HX99G's 150/600/900/1800. See `~/.config/hypr/hypridle.conf`:
- **150s** — dim to 10%
- **300s** — lock screen (via `loginctl lock-session` → `lock_cmd` → Caelestia IPC)
- ~~**330s** — DPMS off~~ — commented out, see the mitigation above
- ~~**600s** — `systemctl suspend`~~ — commented out, see the mitigation above

`hypridle` therefore logs `found 2 rules`. When the eDP fault is solved, uncomment both; the suspend one is plain S3, pinned by the logind drop-in.

---

## VisualAnalyser: no Pixmap-provider calls (2026-12-26)

Upstream's `VisualAnalyser` (PR #2241) analysed `image://icon/...` sources by calling quickshell's
icon provider (`QIcon::pixmap`) on the main thread. Qt's async image reader calls the same provider
on its own thread, and `QIcon` is not thread-safe: the shell crashed at startup (pure virtual call /
SIGSEGV in `QPlatformPixmap::fromFile`). The fork grabs the rendered `sourceItem` instead, as the old
`ImageAnalyser` did. Files: `plugin/src/Caelestia/Multimedia/visualanalyser.{hpp,cpp}`,
`components/effects/ColouredIcon.qml`, `components/widgets/notifs/NotifAvatar.qml`. Drop this once
upstream fixes it; on a port, keep `sourceItem:` set wherever a `VisualAnalyser` gets an icon source.

## Pushing to origin

```bash
git push origin custom-workspace-name
```
