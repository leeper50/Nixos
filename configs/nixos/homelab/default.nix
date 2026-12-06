{ lib, ... }:
{
  imports = builtins.filter (file: lib.hasSuffix ".nix" (toString file) && file != ./default.nix) (
    lib.filesystem.listFilesRecursive ./.
  );
}
