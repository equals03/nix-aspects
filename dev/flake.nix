{
  inputs = {
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    systems.url = "github:nix-systems/default";
  };

  outputs = inputs @ {
    flake-parts,
    systems,
    ...
  }:
    flake-parts.lib.mkFlake {inherit inputs;} ({lib, ...}: let
      aspects-lib = import ../lib {inherit lib;};
    in {
      debug = true;
      systems = import systems;

      perSystem = {pkgs, ...}: let
        testScenarios = import ./tests/scenarios {
          inherit pkgs lib aspects-lib;
        };
      in {
        formatter = pkgs.alejandra;
        checks = testScenarios;

        devShells.default = pkgs.mkShell {
          nativeBuildInputs = with pkgs; [statix deadnix alejandra];
        };
      };
    });
}
