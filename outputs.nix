inputs: let
  inherit (inputs.nixpkgs-lib) lib;
  aspects-lib = import ./lib {inherit lib;};
  flake-module = import ./flake-module;
in {
  lib = aspects-lib;
  flakeModule = flake-module;
  flakeModules = {
    default = flake-module;
    nix-aspects = flake-module;
  };

  __functor = self: self.lib.eval;
}
