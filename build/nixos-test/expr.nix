let
  flake = builtins.getFlake "git+file:///home/jiannlee22/Project/linux/denial-cezanne";
  extended = flake.nixosConfigurations.cezanne.extendModules {
    modules = [ ./ram-rootfs-module.nix ./test-module.nix ];
  };
in
extended.config.system.build.toplevel
