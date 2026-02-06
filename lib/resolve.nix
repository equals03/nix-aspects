# lib/resolve.nix — resolve aspect trees into path-indexed merged class modules
#
# Builds a registry from the aspect tree, computes include closures (cycles allowed),
# merges class modules per path, and outputs { "<path>" = { <class> = module; ... }; ... }.
{lib}: let
  utils = import ./utils.nix {inherit lib;};

  # Flatten the aspects tree into a registry: path -> node
  make-registry = aspects: let
    visit-node = node:
      {${node.path} = node;}
      // builtins.foldl'
      (acc: n: acc // visit-node node.provides.${n})
      {}
      (builtins.attrNames (node.provides or {}));
  in
    builtins.foldl'
    (acc: n: acc // visit-node aspects.${n})
    {}
    (builtins.attrNames aspects);

  # Resolve include item to path, extending registry if item is inline attrs.
  resolve-include = item: registry: counter:
    if builtins.isString item
    then {
      inherit registry counter;
      path = item;
    }
    else let
      synthetic = "__inline__${toString counter}";
      classes = utils.classes-from-inline item;
      node =
        item
        // {
          path = synthetic;
          classes = item.classes or classes;
        };
    in {
      registry = registry // {${synthetic} = node;};
      counter = counter + 1;
      path = synthetic;
    };

  # DFS over includes; unknown path throws; cycles allowed (visited stops expansion).
  # Includes may be strings (paths) or attrs (inline nodes); inline get synthetic paths.
  # Returns { registry; paths } — registry may be extended with virtual nodes.
  include-closure = registry: start: let
    visit-dfs = visited: reg: count: acc: p:
      if builtins.hasAttr p visited
      then {inherit visited reg count acc;}
      else if !(builtins.hasAttr p reg)
      then throw "aspects: includes references unknown aspect path `${p}`"
      else let
        node = reg.${p};
        includes = lib.unique (lib.filter (q: q != "" && q != null) (node.includes or []));
        initial = {
          visited = visited // {${p} = true;};
          inherit reg count;
          acc = lib.unique (acc ++ [p]);
        };
        folded =
          builtins.foldl' (s: item: let
            resolved = resolve-include item s.reg s.count;
            inner = visit-dfs s.visited resolved.registry resolved.counter [] resolved.path;
          in {
            inherit (inner) visited reg count;
            acc = lib.unique (s.acc ++ inner.acc);
          })
          initial
          includes;
      in
        folded;
    result = visit-dfs {} registry 0 [] start;
  in {
    registry = result.reg;
    paths = result.acc;
  };

  # Accumulates class -> [modules] for all paths in the closure.
  class-to-modules-map = registry: closure-paths:
    builtins.foldl' (acc: p: let
      payload = utils.payload-from-node registry.${p};
    in
      builtins.foldl' (acc2: cls:
        if payload ? ${cls}
        then acc2 // {${cls} = (acc2.${cls} or []) ++ [payload.${cls}];}
        else acc2)
      acc (builtins.attrNames payload))
    {}
    closure-paths;

  # Builds a module that imports all class modules for a given class.
  merged-class-module = class-to-modules: cls:
    if class-to-modules ? ${cls}
    then
      ({...}: {
        _class = cls;
        _file = ./resolve.nix;
        imports = class-to-modules.${cls};
      })
    else null;
in
  # resolve :: { aspects } -> { "<path>" = { <class> = module; ... }; ... }
  {aspects}: let
    registry = make-registry aspects;

    resolve-path = path: _node: let
      closure-result = include-closure registry path;
      closure-registry = closure-result.registry;
      closure-paths = closure-result.paths;
      all-classes = lib.unique (builtins.concatLists (map (p: closure-registry.${p}.classes or []) closure-paths));
      class-to-modules = class-to-modules-map closure-registry closure-paths;
      to-attr = cls: let
        m = merged-class-module class-to-modules cls;
      in
        if m == null
        then null
        else {
          name = cls;
          value = m;
        };
    in
      builtins.listToAttrs (lib.filter (x: x != null) (map to-attr all-classes));

    resolved-full = builtins.mapAttrs resolve-path registry;
  in
    lib.filterAttrs (path: _: !(registry.${path}.abstract or false)) resolved-full
