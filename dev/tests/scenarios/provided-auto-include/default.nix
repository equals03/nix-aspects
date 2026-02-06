# Provided case: child aspect automatically includes parent (default includes behaviour).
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
        parent = {
          description = "Parent aspect";
          nixos = {test.parent = true;};
          provides = {
            child = {
              description = "Child aspect (auto-includes parent)";
              nixos = {test.child = true;};
            };
          };
        };
      };
    }
  ];

  has-child-path = builtins.hasAttr "parent/child" resolved;
  evaled-config = lib.evalModules {
    modules = [test-utils.test-options-module resolved."parent/child".nixos];
    specialArgs = {inherit lib;};
  };
  has-parent-config = evaled-config.config.test.parent or false;
  has-child-config = evaled-config.config.test.child or false;
in {
  provided-auto-include =
    test-utils.make-test "provided-auto-include"
    (has-child-path && has-parent-config && has-child-config)
    "Expected 'parent/child' to auto-include parent and merge both configs";
}
