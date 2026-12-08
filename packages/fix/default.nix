{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  curl,
  libgit2,
  ...
}:
let
  system = stdenv.hostPlatform.system;
  hashes = {
    "aarch64-darwin" = "sha256-dSheUPIMMdDvwNE76f4Mz9anpirW8WWVBihWTMwr+ME=";
    "aarch64-linux" = "sha256-SPUG/XyJ9uRzDoqEZk+qLj/K8HHfA8xt8NRfDAf+NGw=";
    "x86_64-linux" = "sha256-04dfSx3nepsheAe6RKGChIyQl5zjwSnnlog68TgYaxk=";
  };
in
stdenv.mkDerivation rec {
  pname = "fix";
  version = "0.3.0";

  src = fetchurl {
    url = "https://github.com/psyclyx/fix/releases/download/v${version}/fix-v${version}-${system}.tar.gz";
    hash = hashes.${system} or (throw "fix: unsupported system ${system}");
  };

  # tarball ships read-only dirs, which breaks plain tar extraction
  unpackCmd = "tar xzf $curSrc --delay-directory-restore";

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = [
    curl
    libgit2
  ];

  # release binaries are built by upstream's nix and link curl/libgit2 by store path
  installPhase = ''
    mkdir -p $out
    cp -r bin share $out/
  ''
  + lib.optionalString stdenv.hostPlatform.isDarwin ''
    for lib in $(otool -L $out/bin/fix | awk '/\/nix\/store\/.*(libcurl|libgit2)/ {print $1}'); do
      case $lib in
        *libcurl*) new=${lib.getLib curl}/lib/libcurl.4.dylib ;;
        *libgit2*) new=${lib.getLib libgit2}/lib/$(basename $lib) ;;
      esac
      install_name_tool -change $lib $new $out/bin/fix
    done
  '';

  meta = {
    description = "Fast nIX language evaluator";
    homepage = "https://github.com/psyclyx/fix";
    license = lib.licenses.mit;
    mainProgram = "fix";
    platforms = builtins.attrNames hashes;
  };
}
