{
  lib,
  specialArgs,
  ...
} @ args:
(import ../lib {inherit lib specialArgs;}).withNamespace null args
