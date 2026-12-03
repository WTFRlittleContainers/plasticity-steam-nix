# Plasticity (Windows) through stock Steam + a pinned Proton runner.
#
# What this module does and does not do:
#
#   does      enable Steam, allow 32-bit graphics libraries, and register the
#             pinned Proton runner as a Steam compatibility tool;
#   does not  install Plasticity or touch Steam's user data. The MSI wizard and
#             the shortcut are Steam UI steps and stay manual, by design.
#
# The one non-obvious rule is `installPath`. Read the comment on that option.
{ config, lib, pkgs, ... }:

let
  cfg = config.services.plasticity-steam;

  msi = pkgs.callPackage ./pkgs/plasticity-msi.nix {
    inherit (cfg.msi) version hash;
  };

  installScript = pkgs.callPackage ./pkgs/plasticity-install.nix {
    inherit msi;
    proton = cfg.runner;
    inherit (cfg) installPath;
  };

  artworkScript = pkgs.callPackage ./pkgs/plasticity-steam-artwork.nix { };

  setupGuide = pkgs.writeShellScriptBin "plasticity-steam-setup" ''
    cat <<'EOF'
    Plasticity on Steam — canonical setup
    =====================================

    1. The module fetches the pinned Plasticity ${cfg.msi.version} MSI for you;
       nothing to download. To use a different release, download it from
         https://github.com/nkallen/plasticity/releases
       and pass --msi to plasticity-install (the module's hash stays pinned to
       ${cfg.msi.version}).

    2. In Steam: Games -> Add a Non-Steam Game -> Browse -> the .msi, then
       Properties -> Compatibility -> force the Proton-Wineland runner and
       launch it once.

       It will fail. That is expected: the launch is what creates the compatdata
       prefix. Note the new appid (newest directory under
       ~/.local/share/Steam/steamapps/compatdata/).

    3. Install into that prefix. Steam cannot do it: it executes an .msi
       directly, with no msiexec and no Proton, and it exits instantly. Use the
       script this module installs (pinned runner and MSI baked in):

         plasticity-install --prefix ~/.local/share/Steam/steamapps/compatdata/<appid>

       It refuses to touch a prefix with no MachineGuid unless you pass
       --new-prefix --yes, because that prefix is a new licence device.

       Manual equivalent:

         nix build .#proton-wineland.steamcompattool
         WINE=$PWD/result/files/bin/wine
         PFX=~/.local/share/Steam/steamapps/compatdata/<appid>/pfx
         env -u LD_LIBRARY_PATH WINEPREFIX="$PFX" "$WINE" wineboot -u
         env -u LD_LIBRARY_PATH WINEPREFIX="$PFX" "$WINE" msiexec \
             /i /path/to/Plasticity.msi \
             APPLICATIONROOTDIRECTORY='${cfg.installPath}'

       The property is required: the installer has no directory page
       (WixUI_Mode=FeatureTree), so without it the app lands in
       C:\Program Files, where the space breaks the launcher's spawn.

    4. Properties -> Shortcut -> Target: point at the stub
       ${cfg.installPath}\Plasticity.exe and set "Start In" to that folder. The
       stub follows .installInfo.json, so version updates need no shortcut edit.
       If it ever stops doing that, point at the versioned executable instead,
       e.g. ${cfg.installPath}\app-<version>\Plasticity.exe.

    5. Launch with the options below. The first start takes longer while Proton
       finishes the prefix.

         %command% --force-device-scale-factor=1 --disable-gpu-compositing

       `--disable-gpu-compositing` is needed for the license UI: the activation
       window and the Manage License dialog both paint white without it. The
       editor renders either way, so keep the flag.

    Licensing: each new prefix counts as a new device on the vendor's portal.
    Do not activate in a prefix you intend to delete without deactivating it
    there first.

    Notes:
      - The app's profile lives in that Steam prefix, so changing the exe path
        inside the same prefix keeps your settings.
      - Run with `--force-device-scale-factor=1`; scale the UI with the app's
        own zoom setting instead.
      - Hover picking breaks if the UI is scaled by the desktop environment, so
        keep the desktop scale at 1 for the app.
    EOF
  '';
in
{
  options.services.plasticity-steam = {
    enable = lib.mkEnableOption "Plasticity (Windows) through Steam with a pinned Proton runner";

    runner = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./pkgs/proton-wineland.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./pkgs/proton-wineland.nix { }";
      description = ''
        The Proton compatibility tool used to run Plasticity. Must provide a
        `steamcompattool` output, which is what
        {option}`programs.steam.extraCompatPackages` consumes.
      '';
    };

    artwork = {
      enable = lib.mkEnableOption "installing `plasticity-steam-artwork`, which generates Steam library artwork from the installed executable";
    };

    msi = {
      version = lib.mkOption {
        type = lib.types.str;
        default = "26.2.12";
        description = "Plasticity release installed by `plasticity-install`.";
      };

      hash = lib.mkOption {
        type = lib.types.str;
        default = "sha256-2uknz8IIka/E/FfEjK5z0V1BsUNOj2VN7xET5wEXWvk=";
        description = ''
          SRI sha256 of that release's `Plasticity.msi`. The default is the
          published hash for 26.2.12; bump it with the version.
        '';
      };
    };

    installPath = lib.mkOption {
      type = lib.types.str;
      default = "C:\\Plasticity";
      description = ''
        The Windows directory the installer must use.

        It exists as an option so it can be quoted in the setup guide, and so
        that this comment sits next to it: **it must not contain a space.**

        A path inside the Steam prefix is handed to Proton's `steam.exe` shim as
        a `C:\...` path, and that shim does not quote it. `C:\Program Files`
        therefore reaches the shim as `C:\Program` plus arguments and the app
        exits within seconds with

            err:steam:run_process Failed to execute L"\"C:\\Program\""

        and no window. This is measured, not theoretical. Do not "fix" the
        default to the conventional location.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # The module's whole point is a Steam-hosted app; mkDefault lets a host opt
    # out, and the assertion below catches the case where it did.
    programs.steam.enable = lib.mkDefault true;
    programs.steam.extraCompatPackages = [ cfg.runner ];

    # Proton itself needs 32-bit graphics libraries regardless of the app's
    # bitness.
    hardware.graphics.enable32Bit = lib.mkDefault true;

    environment.systemPackages = [ setupGuide installScript ] ++ lib.optional cfg.artwork.enable artworkScript;

    assertions = [
      {
        assertion = config.programs.steam.enable;
        message = ''
          services.plasticity-steam.enable is set, but programs.steam.enable is
          false. Plasticity runs through Steam; enable it or drop this module.
        '';
      }
    ];
  };
}
