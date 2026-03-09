# Provided case: parent is always included for children; mkForce on includes
# does not exclude the parent (explicit includes are merged with the default).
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
              description = "Child aspect (parent always included)";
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
    (has-child-path && has-parent-config && has-child-config)
    "Expected 'parent/child' to always include parent (default merged with explicit includes)";
}
