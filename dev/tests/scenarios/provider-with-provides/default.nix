# Provider with provides: provider returns an aspect that has provides (nested children).
# The provides children should be in the registry and resolvable.
# Also tests provider-in-provides: when provides contains a provider (function), it must be invoked.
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
        # Provider that returns an aspect with provides (parent + static child)
        db-provider = {prefix}: {
          nixos = {test.db-parent = prefix;};
          provides = {
            replicas = {
              nixos = {test.db-replicas = prefix + "-replicas";};
            };
          };
        };
        # Provider that returns provides with a NESTED provider (function) - must be invoked
        api-provider = {env}: {
          nixos = {test.api-parent = env;};
          provides = {
            v2 = {version ? 2}: {
              nixos = {test.api-v2 = "${env}-v${toString version}";};
            };
            # v2 is a provider (function); invoked with {} or { version = N } for default
          };
        };
        # Consumer that includes both provider results
        app = {providers}: {
          includes = [
            (providers.db-provider {prefix = "prod";})
            (providers.api-provider {env = "staging";})
          ];
          nixos = {test.app = true;};
        };
      };
    }
  ];

  # Static provides: __inline__0/replicas
  has-inline-replicas-path = builtins.hasAttr "__inline__0/replicas" resolved;
  evaled-replicas = lib.evalModules {
    modules = [test-utils.test-options-module resolved."__inline__0/replicas".nixos];
    specialArgs = {inherit lib;};
  };
  has-db-parent = (evaled-replicas.config.test.db-parent or null) == "prod";
  has-db-replicas = (evaled-replicas.config.test.db-replicas or null) == "prod-replicas";

  # Provider-in-provides: __inline__1/v2 (nested provider must be invoked with args)
  has-inline-v2-path = builtins.hasAttr "__inline__1/v2" resolved;
  evaled-v2 = lib.evalModules {
    modules = [test-utils.test-options-module resolved."__inline__1/v2".nixos];
    specialArgs = {inherit lib;};
  };
  has-api-parent = (evaled-v2.config.test.api-parent or null) == "staging";
  has-api-v2 = (evaled-v2.config.test.api-v2 or null) == "staging-v2";

  has-app-path = builtins.hasAttr "app" resolved;
  evaled-app = lib.evalModules {
    modules = [test-utils.test-options-module resolved.app.nixos];
    specialArgs = {inherit lib;};
  };
  has-app-merged = evaled-app.config.test.app or false;
in {
  provider-with-provides =
    test-utils.make-test "provider-with-provides"
    (has-inline-replicas-path
      && has-db-parent
      && has-db-replicas
      && has-inline-v2-path
      && has-api-parent
      && has-api-v2
      && has-app-path
      && has-app-merged)
    "Expected provider's provides (static and nested provider) to be in registry and resolvable";
}
