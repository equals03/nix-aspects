# Provider-in-provider: provider A uses provider B via { providers, my-arg }.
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
        inner-provider = {x}: {
          nixos = {test.inner = x;};
        };
        outer-provider = {
          providers,
          prefix,
        }: {
          includes = [(providers.inner-provider {x = prefix + "-inner";})];
          nixos = {test.outer = prefix;};
        };
        using-both = {providers}: {
          includes = [(providers.outer-provider {prefix = "p1";})];
          nixos = {test.consumer = true;};
        };
      };
    }
  ];

  has-consumer-path = builtins.hasAttr "using-both" resolved;
  evaled-config = lib.evalModules {
    modules = [test-utils.test-options-module resolved.using-both.nixos];
    specialArgs = {inherit lib;};
  };
  has-inner = (evaled-config.config.test.inner or null) == "p1-inner";
  has-outer = (evaled-config.config.test.outer or null) == "p1";
  has-consumer = evaled-config.config.test.consumer or false;
in {
  provider-in-provider =
    test-utils.make-test "provider-in-provider"
    (has-consumer-path && has-inner && has-outer && has-consumer)
    "Expected outer provider to compose inner provider";
}
