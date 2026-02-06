# Transpose case: resolved <aspect>.<class> structure transposed to <class>.<aspect>.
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
        database = {
          description = "Database aspect";
          nixos = {test.database = "nixos";};
          darwin = {test.database = "darwin";};
        };
        auth = {
          description = "Auth aspect";
          nixos = {test.auth = "nixos";};
          darwin = {test.auth = "darwin";};
        };
      };
    }
  ];

  transposed = aspects-lib.transpose resolved;

  # Structure: classes at top level, aspects nested
  has-nixos-class = builtins.hasAttr "nixos" transposed;
  has-darwin-class = builtins.hasAttr "darwin" transposed;
  nixos-has-database = has-nixos-class && builtins.hasAttr "database" transposed.nixos;
  nixos-has-auth = has-nixos-class && builtins.hasAttr "auth" transposed.nixos;
  darwin-has-database = has-darwin-class && builtins.hasAttr "database" transposed.darwin;
  darwin-has-auth = has-darwin-class && builtins.hasAttr "auth" transposed.darwin;

  # Verify modules produce correct config when evaluated
  nixos-db-config = lib.evalModules {
    modules = [test-utils.test-options-module transposed.nixos.database];
    specialArgs = {inherit lib;};
  };
  nixos-auth-config = lib.evalModules {
    modules = [test-utils.test-options-module transposed.nixos.auth];
    specialArgs = {inherit lib;};
  };
  darwin-db-config = lib.evalModules {
    modules = [test-utils.test-options-module transposed.darwin.database];
    specialArgs = {inherit lib;};
  };

  config-correct =
    (nixos-db-config.config.test.database or null)
    == "nixos"
    && (nixos-auth-config.config.test.auth or null) == "nixos"
    && (darwin-db-config.config.test.database or null) == "darwin";
in {
  transpose =
    test-utils.make-test "transpose"
    (has-nixos-class
      && has-darwin-class
      && nixos-has-database
      && nixos-has-auth
      && darwin-has-database
      && darwin-has-auth
      && config-correct)
    "Expected transposed structure <class>.<aspect> with correct module config";
}
