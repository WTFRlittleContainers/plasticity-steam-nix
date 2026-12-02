{
  description = "Plasticity (Windows) on NixOS through stock Steam, with a pinned Proton runner";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      nixosModules.default = ./module.nix;
      nixosModules.plasticity-steam = self.nixosModules.default;

      packages = forAll (pkgs: {
        proton-wineland = pkgs.callPackage ./pkgs/proton-wineland.nix { };
        default = self.packages.${pkgs.system}.proton-wineland;
      });

      # `nix flake check` must pass without building a system: the check only
      # evaluates the module against nixpkgs and records the derivation path.
      checks = forAll (pkgs: {
        module-evaluates =
          let
            system = nixpkgs.lib.nixosSystem {
              system = pkgs.stdenv.hostPlatform.system;
              modules = [
                self.nixosModules.default
                {
                  services.plasticity-steam.enable = true;
                  nixpkgs.config.allowUnfree = true;
                  system.stateVersion = "25.11";
                  boot.loader.grub.devices = [ "/dev/sda" ];
                  fileSystems."/" = {
                    device = "/dev/sda1";
                    fsType = "ext4";
                  };
                }
              ];
            };
          in
          pkgs.runCommand "module-evaluates" { } ''
            echo ${system.config.system.build.toplevel.drvPath} > $out
          '';
      });
    };
}
