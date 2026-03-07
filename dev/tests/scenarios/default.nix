{
  pkgs,
  lib,
  ...
} @ args: let
  test-utils = import ../test-utils.nix {inherit pkgs lib;};
  tests = [
    ./simple
    ./path-aspect
    ./abstract
    ./included
    ./provided-auto-include
    ./provided-mkforce
    ./cyclic
    ./transpose
    ./functor
    ./resolve
    ./provider
    ./consumer
    ./consumer-with-provides
    ./provider-in-provider
    ./provider-with-provides
    ./cyclic-with-provider
  ];

  scenarios = map (dir: import dir (args // {inherit test-utils;})) tests;
in
  lib.foldl' (acc: scenario: acc // scenario) {} scenarios
