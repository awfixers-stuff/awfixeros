{ config, pkgs, ... }:

let
  home = config.home.homeDirectory;
  bunBinary = "${home}/.bun/bin/bun";
  guardScript = pkgs.writeText "bun-guard.ts" (builtins.readFile ./bun-guard/guard.ts);
  launcher = pkgs.writeShellScript "bun-only-launch" ''
    tool="$(basename "$0")"
    exec ${bunBinary} ${guardScript} "$tool" "$@"
  '';
  # Shadow node/npm-family binaries from the NixOS system profile. This package
  # lands in the user profile, which precedes /run/current-system/sw/bin in
  # PATH. Each blocked command is a symlink to the same launcher; the guard
  # prints a machine-readable JSON error naming the bun/bunx replacement.
  guardPackage = pkgs.runCommand "bun-only-guard-1" { } ''
    mkdir -p $out/bin $out/libexec
    cp ${launcher} $out/libexec/bun-only-launch
    for command in node nodejs npm npx pnpm pnpx yarn yarnpkg corepack; do
      ln -s $out/libexec/bun-only-launch $out/bin/$command
    done
  '';
in
{
  home.packages = [ guardPackage ];
}
