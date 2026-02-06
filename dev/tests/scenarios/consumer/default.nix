# Consumer case: consumer receives providers; provider invocation in includes merges into consumer.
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
        my-provider = {somearg}: {
          nixos = {test.provider-result = somearg;};
        };
        base = {
          description = "Base aspect";
          nixos = {test.base = true;};
        };
        using-provider = {providers}: {
          includes = ["base" (providers.my-provider {somearg = "injected";})];
          nixos = {test.consumer = true;};
        };
      };
    }
  ];

  has-consumer-path = builtins.hasAttr "using-provider" resolved;
  provider-not-in-output = !(builtins.hasAttr "my-provider" resolved);

  evaled-config = lib.evalModules {
    modules = [test-utils.test-options-module resolved.using-provider.nixos];
    specialArgs = {inherit lib;};
  };
  has-base-config = evaled-config.config.test.base or false;
  has-provider-result = (evaled-config.config.test.provider-result or null) == "injected";
  has-consumer-config = evaled-config.config.test.consumer or false;
in {
  consumer =
    test-utils.make-test "consumer"
    (has-consumer-path
      && provider-not-in-output
      && has-base-config
      && has-provider-result
      && has-consumer-config)
    "Expected consumer to merge base and provider result";
}
