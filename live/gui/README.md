# ZIGNOS GUI installer

Qt 6 / QML front-end for the offline (copy the running Live desktop) and
online (download stable stage3 + build selected packages) installations.
The TUI (`../zignos-installer`) remains available as a fallback. Online mode
uses the stage3 bundled stable recipes; software is selected with checkboxes
and WiFi can be configured from the welcome screen.

## Build

Requirements on the build host:

- Qt 6 (`Core`, `Gui`, `Qml`, `Quick`, `QuickControls2`) with CMake config
- CMake and Ninja
- the same Qt version as the Live desktop (the binary is copied into it)

```sh
./build.sh
```

The binary is `build/zignos-installer-gui`. `sanitize-desktop.sh` installs
it as `/usr/bin/zignos-installer-gui` and refuses to build a Live tree
without it.

## Development / visual checks

```sh
# 1000x660 window, demo disks and a simulated copy
./build/zignos-installer-gui --windowed --geometry 1000x660 --demo --step 2

# Render a single frame (works under QT_QPA_PLATFORM=offscreen)
QT_QPA_PLATFORM=offscreen ./build/zignos-installer-gui \
    --screenshot /tmp/zignos.png --geometry 1000x660 --step 0 --delay 2200

# Load QML and exit
QT_QPA_PLATFORM=offscreen ./build/zignos-installer-gui --smoke-test
```

`--demo` only supplies fake disks and a simulated install; it never writes
a disk. The Live desktop starts the app without it.

## Runtime design

The GUI runs as `live` and never has root. The install button starts:

```sh
doas -n /usr/sbin/zignos-gui-install --disk /dev/... --run <uuid>
```

The configuration is sent on stdin as `key=value` lines (the password is
never in argv or the log). The helper validates every field, maps the
software checkboxes to package names, exports `ZIGNOS_*`, and runs
`/usr/sbin/zignos-install --yes [--online] <disk>`. It publishes progress to
`/run/zignos-gui/status` (0644) and the log to
`/var/log/zignos-install.log`; the GUI polls those as the unprivileged
user.

Offline status keys: `run`, `phase` (`disk`, `copy`, `configure`, `boot`,
`grub`, `finish`, `done`, `failed`), `percent`, `copied`, `total`, `done`,
`error`, `message`.

Online adds `download`, `extract`, and `packages`; the engine writes
`/run/zignos-install.progress` with `percent`, `copied`, `total`, and
`message` (the current stage3 download or package build).

The welcome screen also offers WiFi setup. The backend calls
`doas -n /usr/sbin/zignos-wifi-connect scan|connect`; the password is sent on
stdin and written to a root-only NetworkManager keyfile.

Online configuration keys: `mode=online`, `plasma`, `kde_apps`, `tessa`,
`flatpak`, `ssh`, `network`, `japanese`, and `video_cards` (the offline path
keeps `mode=offline` and ignores the software keys).

`--demo --mode online` simulates the online phases for screenshots and UI
work; `--step` accepts 0–7.

## Files

| File | Purpose |
|---|---|
| `main.cpp` | command line, QML engine, screenshot/smoke modes |
| `backend.{h,cpp}` | disks, locales, timezone/keymap menus, status polling |
| `qml/` | the seven-step UI, components and theme |
| `assets/` | transparent ZIGNOS mark and the planet strip |
| `fonts/` | Michroma (SIL OFL) |
| `build.sh` | CMake/Ninja build |
