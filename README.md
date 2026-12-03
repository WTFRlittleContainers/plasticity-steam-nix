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

1. Add the **MSI** as a non-Steam game, force the Proton-Wineland runner, and
   launch once. It will fail — that is expected, and it is the point: the launch
   creates the compatdata prefix the installer needs. Note the new appid (the
   newest directory under `~/.local/share/Steam/steamapps/compatdata/`).
2. Install with the runner's own Wine, not through Steam:

   ```sh
   nix build .#proton-wineland.steamcompattool
   WINE=$PWD/result/files/bin/wine
   PFX=~/.local/share/Steam/steamapps/compatdata/<appid>/pfx
   env -u LD_LIBRARY_PATH WINEPREFIX="$PFX" "$WINE" wineboot -u
   env -u LD_LIBRARY_PATH WINEPREFIX="$PFX" "$WINE" msiexec /i /path/to/Plasticity.msi \
       APPLICATIONROOTDIRECTORY='C:\Plasticity'
   ```

   **Do not try to install through Steam's UI.** Adding the `.msi` as a non-Steam
   game makes Steam execute the file directly — no `msiexec`, no Proton — and it
   exits in under a second. The MSI also has no directory page (`WixUI_Mode` is
   `FeatureTree`), so its only supported relocation is the
   `APPLICATIONROOTDIRECTORY` property used above.
3. Properties → Shortcut → **Target**: point at the versioned executable,
   `C:\Plasticity\app-<version>\Plasticity.exe`, and set **Start In** to its
   folder.
4. Launch with:

   ```
   %command% --force-device-scale-factor=1 --disable-gpu-compositing
   ```

   `--disable-gpu-compositing` is required for the **license window**: without
   it that window paints white. Once activated, it can be dropped (the editor
   paints without it — verified), leaving `%command% --force-device-scale-factor=1`.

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

## Licensing — read before testing

Each new prefix activates as a new **device**. Measured on the vendor's portal
after testing this recipe: a Studio licence with 4 seats and 8 total activations;
the throwaway prefix appeared as a second device (marked Current) beside the existing one, and the portal then read "Using 2 of 4 seats".

So a prefix created "just to see if it works" costs a seat until you deactivate
it in the portal. Never activate in a prefix you plan to delete without
deactivating it first, and do not repeat activation tests casually.

## Known constraints

- **Scale factor 1.** Hover picking lands off the cursor when the app is scaled;
  pass `--force-device-scale-factor=1` and use the app's own zoom setting.
- **No overlay HUD.** The app presents through GL/EGL, so neither DXVK's HUD nor
  MangoHud has a surface to draw into. Judge performance by interaction.
- **Manual steps.** The installer and the shortcut are manual; the MSI cannot be
  run through Steam's UI.
- **First run needs `--disable-gpu-compositing`.** Only for the license window;
  the editor renders without it after activation.

## License

GPL-3.0-or-later. The Wine-prefix flake this project deliberately does not use is
by crabdancing and licensed under the same terms; the measurements and the
Steam-route documentation in this repository are its own.
