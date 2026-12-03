# Plasticity (Windows) on NixOS, through Steam

Run the Windows build of [Plasticity](https://www.plasticity.xyz/) — the one with
xNURBS — on NixOS by handing it to **stock Steam** with a **pinned Proton runner**.

> **Do not install into `C:\Program Files`.** The launcher's process spawning does
> not quote the path, so the space splits the executable name and the app exits
> before it starts. Install to `C:\Plasticity` (or any space-free directory).

## What this is

A NixOS module that:

- enables Steam and 32-bit graphics libraries (Proton needs them),
- registers a pinned Proton runner as a Steam compatibility tool,
- installs `plasticity-steam-setup`, which prints the exact setup steps.

It does **not** install Plasticity or edit Steam's shortcuts. The MSI wizard and
the shortcut edit are Steam UI steps; automating them would mean writing to
Steam's user data behind the user's back.

## Why not the Wine-prefix flake?

The well-known approach for this app —
[crabdancing/windows-plasticity-nix](https://github.com/crabdancing/windows-plasticity-nix) —
builds its own Wine prefix with `mkWindowsApp`. Its approach is excellent for
older Plasticity versions, but **26.2.9 never maps a window** under it: the
Chromium GPU process is never created, on every runner tried (wine-staging 8.0,
Proton 11), with DXVK installed, with the Steam prefix's registry hives, and with
the Steam launch environment exported. That record, including the measurements,
is in the archive repository:
[`docs/diagnosis-A-B-C.md`](https://github.com/WTFRlittleContainers/proton-plasticity-nix/blob/wip/26.2.9/docs/diagnosis-A-B-C.md).

Steam works because of its launch context — Proton's script, pressure-vessel and
the Steam Runtime — not because of a flag or an environment variable.

## Requirements

- Stock NixOS with flakes enabled.
- Steam (the module enables it by default).
- The Plasticity MSI from the vendor's
  [release page](https://github.com/nkallen/plasticity/releases). It is not
  redistributed here.

## Usage

```nix
{
  inputs.plasticity-steam.url = "github:WTFRlittleContainers/plasticity-steam-nix";

  # in your nixosSystem modules:
  imports = [ inputs.plasticity-steam.nixosModules.default ];
  services.plasticity-steam.enable = true;
}
```

Then rebuild, restart Steam, and run `plasticity-steam-setup` for the steps:

1. Add the MSI to Steam as a non-Steam game.
2. Force the Proton-Wineland runner for that entry.

   The installer has **no directory page** — verified: its `WixUI_Mode` is
   `FeatureTree` and its `Directory` table defaults to
   `ProgramFiles64Folder\Plasticity`. It will propose `C:\Program Files` and
   there is nothing to click to change it. Two ways to end up space-free:

   - **Pass the directory property (recommended).** The MSI honours
     `APPLICATIONROOTDIRECTORY`; an install run with
     `APPLICATIONROOTDIRECTORY='C:\Plasticity'` puts the app there and leaves no
     `Program Files` tree behind (verified at the msiexec level). How best to
     pass it through Steam's UI is not yet verified — the two candidates are
     appending it to the shortcut's launch options, or adding `msiexec.exe` as
     the shortcut with `/i "<msi>" APPLICATIONROOTDIRECTORY=C:\Plasticity`.
   - **GUI-only fallback.** Let it install to `C:\Program Files\Plasticity`,
     quit, then move that directory to `C:\Plasticity`. This works, but a later
     install or repair that runs without the property lands in
     `C:\Program Files` again.

3. Point the shortcut at `C:\Plasticity\app-<version>\Plasticity.exe`, set
   "Start In" to that folder.
4. Add `--force-device-scale-factor=1` to the launch options and start it.

## Why the space rule exists

Measured on 26.2.9, same shortcut and runner:

| install location | result |
|---|---|
| `C:\Program Files\Plasticity\...` | exits in ~5 s, no window; Proton log shows `err:steam:run_process Failed to execute L"\"C:\\Program\""` — the path is split at the space |
| `C:\Plasticity\...` | renders: GPU process alive, window mapped on native Wayland, profile restored |
| old `Z:\home\...\.wine11-plasticity\...` layout | also worked, but only because a path outside the prefix is launched differently; it is not reproducible on another machine and is not supported here |

The `Z:` layout this module replaces reached into a second, manually created Wine
prefix through the host-root drive. Replacing it was a test, not a guess: a copy
inside the Steam prefix renders identically, so the trick was an accident.

## Known constraints

- **Scale factor 1.** Hover picking lands off the cursor when the app is scaled;
  pass `--force-device-scale-factor=1` and use the app's own zoom setting.
- **No overlay HUD.** The app presents through GL/EGL, so neither DXVK's HUD nor
  MangoHud has a surface to draw into. Judge performance by interaction.
- **Manual steps.** See above; they are Steam UI operations.

## License

GPL-3.0-or-later. The Wine-prefix flake this project deliberately does not use is
by crabdancing and licensed under the same terms; the measurements and the
Steam-route documentation in this repository are its own.
