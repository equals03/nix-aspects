# Provided case: child uses lib.mkForce on includes to exclude the parent.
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
              description = "Child aspect (mkForce excludes parent)";
              includes = lib.mkForce [];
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
  provided-mkforce =
    test-utils.make-test "provided-mkforce"
    (has-child-path && !has-parent-config && has-child-config)
    "Expected 'parent/child' with mkForce includes to exclude parent config";
}
