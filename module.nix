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

  setupGuide = pkgs.writeShellScriptBin "plasticity-steam-setup" ''
    cat <<'EOF'
    Plasticity on Steam — canonical setup
    =====================================

    1. Download Plasticity.msi from the vendor's release page:
         https://github.com/nkallen/plasticity/releases
       (Pick the version you want; 26.2.9 is the one this module was verified on.)

    2. In Steam: Games -> Add a Non-Steam Game -> Browse -> the .msi

    3. Right-click the new entry -> Properties -> Compatibility ->
       "Force the use of a specific Steam Play compatibility tool" -> the
       Proton-Wineland runner installed by this module. Launch it.

    4. The installer has NO directory page: it proposes C:\Program Files and
       there is nothing to click. Pass the directory property instead:

         APPLICATionROOTDIRECTORY=${cfg.installPath}

       (correct spelling: APPLICATIONROOTDIRECTORY). It is honoured; a plain
       install lands in C:\Program Files, which must be avoided because the
       launcher does not quote the path it spawns, so the space splits the
       executable name and the app exits before it starts.

       GUI-only fallback: install to the default, then move
       "C:\Program Files\Plasticity" to ${cfg.installPath}.

    5. Quit the installer. Properties -> Shortcut -> Target, point at the
       versioned executable inside the directory above, e.g.

         ${cfg.installPath}\app-26.2.9\Plasticity.exe

       and set "Start In" to its folder.

    6. Launch. The first start may take a little longer while Proton builds the
       prefix.

    Notes:
      - The app's profile lives in that Steam prefix, so changing the exe path
        inside the same prefix keeps your settings.
      - 26.2.9 must run with `--force-device-scale-factor=1`; add it to the
        launch options. Scale the UI with the app's own zoom setting instead.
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

    environment.systemPackages = [ setupGuide ];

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
