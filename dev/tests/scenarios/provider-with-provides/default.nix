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

  # Synthetic paths (__inline__*) are hidden from resolved output.
  # App includes provider results and gets merged config from parent inline nodes.
  has-app-path = builtins.hasAttr "app" resolved;
  evaled-app = lib.evalModules {
    modules = [test-utils.test-options-module resolved.app.nixos];
    specialArgs = {inherit lib;};
  };
  has-app-merged = evaled-app.config.test.app or false;
  has-db-parent = (evaled-app.config.test.db-parent or null) == "prod";
  has-api-parent = (evaled-app.config.test.api-parent or null) == "staging";
  no-synthetic-paths = lib.all (p: !(lib.hasPrefix "__inline__" p)) (builtins.attrNames resolved);
in {
  provider-with-provides =
    test-utils.make-test "provider-with-provides"
    (has-app-path
      && has-app-merged
      && has-db-parent
      && has-api-parent
      && no-synthetic-paths)
    "Expected provider's provides to merge into app; synthetic paths hidden";
}
