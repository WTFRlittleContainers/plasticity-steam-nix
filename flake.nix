{
  description = "Plasticity (Windows) on NixOS through stock Steam, with a pinned Proton runner";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" ];

      # The MSI is proprietary; allow exactly that one unfree package so the
      # flake's own outputs evaluate without turning unfree on wholesale.
      pkgsFor = system: import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg: builtins.elem (nixpkgs.lib.getName pkg) [ "plasticity-msi" ];
      };

      forAll = f: nixpkgs.lib.genAttrs systems (system: f (pkgsFor system));
    in
    {
      nixosModules.default = ./module.nix;
      nixosModules.plasticity-steam = self.nixosModules.default;

      packages = forAll (pkgs:
        let
          proton = pkgs.callPackage ./pkgs/proton-wineland.nix { };
          msi = pkgs.callPackage ./pkgs/plasticity-msi.nix { };
          install = pkgs.callPackage ./pkgs/plasticity-install.nix { inherit msi proton; };
          artwork = pkgs.callPackage ./pkgs/plasticity-steam-artwork.nix { };
        in
        {
          proton-wineland = proton;
          plasticity-msi = msi;
          plasticity-install = install;
          plasticity-steam-artwork = artwork;
          default = install;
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
          # Evaluating `drvPath` is what proves the module evaluates; dropping
          # the string context keeps the check from depending on the system
          # derivation being instantiated, which `--no-build` does not guarantee.
          pkgs.runCommand "module-evaluates" { } ''
            echo ${builtins.unsafeDiscardStringContext system.config.system.build.toplevel.drvPath} > $out
          '';
      });
    };
}
