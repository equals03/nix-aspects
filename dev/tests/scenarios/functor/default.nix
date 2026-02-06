# Functor case: resolved { class = ... } returns modules and aspects per spec.
# Covers: empty class=all, single-class key simplification, non-existent class, empty aspects.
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
        test1 = {
          description = "Has nixos and darwin";
          nixos = {test.v = "nixos";};
          darwin = {test.v = "darwin";};
        };
        test2 = {
          description = "Only nixos";
          nixos = {test.v = "nixos-only";};
        };
      };
    }
  ];

  # Call functor with different class filters
  all-classes = resolved {};
  single-darwin = resolved {class = "darwin";};
  multi-with-missing = resolved {class = ["darwin" "hjem"];};

  # #1: Empty class includes all classes from aspects
  all-has-nixos = builtins.hasAttr "nixos" all-classes.modules;
  all-has-darwin = builtins.hasAttr "darwin" all-classes.modules;
  all-aspects-keys = builtins.attrNames all-classes.aspects;

  # #2: Single class omits class from aspects key
  single-aspects-keys = builtins.attrNames single-darwin.aspects;
  single-has-test1 = builtins.hasAttr "test1" single-darwin.aspects;
  single-has-test2 = builtins.hasAttr "test2" single-darwin.aspects;
  single-no-class-in-key = !lib.any (k: lib.hasInfix "/" k) single-aspects-keys;

  # #3: Non-existent class: modules has class with {}; aspects has all pairs
  multi-modules-has-darwin = builtins.hasAttr "darwin" multi-with-missing.modules;
  multi-modules-has-hjem = builtins.hasAttr "hjem" multi-with-missing.modules;
  multi-darwin-aspects = builtins.attrNames (multi-with-missing.modules.darwin or {});
  multi-hjem-empty = (multi-with-missing.modules.hjem or {}) == {};
  multi-aspects-has-hjem-test1 = builtins.hasAttr "test1/hjem" multi-with-missing.aspects;
  multi-aspects-hjem-test1-empty = multi-with-missing.aspects."test1/hjem" == {};

  # #4: Modules skips empty aspects; aspects always has entry ({} when missing)
  multi-darwin-only-test1 = multi-darwin-aspects == ["test1"];
  multi-aspects-darwin-test2-empty = multi-with-missing.aspects."test2/darwin" == {};

  # #5: Module evaluation produces correct config
  darwin-module = multi-with-missing.modules.darwin.test1;
  evaled = lib.evalModules {
    modules = [test-utils.test-options-module darwin-module];
    specialArgs = {inherit lib;};
  };
  config-correct = evaled.config.test.v or null == "darwin";
in {
  functor =
    test-utils.make-test "functor"
    (all-has-nixos
      && all-has-darwin
      && single-has-test1
      && single-has-test2
      && single-no-class-in-key
      && multi-modules-has-darwin
      && multi-modules-has-hjem
      && multi-hjem-empty
      && multi-aspects-has-hjem-test1
      && multi-aspects-hjem-test1-empty
      && multi-darwin-only-test1
      && multi-aspects-darwin-test2-empty
      && config-correct)
    "Expected functor: empty=all classes, single=no prefix, missing class=empty, modules skip empty aspects";
}
