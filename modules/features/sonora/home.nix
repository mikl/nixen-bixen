/**
  Sonora, a native music streaming client.

  Not in nixpkgs, so the package and the programs.sonora module come from
  its own flake. Settings stay out of here: the module merges whatever it
  is given into the app's settings file, and the keys it leaves alone
  (resume, window bounds) are the app's to keep.
*/
{ inputs, ... }:
{
  flake.homeModules.sonora =
    { ... }:
    {
      imports = [ inputs.sonora.homeModules.default ];

      programs.sonora.enable = true;
    };
}
