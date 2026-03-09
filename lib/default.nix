# Standalone library: eval and withNamespace for aspect-based module composition.
#
# Aspects organise configuration by concern (e.g. "database", "auth") rather than
# by target system. Each aspect declares modules for one or more classes (e.g. nixos,
# darwin). Resolution merges included aspects and produces modules for each class.
#
# Example (flat namespace):
#   aspects = {
#     database = {
#       description = "PostgreSQL configuration";
#       nixos = { services.postgresql.enable = true; };
#       darwin = { services.postgresql.enable = true; };
#       provides = { replicas = { nixos = { ... }; }; };
#     };
#   };
#
# Example (namespaced):
#   (aspects-lib.withNamespace "my") yields config.my.aspects and _module.args.my-aspects
{
  lib,
  specialArgs ? {},
}: let
  types = import ./types.nix {inherit lib specialArgs;};
  utils = import ./utils.nix {inherit lib;};
  prepare-aspects = import ./prepare-aspects.nix {inherit lib;};
  resolve = import ./resolve.nix {inherit lib;};
  transpose = import ./transpose.nix {inherit lib;};

  # Adds __functor to resolved for class-filtered access.
  # Call: resolved { class = "nixos"; } or resolved { class = ["nixos" "darwin"]; }
  #       Empty class includes all classes from any aspect.
  # Returns:
  #   modules = { <class> = { <path> = module; ... }; ... }  — always has each specified class; skips empty aspects
  #   aspects = { "<path>/<class>" = module; ... }          — or { "<path>" = ... } when single class
  #   Every (class, path) pair in aspects; missing yield {}. Modules: each class present, empty if none.
  with-resolved-functor = resolved:
    resolved
    // {
      __functor = _: {class ? [], ...}: let
        paths = utils.resolved-paths resolved;
        all-classes = lib.unique (
          builtins.concatLists (
            map (path: builtins.attrNames (resolved.${path} or {})) paths
          )
        );
        classes =
          if class == [] || class == null
          then all-classes
          else lib.toList class;

        single-class = builtins.length classes == 1;
        aspect-key = cls: path:
          if single-class
          then path
          else "${path}/${cls}";
        module-value = path: cls: resolved.${path}.${cls} or {};

        add-entry = cls: path: acc: let
          has-module = resolved.${path} ? ${cls};
          modules-update =
            if has-module
            then {
              ${cls} =
                (acc.modules.${cls} or {})
                // {${path} = resolved.${path}.${cls};};
            }
            else {};
        in
          acc
          // {
            modules = acc.modules // modules-update;
            aspects = acc.aspects // {${aspect-key cls path} = module-value path cls;};
          };

        process-path = path: acc:
          lib.foldl' (acc2: cls: add-entry cls path acc2) acc classes;

        initial-modules = lib.foldl' (acc: c: acc // {${c} = {};}) {} classes;
        result =
          lib.foldl'
          (acc: path: process-path path acc)
          {
            modules = initial-modules;
            aspects = {};
          }
          paths;

        # Resolve aspect path against the full registry (all aspects), not the filtered result.
        # Path format: "a/b/c" or "a/b/c/<class>". With single-class context, omit class to use it.
        context-class =
          if single-class
          then builtins.elemAt classes 0
          else null;
        do-resolve-impl = ctx: path-string: let
          parsed = utils.parse-aspect-path all-classes path-string;
          aspect-exists = builtins.hasAttr parsed.aspect-path resolved;
          node =
            if aspect-exists
            then resolved.${parsed.aspect-path}
            else throw "aspects: resolve references unknown aspect path `${parsed.aspect-path}`";
          # Use ctx when parsed.class is null; `or` only substitutes when attr is missing
          effective-class =
            if parsed.class != null
            then parsed.class
            else ctx;
        in
          if effective-class != null && node != {}
          then node.${effective-class} or {}
          else if effective-class != null
          then {}
          else node;

        resolve = (ctx: path-string: do-resolve-impl ctx path-string) context-class;
        # Partially apply context-class so each invocation captures its own value.
        final =
          result
          // {
            inherit resolve;
            __findFile = _: resolve;
          };
      in
        final;
    };

  eval = modules: let
    evaled = lib.evalModules {
      modules =
        [
          (withNamespace null)
        ]
        ++ (lib.toList modules);
      specialArgs = {
        inherit lib;
        moduleLocation = "<eval>";
      };
    };
  in
    with-resolved-functor (
      let
        prepared = prepare-aspects evaled.config.aspects;
      in
        resolve {
          aspects = prepared.aspects;
          providers = prepared.providers;
        }
    );

  withNamespace = namespace: {
    lib,
    config,
    moduleLocation ? "<eval>",
    ...
  }: let
    is-flat = namespace == "" || namespace == null;
    aspect-option = types.make-aspect-option moduleLocation;

    options =
      if is-flat
      then {aspects = aspect-option;}
      else {
        ${namespace} = lib.mkOption {
          type = lib.types.submodule {
            options.aspects = aspect-option;
            config = {};
          };
          default = {};
        };
      };

    aspects-config =
      if is-flat
      then config.aspects
      else config.${namespace}.aspects;

    # Flat: aspects.<name>. Namespaced: <namespace>-aspects.<name>. Each key is unique, no merge conflicts.
    args-key =
      if is-flat
      then "aspects"
      else "${namespace}-aspects";

    resolved = with-resolved-functor (
      let
        prepared = prepare-aspects aspects-config;
      in
        resolve {
          aspects = prepared.aspects;
          providers = prepared.providers;
        }
    );
  in {
    inherit options;
    config = {
      _module.args.${args-key} = resolved;
    };
  };
  # eval: Evaluates modules and returns the resolved aspect tree.
  # withNamespace: Returns a nixos module. Use null or "" for flat namespace.
  # transpose: Converts resolved structure from <aspect>.<class> to <class>.<aspect>.
in {
  inherit eval withNamespace transpose;
}
