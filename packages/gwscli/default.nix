{
  lib,
  stdenvNoCC,
  fetchurl,
  ...
}:
let
  system = stdenvNoCC.hostPlatform.system;
  # shortcut: Google only publishes unversioned URLs, so hashes break when upstream ships; re-prefetch then.
  platforms = {
    "aarch64-darwin" = {
      dir = "macos_silicon";
      hash = "sha256-Cpxu6ng6LJEaV2dywCJIhIpfRGv8dztouaUoIklfjEE=";
    };
    "x86_64-linux" = {
      dir = "linux";
      hash = "sha256-RDpJBcUh3xhISAX+bnicAqv3lDW0rI/qMhnrOjEVsdU=";
    };
  };

  platform = platforms.${system} or (throw "gwscli: unsupported system ${system}");
in
stdenvNoCC.mkDerivation {
  pname = "gwscli";
  version = "1.0.6";

  src = fetchurl {
    url = "https://dl.google.com/workspace-cli/${platform.dir}/gwscli";
    hash = platform.hash;
  };

  dontUnpack = true;

  installPhase = ''
    install -Dm755 $src $out/bin/gwscli
  '';

  meta = {
    description = "Official Google Workspace CLI";
    homepage = "https://developers.google.com/workspace/guides/workspace-cli";
    license = lib.licenses.unfree;
    mainProgram = "gwscli";
  };
}
