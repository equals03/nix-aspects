{
  pkgs,
  lib,
  ...
}: {
  # Minimal module providing a freeform test option for aspect config assertions.
  test-options-module = {lib, ...}: {
    options.test = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = {};
      description = "Test option for aspect config assertions.";
    };
  };

  # Helper to create a test derivation
  make-test = name: condition: message:
    if condition
    then
      pkgs.runCommand "test-${name}" {} ''
        echo "Test passed: ${name}"
        touch $out
      ''
    else throw "Test failed: ${name} - ${message}";
}
