{
  discord,
  jq,
  lib,
  ...
}:

let
  source = lib.importJSON ./sources.json;

  # nixpkgs' pinned canary still uses the old module staging in
  # ~/.config/discordcanary/$version/modules. Canary 1.0.2573 reads the module
  # root from resources/build_info.json instead, so point it at the modules we
  # ship in the store. This is the same build_info patch nixpkgs applied after
  # this flake's nixpkgs pin.
  base = discord.override {
    pname = "discord-canary";
    inherit source;
    disableUpdates = false;
  };

  unwrappedDiscord = base.passthru.unwrappedDiscord.overrideAttrs (old: {
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ jq ];
    postInstall = (old.postInstall or "") + ''
      jq --arg root "$out/opt/DiscordCanary/modules" \
        '. + { localModulesRoot: $root }' \
        "$out/opt/DiscordCanary/resources/build_info.json" > build_info.json
      install -m444 build_info.json "$out/opt/DiscordCanary/resources/build_info.json"
    '';
  });
in
discord.override {
  pname = "discord-canary";
  inherit source;
  inherit unwrappedDiscord;
  disableUpdates = false;
}
