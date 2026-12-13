# amdgpu schon in der initrd, damit die Animation gleich auf dem echten
# Treiber laeuft: der Wechsel vom Firmware-Bild (simpledrm) dorthin schaltet die
# Monitore fuer Sekunden schwarz, also muss er VOR der Animation liegen.
{ config, lib, pkgs, ... }:
let
  kernel = lib.getOutput "modules" config.boot.kernelPackages.kernel;
  # Beim Laden sucht der Kernel (ftrace) fuer jede Funktion linear durch alle
  # Symbole des Moduls; bei amdgpu stand das System dadurch 2,7 s. Ohne die
  # lokalen Symbole sind es 0,9 s. Preis: ungenauere Funktionsnamen in Absturzberichten.
  modules = pkgs.runCommand "kernel-modules-schnelles-amdgpu"
    { nativeBuildInputs = [ pkgs.binutils-unwrapped pkgs.zstd ]; } ''
    mkdir $out
    cp -rs --no-preserve=mode ${kernel}/lib $out/
    ko=$(find $out/lib/modules -name amdgpu.ko.zst)
    zstd -dc < "$ko" > amdgpu.ko
    strip --strip-unneeded amdgpu.ko
    rm "$ko"
    zstd -q amdgpu.ko -o "$ko"
  '';
in
{
  hardware.amdgpu.initrd.enable = true;
  system.modulesTree = lib.mkForce ([ modules ] ++ config.boot.extraModulePackages);
}
