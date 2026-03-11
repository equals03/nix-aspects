# Aspect type submodule and option definitions.
#
# Defines the Nix option/type model for aspects: submodule with description, path,
# includes, provides, and freeform class modules. Uses partition-attrs to separate
# option attrs from class attrs (e.g. nixos, darwin).
{
  lib,
  specialArgs ? {},
}: let
  inherit (lib) types;
  utils = import ./utils.nix {inherit lib;};

  # path-or-aspect-or-function :: type -> type
  # Wraps an aspect submodule type to accept path (imported), inline module, or function.
  # Functions bypass the submodule and are handled in pre-resolution (providers/consumers).
  # Function must be tried first: submodule accepts functions as NixOS modules.
  # Use raw + addCheck to store functions as-is (functionTo/submodule would process them).
  path-or-aspect-or-function = submodule-type:
    types.either
    (types.addCheck types.raw (v: builtins.isFunction v))
    (types.either
      (types.coercedTo types.path import submodule-type)
      submodule-type);

  # aspect-type-submodule :: moduleLocation -> submodule
  # Parametrised by moduleLocation for _file paths in add-info.
  make-aspect-type-submodule = moduleLocation: {
    name,
    path ? [],
    parent ? null,
    config,
    options,
    ...
  }: let
    current-path = path ++ [name];
    parent-path-string = lib.concatStringsSep "/" path;
    current-path-string = lib.concatStringsSep "/" current-path;
    known-options = builtins.attrNames options;

    # Partition config: option names (description, path, etc.) vs class names (nixos, darwin, etc.)
    partitioned = utils.partition-attrs (n: _: !lib.elem n known-options) config;
    class-names = builtins.attrNames partitioned.right;
  in {
    freeformType = utils.extend-type (types.lazyAttrsOf types.deferredModule) (_: prev: {
      merge = loc: defs: let
        merged = prev.merge loc defs;
      in
        lib.mapAttrs (utils.add-info moduleLocation current-path) merged;
    });

    options = {
      description = lib.mkOption {
        type = types.str;
        default = "";
        description = "Description of this aspect.";
        example = "PostgreSQL database configuration";
      };

      parent = lib.mkOption {
        type = types.nullOr types.raw;
        default = parent;
        readOnly = true;
        internal = true;
      };

      path = lib.mkOption {
        type = types.str;
        default = current-path-string;
        readOnly = true;
        internal = true;
      };

      classes = lib.mkOption {
        type = types.listOf types.str;
        default = class-names;
        readOnly = true;
        internal = true;
      };

      includes = lib.mkOption {
        type = types.listOf (types.either types.str types.attrs);
        default = lib.optionals (parent-path-string != "") [parent-path-string];
        description = "Other aspects to merge with this one. For children in provides, the parent is always included and merged with any explicit includes.";
        example = ["auth" "database/replicas"];
      };

      abstract = lib.mkOption {
        type = types.bool;
        default = class-names == [] && (config.includes or []) == [];
        description = "If true, this aspect cannot be used directly. Other aspects may include it, but it will not appear in modules or aspects output.";
        example = true;
      };

      provides = lib.mkOption {
        type = types.lazyAttrsOf (path-or-aspect-or-function (types.submoduleWith {
          modules = [(make-aspect-type-submodule moduleLocation)];
          specialArgs =
            specialArgs
            // {
              path = current-path;
              parent = config;
            };
        }));
        default = {};
        description = "Child aspects.";
        example = lib.literalExpression ''
          {
            replicas = {
              description = "Read replicas";
              nixos = { services.postgresql.settings.primary_conninfo = "..."; };
            };
          }
        '';
      };

      # Internal: per-node resolution for programmatic access; not used by lib/resolve.nix.
      resolve = lib.mkOption {
        type = types.functionTo types.attrs;
        default = args: let
          payload = utils.payload-from-node config;
          children =
            builtins.foldl'
            (acc: n: acc // (config.provides.${n}.resolve args))
            {}
            (builtins.attrNames (config.provides or {}));
        in
          {${config.path} = payload;} // children;
        readOnly = true;
        internal = true;
      };
    };
  };

  make-aspect-option = moduleLocation:
    lib.mkOption {
      type = types.lazyAttrsOf (path-or-aspect-or-function (types.submoduleWith {
        modules = [(make-aspect-type-submodule moduleLocation)];
        specialArgs =
          specialArgs
          // {
            parent = {};
            path = [];
          };
      }));
      default = {};
      description = "Aspect definitions. Each key is an aspect name; the value declares class modules and optionally nested aspects.";
      example = lib.literalExpression ''
        {
          database = {
            description = "PostgreSQL configuration";
            nixos = { services.postgresql.enable = true; };
            darwin = { services.postgresql.enable = true; };
          };
          auth = {
            description = "Authentication";
            nixos = { services.oauth2-proxy.enable = true; };
            includes = [ "database" ];
          };
        }
      '';
    };
in {
  inherit make-aspect-type-submodule make-aspect-option;
}
