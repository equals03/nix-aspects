# Included case: aspect A explicitly includes aspect B; resolution merges both.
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
        base = {
          description = "Base aspect";
          nixos = {test.base = true;};
        };
        extended = {
          description = "Extended aspect including base";
          includes = ["base"];
          nixos = {test.extended = true;};
        };
      };
    }
  ];

  has-extended-path = builtins.hasAttr "extended" resolved;
  evaled-config = lib.evalModules {
    modules = [test-utils.test-options-module resolved.extended.nixos];
    specialArgs = {inherit lib;};
  };
  has-base-config = evaled-config.config.test.base or false;
  has-extended-config = evaled-config.config.test.extended or false;
in {
  included =
    test-utils.make-test "included"
    (has-extended-path && has-base-config && has-extended-config)
    "Expected 'extended' to merge both base and extended nixos config";
}
