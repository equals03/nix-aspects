# Abstract case: abstract aspects are excluded from resolved output but merge into includers.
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
          description = "Abstract base (not exposed)";
          abstract = true;
          nixos = {test.base = true;};
        };
        auth = {
          description = "Concrete aspect including abstract base";
          includes = ["base"];
          nixos = {test.auth = true;};
        };
      };
    }
  ];

  # Abstract base must NOT appear in resolved
  has-auth-path = builtins.hasAttr "auth" resolved;
  no-base-path = !(builtins.hasAttr "base" resolved);

  # Auth's module must contain merged config from both base and auth
  evaled-config = lib.evalModules {
    modules = [test-utils.test-options-module resolved.auth.nixos];
    specialArgs = {inherit lib;};
  };
  has-base-config = evaled-config.config.test.base or false;
  has-auth-config = evaled-config.config.test.auth or false;

  # Resolve must not expose abstract aspect (base not in resolved paths)
  resolved-paths = builtins.attrNames (builtins.removeAttrs resolved ["__functor"]);
  base-not-in-paths = !(lib.elem "base" resolved-paths);
in {
  abstract =
    test-utils.make-test "abstract"
    (has-auth-path && no-base-path && has-base-config && has-auth-config && base-not-in-paths)
    "Expected abstract base to merge into auth but not appear in resolved output";
}
