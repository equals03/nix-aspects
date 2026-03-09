# lib/resolve.nix — resolve aspect trees into path-indexed merged class modules
#
# Builds a registry from the aspect tree, computes include closures (cycles allowed),
# merges class modules per path, and outputs { "<path>" = { <class> = module; ... }; ... }.
# providers: map for invoking nested providers in inline provides.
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

  # Invoke a provider (function) with optional providers injection.
  invoke-provider = fn: providers: let
    base-args = {};
    needs-providers = (builtins.functionArgs fn) ? providers;
    full-args = base-args // (lib.optionalAttrs needs-providers {inherit providers;});
  in
    fn full-args;

  # Process inline provides: add path and default includes to each child, recurse.
  # When a child is a provider (function), invoke it to get the aspect record.
  # Returns { registry; counter } — registry extended with all provides descendants.
  process-inline-provides = parent-path: parent-node: registry: counter: providers: let
    provides-attrs = parent-node.provides or {};
    process-child = acc: name:
      if !(builtins.hasAttr name provides-attrs)
      then acc
      else let
        raw-child = provides-attrs.${name};
        # If child is a provider (function), invoke it to get the aspect record
        child =
          if utils.is-provider raw-child
          then invoke-provider raw-child providers
          else raw-child;
        child-path = "${parent-path}/${name}";
        child-classes = child.classes or utils.classes-from-inline child;
        child-node =
          child
          // {
            path = child-path;
            classes = child-classes;
            includes = lib.unique (
              (lib.optional (parent-path != "") parent-path)
              ++ (child.includes or [])
            );
          };
        with-child = acc.registry // {${child-path} = child-node;};
        with-descendants =
          if child-node ? provides && child-node.provides != {}
          then process-inline-provides child-path child-node with-child acc.counter providers
          else {
            registry = with-child;
            counter = acc.counter;
          };
      in {
        registry = with-descendants.registry;
        counter = with-descendants.counter;
      };
    folded =
      builtins.foldl' process-child {inherit registry counter;}
      (builtins.attrNames provides-attrs);
    processed-provides =
      builtins.mapAttrs
      (name: _: folded.registry."${parent-path}/${name}")
      provides-attrs;
  in {
    registry =
      folded.registry
      // {
        ${parent-path} =
          parent-node
          // {provides = processed-provides;};
      };
    counter = folded.counter;
  };

  # Resolve include item to path, extending registry if item is inline attrs.
  # When inline item has provides, process and add children to registry.
  resolve-include = item: registry: counter: providers:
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
      extended =
        if node ? provides && node.provides != {}
        then let
          r = process-inline-provides synthetic node registry counter providers;
        in {
          registry = r.registry;
          counter = counter + 1;
        }
        else {
          registry = registry // {${synthetic} = node;};
          counter = counter + 1;
        };
    in {
      registry = extended.registry;
      counter = extended.counter;
      path = synthetic;
    };

  # DFS over includes; unknown path throws; cycles allowed (visited stops expansion).
  # Includes may be strings (paths) or attrs (inline nodes); inline get synthetic paths.
  # Returns { registry; paths } — registry may be extended with virtual nodes.
  include-closure = registry: providers: start: let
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
            resolved = resolve-include item s.reg s.count providers;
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
  # Extend registry with all inline nodes (and their provides) discovered during closure.
  # Inline nodes are added when resolving includes; we need them in the registry for resolution.
  extend-registry = registry: providers: let
    paths = builtins.attrNames registry;
    closures = map (p: include-closure registry providers p) paths;
    merged = lib.foldl' (r: c: r // c.registry) registry closures;
  in
    if merged == registry
    then registry
    else extend-registry merged providers;
in
  # resolve :: { aspects, providers ? {} } -> { "<path>" = { <class> = module; ... }; ... }
  {
    aspects,
    providers ? {},
  }: let
    registry = extend-registry (make-registry aspects) providers;

    resolve-path = path: _node: let
      closure-result = include-closure registry providers path;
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
    lib.filterAttrs (
      path: _:
        !(registry.${path}.abstract or false)
        && !(lib.hasPrefix "__inline__" path)
    )
    resolved-full
