# Resolve case: functor.resolve "path" returns aspect or class-specific value.
# Covers: empty context (full aspect), single-class context, explicit class in path.
{
  pkgs,
  lib,
  aspects-lib,
  test-utils,
  ...
}: let
  eval-result = aspects-lib.eval [
    {
      config.aspects = {
        test1 = {
          description = "Has nixos and darwin";
          nixos = {test.v = "nixos";};
          darwin = {test.v = "darwin";};
        };
        test2 = {
          description = "Only nixos";
          nixos = {test.v = "nixos-only";};
        };
        nest = {
          description = "Nested aspect";
          provides = {
            child = {
              nixos = {test.v = "nest-nixos";};
              darwin = {test.v = "nest-darwin";};
            };
          };
        };
      };
    }
  ];

  # Evaluate a module to extract config.test.v (resolve returns NixOS modules)
  v-of = module:
    if module == {}
    then null
    else
      (lib.evalModules {
        modules = [test-utils.test-options-module module];
        specialArgs = {inherit lib;};
      })
      .config
      .test
      .v
      or null;

  # No context: resolve returns full aspect (all classes)
  all = eval-result {};
  full-aspect = all.resolve "test1";

  # Single-class context: resolve uses it when path has no class
  nixos-ctx = eval-result {class = "nixos";};
  darwin-ctx = eval-result {class = "darwin";};
  nixos-via-ctx = nixos-ctx.resolve "test1";
  darwin-via-ctx = darwin-ctx.resolve "test1";

  # Explicit class in path overrides context
  darwin-explicit = nixos-ctx.resolve "test1/darwin";
  nixos-explicit = darwin-ctx.resolve "test1/nixos";

  # Non-existent path throws
  missing-result = builtins.tryEval (all.resolve "nonexistent");

  # Non-existent class returns {}
  missing-class = all.resolve "test2/darwin";

  # Nested path
  nested-nixos = nixos-ctx.resolve "nest/child";
  nested-darwin-explicit = nixos-ctx.resolve "nest/child/darwin";
in {
  resolve =
    test-utils.make-test "resolve"
    (
      # No context: full aspect with all classes
      (builtins.hasAttr "nixos" full-aspect && builtins.hasAttr "darwin" full-aspect)
      # Single-class context: resolve returns a module (lambda)
      && (builtins.typeOf nixos-via-ctx == "lambda")
      && (v-of nixos-via-ctx == "nixos")
      && (v-of darwin-via-ctx == "darwin")
      # Explicit class overrides context
      && (builtins.typeOf darwin-explicit == "lambda")
      && (v-of darwin-explicit == "darwin")
      && (v-of nixos-explicit == "nixos")
      # Non-existent path throws
      && !missing-result.success
      # Non-existent class returns {}
      && (missing-class == {})
      # Nested
      && (v-of nested-nixos == "nest-nixos")
      && (v-of nested-darwin-explicit == "nest-darwin")
    )
    "Expected resolve: full aspect, context class, explicit class override, throw for missing path, {} for missing class";
}
