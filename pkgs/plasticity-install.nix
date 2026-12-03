# `plasticity-install`: the stateful half of the module.
#
# The script is built with the pinned runner's wine and the pinned MSI baked in,
# so the user never has to locate either. It refuses to write into a prefix with
# no MachineGuid unless told twice, because that prefix is a new licence device.
{ writeShellApplication, msi, proton, installPath ? "C:\\Plasticity", version ? msi.version }:

writeShellApplication {
  name = "plasticity-install";

  text = builtins.replaceStrings
    [ "@wine@" "@defaultMsi@" "@installPath@" "@version@" ]
    [
      "${proton.steamcompattool}/files/bin/wine"
      "${msi}/share/plasticity/Plasticity-${version}.msi"
      installPath
      version
    ]
    (builtins.readFile ./plasticity-install.sh);
}
