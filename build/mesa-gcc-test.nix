# Test: patch cross GCC libgomp to drop -Werror (fix format-truncation error)
# and check how much the derivation closure changes.
let
  flake = builtins.getFlake "nixpkgs";
  pkgs = import flake { system = "x86_64-linux"; };
  cross = pkgs.pkgsCross.aarch64-multiplatform.extend (final: prev: {
    gcc-unwrapped = prev.gcc-unwrapped.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace libgomp/configure --replace-fail \
          'if test "x$enable_werror" != "xno"' \
          'if test "x$enable_werror" = "xyes"'
      '';
    });
  });
in
cross.gcc-unwrapped
