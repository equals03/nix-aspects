# Shared helpers for aspect resolution, type extensions, and structure handling.
# Used by types.nix, resolve.nix, default.nix, and transpose.nix.
{lib}: let
  # resolved-paths :: attrs -> [str]
  # Returns aspect path keys from a resolved structure, excluding __functor.
  resolved-paths = r: builtins.attrNames (removeAttrs r ["__functor"]);

  # parse-aspect-path :: [str] -> str -> { aspect-path :: str; class :: null | str }
  # Splits a path like "test/test1/test2" or "test/test1/test2/darwin" into aspect path and optional class.
  # If the last segment is in all-classes, it is treated as the class; otherwise the whole string is the path.
  parse-aspect-path = all-classes: path-string: let
    parts = lib.splitString "/" path-string;
    len = builtins.length parts;
    last-segment =
      if len > 0
      then builtins.elemAt parts (len - 1)
      else null;
    is-class-suffix = last-segment != null && lib.elem last-segment all-classes;
  in
    if len > 0 && is-class-suffix
    then {
      aspect-path = lib.concatStringsSep "/" (builtins.genList (i: builtins.elemAt parts i) (len - 1));
      class = last-segment;
    }
    else {
      aspect-path = path-string;
      class = null;
    };

  # payload-from-node :: { classes ? [], ... } -> { <class> = module; ... }
  # Extracts class modules from a node (aspect config or registry node).
  payload-from-node = node:
    builtins.listToAttrs (
      lib.filter (x: x != null) (
        map (cls:
          if node ? ${cls}
          then {
            name = cls;
            value = node.${cls};
          }
          else null)
        (node.classes or [])
      )
    );

  # add-info :: moduleLocation -> module-path -> class -> module -> {...}
  # Wraps a module with _class and _file for aspect resolution.
  # Returns identity for "generic" class; otherwise wraps in imports for shorthandOnlyDefinesConfig.
  # https://github.com/hercules-ci/flake-parts/issues/326
  add-info = moduleLocation: module-path: class: let
    identifiers = map lib.strings.escapeNixIdentifier module-path;
    path = lib.concatStringsSep "." identifiers;
  in
    if class == "generic"
    then module: module
    else
      module: {...}: {
        key = path;
        _class = class;
        _file = "${toString moduleLocation}#aspects.${path}.${lib.strings.escapeNixIdentifier class}";
        imports = [module];
      };

  # extend-type :: type -> (final -> prev -> attrs) -> type
  extend-type = type: extension:
    lib.fix (
      final: let
        prev = type;
      in
        prev // (extension final prev)
    );

  # is-consumer :: value -> bool
  # True if value is a function whose sole argument is "providers" (consumers receive providers map).
  is-consumer = v:
    builtins.isFunction v
    && (
      let
        args = builtins.functionArgs v;
      in
        builtins.length (builtins.attrNames args) == 1 && args ? providers
    );

  # is-provider :: value -> bool
  # True if value is a function that is not a consumer (providers return aspect records).
  is-provider = v:
    builtins.isFunction v && !(is-consumer v);

  # known-aspect-options :: [str]
  # Option names that are not class modules (nixos, darwin, etc.).
  known-aspect-options = [
    "description"
    "parent"
    "path"
    "classes"
    "includes"
    "abstract"
    "provides"
    "resolve"
  ];

  # classes-from-inline :: attrs -> [str]
  # Derives class names from an inline aspect attrs (provider result or similar).
  classes-from-inline = attrs:
    builtins.attrNames
    (
      partition-attrs (n: _: lib.elem n known-aspect-options) attrs
    ).wrong;

  # partition-attrs :: (name -> value -> bool) -> attrs -> { right = attrs; wrong = attrs }
  # Splits attrs by predicate: pred true -> right, pred false -> wrong.
  partition-attrs = pred: attrs:
    builtins.foldl' (acc: name: let
      v = attrs.${name};
      match = pred name v;
    in
      if match
      then {
        right = acc.right // {${name} = v;};
        inherit (acc) wrong;
      }
      else {
        inherit (acc) right;
        wrong = acc.wrong // {${name} = v;};
      })
    {
      right = {};
      wrong = {};
    }
    (builtins.attrNames attrs);
in {
  inherit add-info classes-from-inline extend-type is-consumer is-provider parse-aspect-path partition-attrs payload-from-node resolved-paths;
}
