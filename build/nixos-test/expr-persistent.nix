let
  flake = builtins.getFlake "git+file:///home/jiannlee22/Project/linux/denial-cezanne";
  extended = flake.nixosConfigurations.cezanne.extendModules {
    modules = [ ./persistent-test-module.nix ];
  };
in
extended.config.system.build.toplevel
