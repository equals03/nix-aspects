# lib/prepare-aspects.nix — pre-resolution pipeline for providers and consumers
#
# Partitions aspect tree into providers (excluded from registry) and consumers (evaluated).
# Static aspects pass through. Consumers receive { providers } and can use provider
# invocations in includes.
{lib}: let
  utils = import ./utils.nix {inherit lib;};

  # Collect all providers recursively. Returns { "<path>" = func; ... }.
  collect-providers = aspects: path-prefix:
    builtins.foldl'
    (acc: name: let
      v = aspects.${name};
      full-path =
        if path-prefix == ""
        then name
        else "${path-prefix}/${name}";
    in
      if utils.is-provider v
      then acc // {${full-path} = v;}
      else if builtins.isAttrs v && v ? provides
      then acc // (collect-providers (v.provides or {}) full-path)
      else acc)
    {}
    (builtins.attrNames aspects);

  # Process tree: exclude providers, evaluate consumers, recurse into provides.
  process-tree = aspects: path-prefix: providers:
    builtins.listToAttrs (
      lib.filter (x: x != null) (
        map (name: let
          v = aspects.${name};
          full-path =
            if path-prefix == ""
            then name
            else "${path-prefix}/${name}";
        in
          if utils.is-provider v
          then null
          else if utils.is-consumer v
          then let
            evaluated = v {inherit providers;};
            classes = utils.classes-from-inline evaluated;
          in {
            inherit name;
            value =
              evaluated
              // {
                path = full-path;
                classes = evaluated.classes or classes;
                provides =
                  process-tree (evaluated.provides or {}) full-path providers;
              };
          }
          else if builtins.isAttrs v
          then let
            processed-provides =
              process-tree (v.provides or {}) full-path providers;
            # Children in provides need default includes and classes when missing
            # (raw attrs from consumer's evaluated provides bypass submodule)
            is-child = path-prefix != "";
            needs-default-includes = is-child && !(v ? includes);
            needs-default-classes = !(v ? classes) || v.classes == null || v.classes == [];
            extra =
              lib.optionalAttrs is-child {
                includes =
                  if needs-default-includes
                  then [path-prefix]
                  else (v.includes or []);
              }
              // lib.optionalAttrs (is-child && needs-default-classes) {
                classes = utils.classes-from-inline v;
              };
          in {
            inherit name;
            value =
              v
              // {
                path = v.path or full-path;
                provides = processed-provides;
              }
              // extra;
          }
          else null)
        (builtins.attrNames aspects)
      )
    );

  # Build provider map with injection: providers that expect "providers" get it injected.
  # Uses fix so providers can reference each other (provider-in-provider).
  build-providers-map = provider-fns:
    lib.fix (providers:
      builtins.mapAttrs
      (_name: fn: args: let
        base-args =
          if args == null
          then {}
          else args;
        # Only inject providers if the function expects it
        needs-providers = (builtins.functionArgs fn) ? providers;
        full-args = base-args // (lib.optionalAttrs needs-providers {inherit providers;});
      in
        fn full-args)
      provider-fns);
in
  # prepare-aspects :: attrs -> { aspects, providers }
  # Input: raw aspects from config (records, paths, functions).
  # Output: aspects tree for make-registry (providers excluded, consumers evaluated),
  #         and providers map for resolving nested providers in inline nodes.
  aspects: let
    raw-providers = collect-providers aspects "";
    providers = build-providers-map raw-providers;
  in {
    aspects = process-tree aspects "" providers;
    inherit providers;
  }
