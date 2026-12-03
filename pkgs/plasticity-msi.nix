# The Plasticity Windows installer, fetched from the vendor's GitHub release and
# hash-pinned. Nix owns the artifact; `plasticity-install` owns the stateful step
# of putting it into a Steam prefix.
{ lib, stdenvNoCC, fetchurl, version ? "26.2.12", hash ? "sha256-2uknz8IIka/E/FfEjK5z0V1BsUNOj2VN7xET5wEXWvk=" }:

stdenvNoCC.mkDerivation {
  pname = "plasticity-msi";
  inherit version;

  src = fetchurl {
    url = "https://github.com/nkallen/plasticity/releases/download/v${version}/Plasticity.msi";
    inherit hash;
  };

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/plasticity
    cp "$src" "$out/share/plasticity/Plasticity-${version}.msi"
    runHook postInstall
  '';

  meta = {
    description = "Plasticity ${version} Windows installer (MSI)";
    homepage = "https://github.com/nkallen/plasticity/releases";
    license = lib.licenses.unfreeRedistributable;
    platforms = [ "x86_64-linux" ];
  };
}
