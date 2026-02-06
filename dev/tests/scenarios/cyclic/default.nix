# Cyclic aspects: A → B → C → A (3-deep cycle); resolution should succeed (cycles OK).
# Also: cycle through provides (alpha ↔ beta/child).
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
        alpha = {
          description = "Alpha aspect";
          includes = ["beta"];
          nixos = {test.alpha = true;};
        };
        beta = {
          description = "Beta aspect";
          includes = ["gamma"];
          nixos = {test.beta = true;};
          provides = {
            child = {
              description = "Beta child (cycle through provides)";
              includes = ["alpha"];
              nixos = {test.beta-child = true;};
            };
          };
        };
        gamma = {
          description = "Gamma aspect";
          includes = ["alpha" "beta/child"];
          nixos = {test.gamma = true;};
        };
      };
    }
  ];

  has-all-paths =
    builtins.hasAttr "alpha" resolved
    && builtins.hasAttr "beta" resolved
    && builtins.hasAttr "gamma" resolved
    && builtins.hasAttr "beta/child" resolved;

  evaled-alpha = lib.evalModules {
    modules = [test-utils.test-options-module resolved.alpha.nixos];
    specialArgs = {inherit lib;};
  };
  evaled-beta = lib.evalModules {
    modules = [test-utils.test-options-module resolved.beta.nixos];
    specialArgs = {inherit lib;};
  };
  evaled-gamma = lib.evalModules {
    modules = [test-utils.test-options-module resolved.gamma.nixos];
    specialArgs = {inherit lib;};
  };
  evaled-beta-child = lib.evalModules {
    modules = [test-utils.test-options-module resolved."beta/child".nixos];
    specialArgs = {inherit lib;};
  };

  has-all-three = config:
    (config.test.alpha or false)
    && (config.test.beta or false)
    && (config.test.gamma or false);

  has-alpha-and-beta-child = config:
    (config.test.alpha or false)
    && (config.test.beta-child or false);

  alpha-has-all = has-all-three evaled-alpha.config;
  beta-has-all = has-all-three evaled-beta.config;
  gamma-has-all = has-all-three evaled-gamma.config;
  beta-child-has-cycle = has-alpha-and-beta-child evaled-beta-child.config;
in {
  cyclic =
    test-utils.make-test "cyclic"
    (has-all-paths
      && alpha-has-all
      && beta-has-all
      && gamma-has-all
      && beta-child-has-cycle)
    "Expected 3-deep cyclic includes and cycle through provides to resolve";
}
