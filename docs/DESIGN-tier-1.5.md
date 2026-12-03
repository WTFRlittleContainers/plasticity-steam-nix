# Tier 1.5: hash-pinned MSI + activation-safe install script

**Status:** approved 2026-12-03. Not implemented.

## Shape

The sikarugir.nix pattern (as described in its README, no URL cited here because
none was verified): Nix owns the **files** (reproducible, hash-pinned); an
explicit script owns the **stateful step** (the install into a writable prefix,
and the identity that lives there).

## Non-goals

- No prefix in the Nix store. It must be writable, under
  `~/.local/share/Steam/steamapps/compatdata/<appid>/pfx`.
- No Steam shortcut automation. `shortcuts.vdf` is user state and Steam generates
  the appid.
- No `machineGuid` option and no cloning feature. Identity is state; publishing a
  setter for it is publishing a device-cloning tool.
- No activation automation. Credentials never touch the module.

## Interface

Module options:

- `services.plasticity-steam.enable` (existing)
- `services.plasticity-steam.installPath` (existing, default `C:\Plasticity`)
- `services.plasticity-steam.msi.version` — default the tested `26.2.12`
- `services.plasticity-steam.msi.hash` — sha256, default the published
  `dae927cfc20891afc4fc57c48cae73d15d41b1434e8f654def1113e701175af9`

Derivations / packages:

- `plasticity-msi` — `fetchurl` from the GitHub release URL, hash-pinned.
- `plasticity-install` — script in `environment.systemPackages`.

```
plasticity-install [--msi PATH] [--prefix DIR] [--new-prefix] [--yes] [--dry-run]
```

- `--prefix` defaults to the newest `compatdata/*/pfx` that contains a
  `system.reg`; if more than one candidate matches, list them and require an
  explicit choice.
- **Guard:** read `MachineGuid` from `<prefix>/system.reg`.
  - missing, no `--new-prefix` → exit 2, no writes, message says the prefix is
    not initialised and that installing into a new prefix costs an activation.
  - missing, `--new-prefix` → print "this will consume one licence activation"
    and require `--yes`.
- Then: `wineboot -u`, `msiexec /i <msi> /qn
  APPLICATIONROOTDIRECTORY='<installPath>'`, log to `<prefix>/install-<version>.log`.
- Verify `.installInfo.json` reports the expected version; print the repoint line
  (stub preferred, versioned exe as fallback).
- `--dry-run` prints the resolved prefix, wine path, msiexec argv and repoint
  line, and writes nothing.

## Acceptance criteria

1. `nix flake check` passes; `nix build .#plasticity-msi` produces the pinned file
   and its hash matches.
2. `plasticity-install --help` prints usage; no side effects.
3. Guard: against a directory with no `MachineGuid` it exits 2 and writes nothing;
   with `--new-prefix --yes` it proceeds (tested on a scratch prefix only).
4. `--dry-run` writes nothing.
5. End-to-end on a scratch prefix: install 26.2.12 with the property,
   `.installInfo.json` says 26.2.12, no `Program Files` tree.
6. The script never writes `shortcuts.vdf` and never sets `MachineGuid`.

## Risks

- **Appid discovery.** Newest directory is a heuristic; `shortcuts.vdf` parsing is
  more precise but depends on an undocumented binary format. Mitigation: print
  candidates and require `--prefix` when ambiguous.
- **Wine provenance.** The script uses the same pinned runner output as Steam, but
  it is an install-time tool, not a launch path; document that.
- **Pin drift.** One MSI version per module revision; updating means bumping
  `version` + `hash`, which is the intended declarative surface.

## Rejected

- Tier 2 "declarative prefix image": a prefix built in the sandbox shares one
  `MachineGuid` across every user, so all installs would look like one device.
  Identity must be per installation, and that is state.
