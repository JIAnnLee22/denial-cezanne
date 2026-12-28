let
  flake = builtins.getFlake "git+file:///home/jiannlee22/Project/linux/denial-cezanne";
  pkgs = flake.inputs.nixpkgs.legacyPackages.aarch64-linux;
in
pkgs.callPackage /home/jiannlee22/Project/linux/denial-cezanne/nixos/packages/cezanne-fp.nix { }
