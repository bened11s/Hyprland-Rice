{
  description = "Dynamic Island: Hyprland-Rice mit eigener Quickshell-Oberflaeche";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      # CLI + Rust-Helfer
      packages.x86_64-linux.default = pkgs.callPackage ./nix/package.nix { };

      # alles, was ./install.sh unter Arch per --install-deps holt, samt Diensten
      nixosModules.default = import ./nix/module.nix self;

      # einzeln dazu: Login-Screen, Animationen beim Hochfahren und Ausschalten;
      # amdgpu-initrd laedt AMD-Grafik dafuer frueh genug
      nixosModules.login-screen = ./nix/login-screen;
      nixosModules.boot-splash = ./nix/boot-splash;
      nixosModules.amdgpu-initrd = ./nix/boot-splash/amdgpu.nix;

      # VM-Tests; default: frisches System, Rebuild, fertig
      checks.x86_64-linux = {
        default = pkgs.callPackage ./nix/test.nix { inherit self; };
        login-screen = import ./nix/login-screen/test.nix { inherit pkgs; };
        konten = import ./nix/login-screen/test-konten.nix { inherit pkgs; rice = self; };
        start = import ./nix/boot-splash/test-start.nix { inherit pkgs; };
        ausschalten = import ./nix/boot-splash/test.nix { inherit pkgs; };
      };
    };
}
