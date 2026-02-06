# nix-aspects

Aspect-oriented evaluation library for organising modular NixOS, Darwin, and Home Manager configurations.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENCE.md)

## Prior Art

Inspired by [vic/flake-aspects](https://github.com/vic/flake-aspects).  
You should probably just go and use that :)

## Why?

Loved the idea, just wanted something that was exactly how *I* wanted it.

## Features

- **Multi-class**: `nixos`, `darwin`, `homeManager`, `hjem`, or custom
- **Includes**: Merge other aspects; resolution computes closure
- **Provides**: Nest children under parents (`parent.provides.child`); children auto-include parent
- **Abstract**: Mark aspects as abstract—only composable via includes
- **Path-based**: Use `./path.nix` instead of inline definitions
- **Provider/consumer**: Function aspects receive `providers`; providers are excluded from resolved output
- **Functor API**: `resolved { class = "nixos"; }` filters by class
- **Transpose**: Convert path→class to class→path
- **Resolve**: `aspects.path.class` or `(aspects { class = "nixos"; }).resolve "path"`

## Installation

```nix
{
  inputs.aspects.url = "github:equals03/nix-aspects";
  outputs = { self, nixpkgs, aspects, ... }: { /* use aspects.lib, aspects.flakeModule */ };
}
```

## Usage

### eval

```nix
resolved = aspects.lib.eval [{
  config.aspects = {
    vim-config = {
      nixos = { programs.vim.enable = true; };
      darwin = { programs.vim.enable = true; };
    };
    web-server = {
      includes = [ "base" ];
      nixos = { services.nginx.enable = true; };
    };
  };
}];

# Direct: resolved.vim-config.nixos
# Filtered: resolved { class = "nixos"; } → .modules.nixos, .aspects, .resolve
```

### transpose

```nix
transposed = aspects.lib.transpose resolved;
# { nixos = { vim-config = module; ... }; darwin = { ... }; }
```

### Flake module

```nix
flake-parts.lib.mkFlake { inherit inputs; } {
  flake = {
    nixosConfigurations.myHost = nixpkgs.lib.nixosSystem {
      modules = [
        aspects.flakeModules.default
        ./aspects.nix
        ({ aspects, lib, ... }: {
          imports = lib.attrValues ((aspects { class = "nixos"; }).modules.nixos);
        })
      ];
    };
  };
}
```

## API

| Function | Description |
|----------|-------------|
| `lib.eval` | Evaluate modules, resolve aspect tree. Returns callable with `.resolve`. |
| `lib.withNamespace` | NixOS module: `config.aspects`, `_module.args.aspects`. Use `null` for flat. |
| `lib.transpose` | Convert `{ path → { class → module } }` to `{ class → { path → module } }`. |

## Development

```bash
cd dev && nix flake check   # Run tests
cd dev && nix fmt           # Format (alejandra)
cd dev && nix develop .#default  # statix, deadnix, alejandra
```

## Licence

MIT — see [LICENCE.md](./LICENCE.md)
