# Provider case: providers are excluded from resolved output; they only exist during resolution.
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
      };
    }
  ];

  # Provider must NOT appear in resolved
  provider-not-in-output = !(builtins.hasAttr "my-provider" resolved);
  resolved-empty = builtins.length (builtins.attrNames (builtins.removeAttrs resolved ["__functor"])) == 0;
in {
  provider =
    test-utils.make-test "provider"
    (provider-not-in-output && resolved-empty)
    "Expected provider to be excluded from resolved output";
}
