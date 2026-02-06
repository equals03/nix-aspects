{
  outputs = inputs: import ./outputs.nix inputs;

  inputs = {
    nixpkgs-lib.url = "github:nix-community/nixpkgs.lib";
  };
}
