# Simple case: single top-level aspect with no includes or provides.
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
        simple = {
          description = "A simple aspect";
          nixos = {test.simple = true;};
        };
      };
    }
  ];

  has-simple-path = builtins.hasAttr "simple" resolved;
  has-nixos-class = has-simple-path && builtins.hasAttr "nixos" resolved.simple;
  evaled-config = lib.evalModules {
    modules = [test-utils.test-options-module resolved.simple.nixos];
    specialArgs = {inherit lib;};
  };
  config-correct = evaled-config.config.test.simple or false;
in {
  simple =
    test-utils.make-test "simple"
    (has-simple-path && has-nixos-class && config-correct)
    "Expected resolved 'simple' path with nixos class and correct merged config";
}
