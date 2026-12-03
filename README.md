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
- installs `plasticity-steam-setup`, which prints the exact setup steps;
- installs `plasticity-install`, which puts a pinned Plasticity release into an
  existing Steam prefix and refuses to touch a prefix that would cost an
  activation.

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
- No manual MSI download: the module pins 26.2.12 and fetches it from the
  vendor's [release page](https://github.com/nkallen/plasticity/releases),
  hash-checked. A different release needs matching `msi.version` and
  `msi.hash` values. The MSI is not redistributed here.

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
2. Install into that prefix with the module's script — the pinned runner and MSI
   are baked in:

   ```sh
   plasticity-install --prefix ~/.local/share/Steam/steamapps/compatdata/<appid>
   ```

   It refuses to write into a prefix with no `MachineGuid` unless given
   `--new-prefix --yes`, because such a prefix is a new licence device.
   `--dry-run` prints the resolved prefix, wine, MSI and msiexec command without
   writing anything.

   Manual equivalent, if you prefer it:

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

   `--disable-gpu-compositing` is required for the **activation and Manage
   License dialogs to render**; without it they paint white. The editor does not
   need it. Keep it while those dialogs need it — if a future release fixes their
   rendering, drop the flag.

## Updating

The installer is **side-by-side, not in-place**: every version gets its own
`app-<version>` directory and its own product code, and the stub's
`.installInfo.json` points at the newest. To update:

1. install the new MSI the same way as step 2, into the same prefix;
2. point the shortcut at the new `app-<version>` directory, or point it at
   `C:\Plasticity\Plasticity.exe` once and let the stub follow updates;
3. delete the old `app-<version>` directories when you no longer need them
   (about 730 MB each).

Verified 26.2.9 → 26.2.12 in the same prefix: no licence prompt, no new device
on the portal.

If the stub ever stops launching the newest version — i.e. Plasticity makes it
version-specific instead of reading `.installInfo.json` — repoint the shortcut at
`C:\Plasticity\app-<version>\Plasticity.exe` and update it per release.

## Backing up a prefix

`MachineGuid` is per prefix, and it is the identity the licence server keys on. A
copy of a whole `compatdata/<appid>` directory keeps that GUID, so restoring it —
or cloning it for a second Steam entry — does **not** consume an activation.
Measured: a clone at a different appid path opened straight to the editor, and the
portal still read 2 of 4 seats with two devices.

Copy the **whole** `compatdata/<appid>` directory, not just `pfx`: Proton needs
`version`, `config_info` and `tracked_files` beside it. Without them it exits
before Wine starts — Play turns to Stop and back with no window.

## Artwork and the desktop shortcut

Steam has no automatic artwork for non-Steam games. Two ways to fix that:

- **Generated locally (opt-in).** `plasticity-steam-artwork` reads the icon out of
  your installed app (`app.asar` carries a 512 px PNG; the stub's 256 px icon is
  the fallback) and composes the icon, hero, logo, portrait and header into
  Steam's grid directory. Nothing vendor-branded is redistributed; the images are
  made on your machine from your install. Enable it with
  `services.plasticity-steam.artwork.enable = true` and run:

  ```sh
  plasticity-steam-artwork --appid <appid> --style colour
  ```

  Three styles, same composition, different treatment:

  | style | logo | background |
  |---|---|---|
  | `colour` (default) | colour | violet parallax haze: layered glow, arcs, dust, vignette |
  | `desat` | monochrome | near-grey two-layer wash |
  | `flat` | monochrome | no gradient, faint white arcs |

  Or without the module option:
  `nix run github:WTFRlittleContainers/plasticity-steam-nix#plasticity-steam-artwork -- --appid <appid> --style flat`.
  Restart Steam afterwards.

- **Manually.** Library → right-click Plasticity → Manage → Set Custom Artwork,
  and pick your own images.

For a desktop shortcut, use Steam's own **Manage → Add Desktop Shortcut**. It
launches through Steam (`steam://rungameid/<appid>`), so launch options, the
overlay and playtime all work, and it picks up the artwork above. This module
does not write `.desktop` files: the appid is Steam user state, not something a
NixOS module can declare.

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

**The only way to spend a seat is to create a new prefix and activate in it.**
Reusing, updating, copying, backing up and restoring a prefix do not.

Each new prefix activates as a new **device**. Measured on the vendor's portal
after testing this recipe: a Studio licence with 4 seats and 8 total activations;
the throwaway prefix appeared as a second device (marked Current) beside the
existing one, and the portal then read "Using 2 of 4 seats".

So a prefix created "just to see if it works" costs a seat until you deactivate
it in the portal. Never activate in a prefix you plan to delete without
deactivating it first, and do not repeat activation tests casually.

### What can spend a seat

- **A first launch in a prefix that has never activated.** The MSI install alone
  does not spend one; the app does, when it first reaches the licence server.
- **Deleting and re-creating a prefix.** A new prefix gets a new `MachineGuid`,
  which is a new device.
- **Activating in a throwaway prefix and deleting it** without deactivating it in
  the portal.
- **Reinstalling the OS without keeping or restoring the prefix.**

Nothing else does: installing a newer MSI into the same prefix, copying or
restoring the whole `compatdata/<appid>` directory, or repointing the shortcut.
Measured 26.2.9 → 26.2.12: no licence prompt, no new device on the portal.

`plasticity-install` enforces the main guard: it refuses a prefix with no
`MachineGuid` unless given `--new-prefix --yes`, and prints the activation cost
when you do.

Two limits are outside this project's control. The vendor decides how many
activations a licence gets — the portal showed 8 in total on the licence used for
testing, while the vendor FAQ says 10 per year; treat either as a limit you do not
want to test. And the terms are individual-use: this repository ships no licence,
and a prefix must not be shared between people.

If a prefix is lost, restore a copy of the **whole** `compatdata/<appid>`
directory — `pfx` plus `version`, `config_info` and `tracked_files`. A restored
copy keeps the device identity and needs no new activation.

## Known constraints

- **Scale factor 1.** Hover picking lands off the cursor when the app is scaled;
  pass `--force-device-scale-factor=1` and use the app's own zoom setting.
- **No overlay HUD.** The app presents through GL/EGL, so neither DXVK's HUD nor
  MangoHud has a surface to draw into. Judge performance by interaction.
- **One manual step.** The Steam shortcut is manual, and the MSI cannot be run
  through Steam's UI; `plasticity-install` does the install itself.
- **The licence dialogs need `--disable-gpu-compositing`.** Activation and Manage
  License paint white without it; the editor renders either way. Drop the flag if
  a future release fixes those dialogs.

## License

GPL-3.0-or-later. The Wine-prefix flake this project deliberately does not use is
by crabdancing and licensed under the same terms; the measurements and the
Steam-route documentation in this repository are its own.
