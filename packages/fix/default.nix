{
  lib,
  stdenv,
  inputs,
  callPackage,
  ...
}:
# shortcut: tracks upstream master (v0.3.0 fails on follows cycles in our lock), go back to release binaries once a release after 0.3.0 ships
(callPackage "${inputs.fix-src}/nix/fix.nix" { }).overrideAttrs (old: {
  # MAP.POPULATE is Linux-only; it's just a prefault hint, so drop it on darwin
  postPatch =
    (old.postPatch or "")
    + lib.optionalString stdenv.hostPlatform.isDarwin ''
      substituteInPlace src/runtime/incremental.zig \
        --replace-fail ", .POPULATE = true }" " }"
    '';
  meta = old.meta // {
    homepage = "https://github.com/psyclyx/fix";
    mainProgram = "fix";
  };
})
