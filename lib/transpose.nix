# transpose: { <path> = { <class> = module; ... }; ... }
#        -> { <class> = { <path> = module; ... }; ... }
# Reorders resolved aspect structure for class-centric access (e.g. per NixOS/Nix Darwin system).
{lib}: let
  utils = import ./utils.nix {inherit lib;};
in
  resolved: let
    paths = utils.resolved-paths resolved;
    add-to-class = cls: path: module: acc:
      acc
      // {
        ${cls} = (acc.${cls} or {}) // {${path} = module;};
      };

    process-path = path: class-attrs: acc:
      builtins.foldl'
      (acc2: cls: add-to-class cls path class-attrs.${cls} acc2)
      acc
      (builtins.attrNames class-attrs);
  in
    builtins.foldl'
    (acc: path: process-path path resolved.${path} acc)
    {}
    paths
