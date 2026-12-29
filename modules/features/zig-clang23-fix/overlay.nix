/**
  Let zig 0.16 bootstrap with Clang 23 on Darwin.

  Zig builds itself from a generated C file, zig2.c, which passes
  `uintptr_t *` where zig.h expects `uint64_t *`. On Darwin those are
  `unsigned long` and `unsigned long long`, distinct types even though both
  are 64-bit, and Clang 23 makes -Wincompatible-pointer-types an error by
  default. Downgrade it back to a warning. herdr, herdr-core and
  herdr-desktop depend on zig_0_16.

  Drop this once nixpkgs fixes it upstream.
*/
{
  flake.overlays.zigClang23Fix = final: prev: {
    zig_0_16 =
      if prev.stdenv.hostPlatform.isDarwin then
        prev.zig_0_16.overrideAttrs (old: {
          env = old.env // {
            NIX_CFLAGS_COMPILE = "-Wno-error=incompatible-pointer-types";
          };
        })
      else
        prev.zig_0_16;
  };
}
