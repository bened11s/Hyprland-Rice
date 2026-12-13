# Die dynamic-island-CLI und die Rust-Helfer.
{ lib, rustPlatform, python3 }:

let
  dir = ../config/dynamic-island;
in
rustPlatform.buildRustPackage {
  pname = "dynamic-island";
  version = (lib.importTOML (dir + "/rust/cli/Cargo.toml")).package.version;

  src = lib.fileset.toSource {
    root = dir;
    fileset = lib.fileset.unions [
      (dir + "/rust")
      (dir + "/src")
      (dir + "/bin/dynamic-island")
      (dir + "/bin/dynamic-island-colours")
    ];
  };
  sourceRoot = "source/rust";
  cargoLock.lockFile = dir + "/rust/Cargo.lock";

  # fuer die Shebangs der Python-Teile (Farbrechnung, nicht portierte Befehle)
  buildInputs = [ (python3.withPackages (ps: [ ps.pillow ps.materialyoucolor ])) ];

  # Aufteilung wie im Repo: die Rust-CLI sucht das Python-Skript neben sich,
  # die Shell von der CLI aus nach ../src (Farbschemata) und ../rust/cli (Version)
  postInstall = ''
    share=$out/share/dynamic-island
    mkdir -p $share/bin
    cp -r ../src $share/
    cp ../bin/* $share/bin/
    install -Dm644 cli/Cargo.toml $share/rust/cli/Cargo.toml
    mv $out/bin/dynamic-island-rs $share/bin/
    ln -s $share/bin/dynamic-island-rs $out/bin/dynamic-island
  '';

  meta = {
    description = "CLI und Helfer der Dynamic-Island-Shell";
    homepage = "https://github.com/Gamecat-HD/Hyprland-Rice";
    license = lib.licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "dynamic-island";
  };
}
