{
  description = "NixOS + Denial userspace scaffold for Redmi K30 Ultra (cezanne, MT6885)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    cezanne-linux-port = {
      url = "github:JIAnnLee22/cezanne-linux-port";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      cezanne-linux-port,
    }:
    let
      system = "aarch64-linux";
      pkgs = import nixpkgs { inherit system; };
    in
    {
      nixosModules = {
        cezanne = import ./nixos/modules/cezanne.nix;
        denial-phone = import ./nixos/modules/denial-phone.nix;
        default = {
          imports = [
            self.nixosModules.cezanne
            self.nixosModules.denial-phone
          ];
        };
      };

      nixosConfigurations.cezanne = nixpkgs.lib.nixosSystem {
        system = system;
        modules = [
          self.nixosModules.cezanne
          self.nixosModules.denial-phone
          { cezanne.kernel.source = cezanne-linux-port; }
          ./nixos/configuration.nix
        ];
      };

      packages.${system} = {
        cezanne-kernel = pkgs.callPackage ./nixos/packages/cezanne-kernel.nix {
          kernelSource = cezanne-linux-port;
        };
        cezanne-modem = pkgs.callPackage ./nixos/packages/cezanne-modem.nix { };
        modemmanager-cezanne = pkgs.callPackage ./nixos/packages/modemmanager-cezanne.nix { };
        denial = pkgs.callPackage ./nixos/packages/denial-aarch64.nix { };
        denial-apps = pkgs.callPackage ./nixos/packages/denial-apps.nix { };
        libcamera-cezanne = pkgs.callPackage ./nixos/packages/libcamera-cezanne.nix { };
        cezanne-photo = pkgs.callPackage ./nixos/packages/cezanne-photo.nix { };
        snapshot-cezanne = pkgs.callPackage ./nixos/packages/snapshot-cezanne.nix {
          snapshot = pkgs.snapshot;
          libcamera-cezanne = pkgs.callPackage ./nixos/packages/libcamera-cezanne.nix { };
          cezanne-photo = pkgs.callPackage ./nixos/packages/cezanne-photo.nix { };
        };
      };
    };
}
