# Path-based aspect: aspect defined via ./path import instead of inline module.
{
  pkgs,
  lib,
  aspects-lib,
  test-utils,
  ...
}: let
  resolved = aspects-lib.eval [
    {
      config.aspects = {
        database = ./database.nix;
      };
    }
  ];

  has-database-path = builtins.hasAttr "database" resolved;
  has-nixos-class = has-database-path && builtins.hasAttr "nixos" resolved.database;
  evaled-config = lib.evalModules {
    modules = [test-utils.test-options-module resolved.database.nixos];
    specialArgs = {inherit lib;};
  };
  config-correct = evaled-config.config.test.database or false;
in {
  path-aspect =
    test-utils.make-test "path-aspect"
    (has-database-path && has-nixos-class && config-correct)
    "Expected path-based aspect to resolve like inline module";
}
