# Cyclic-with-provider: consumer A includes provider P; P returns { includes = ["A"] }; cycle detected.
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
        # Provider (has args other than providers) - returns inline that includes consumer
        cyclic-provider = _arg: {
          includes = ["using-provider"];
          nixos = {test.from-provider = true;};
        };
        # Consumer - includes provider invocation
        using-provider = {providers}: {
          includes = [(providers.cyclic-provider {})];
          nixos = {test.from-consumer = true;};
        };
      };
    }
  ];

  has-consumer-path = builtins.hasAttr "using-provider" resolved;
  evaled-config = lib.evalModules {
    modules = [test-utils.test-options-module resolved.using-provider.nixos];
    specialArgs = {inherit lib;};
  };
  has-consumer-config = evaled-config.config.test.from-consumer or false;
  has-provider-config = evaled-config.config.test.from-provider or false;
in {
  cyclic-with-provider =
    test-utils.make-test "cyclic-with-provider"
    (has-consumer-path && has-consumer-config && has-provider-config)
    "Expected cyclic provider-consumer to resolve without infinite loop";
}
