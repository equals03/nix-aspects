# Consumer with provides: consumer (users/me) returns provides.with-packages.
# Matches: aspects.users.provides.me = {providers}: { provides.with-packages = {...}; nixos = {...}; }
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
        users = {
          provides = {
            me = {providers}: {
              provides = {
                "with-packages" = {
                  nixos = {test.with-packages = true;};
                };
              };
              nixos = {test.me-base = true;};
            };
          };
        };
      };
    }
  ];

  has-me-path = builtins.hasAttr "users/me" resolved;
  has-with-packages-path = builtins.hasAttr "users/me/with-packages" resolved;
  evaled = lib.evalModules {
    modules = [test-utils.test-options-module resolved."users/me/with-packages".nixos];
    specialArgs = {inherit lib;};
  };
  has-me-base = evaled.config.test.me-base or false;
  has-with-packages = evaled.config.test.with-packages or false;
in {
  consumer-with-provides =
    test-utils.make-test "consumer-with-provides"
    (has-me-path && has-with-packages-path && has-me-base && has-with-packages)
    "Expected consumer's provides (users/me/with-packages) to be in registry and resolvable";
}
