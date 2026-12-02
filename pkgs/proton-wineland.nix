# Proton-Wineland 11.0 (20261117) as a Steam compatibility tool.
#
# `programs.steam.extraCompatPackages` expects a package with a `steamcompattool`
# output holding `compatibilitytool.vdf` and the `proton` script. The upstream
# release tarball already contains both, so nothing is patched here — the tree is
# copied into the second output as-is.
#
# This runner is what makes Plasticity 26.2.9 paint. The flake route that built
# its own Wine prefix (crabdancing's approach) never starts the Chromium GPU
# process, on any runner; see the archive repository for that record.
{ lib, stdenv, fetchzip }:

stdenv.mkDerivation (finalAttrs: {
  pname = "proton-wineland";
  version = "11.0-20261117";

  outputs = [
    "out"
    "steamcompattool"
  ];

  src = fetchzip {
    url = "https://github.com/nanomatters/proton-salkim/releases/download/wineland-11.0-20261117/proton-wineland-11.0-20261117-x86_64_wow64.tar.xz";
    hash = "sha256-lN7FZ00ag/CCJSR4b+06wrmCaz3ezbEZsVNPbWW6aZg=";
  };

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    echo "install via programs.steam.extraCompatPackages" > $out
    mkdir -p $steamcompattool
    cp -a $src/. $steamcompattool/
    runHook postInstall
  '';

  meta = {
    description = "Proton-Wineland 11 (Wine 11, CachyOS patchset) as a Steam compatibility tool";
    homepage = "https://github.com/nanomatters/proton-salkim";
    license = lib.licenses.lgpl21Plus;
    platforms = [ "x86_64-linux" ];
  };
})
