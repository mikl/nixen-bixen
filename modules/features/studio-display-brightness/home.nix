/**
  Apple Studio Display brightness in Noctalia, by way of a ddcutil shim.

  The Studio Display has no DDC/CI. Its brightness is set over a USB HID
  interface instead, which asdbctl speaks. Noctalia knows only two brightness
  backends, sysfs backlights and ddcutil, and its plugin API offers no way to
  add a third. So this puts a `ddcutil` in front of the real one that makes
  the Studio Display look like any other DDC monitor:

  - `detect` drops ddcutil's own "Invalid display" entry for it and lists it
    as a valid display instead, on the i2c bus ddcutil already associates
    with its connector.
  - `getvcp` and `setvcp` for feature 0x10 (brightness) on that bus go to
    asdbctl, answering in ddcutil's own output format.
  - Everything else, and every other monitor, goes to the real ddcutil.

  When asdbctl cannot reach the display (no USB tunnel, say), the display is
  left out of `detect`, so Noctalia shows no slider rather than a dead one.

  It depends on Noctalia's parsing of ddcutil's output: "Display N" headers,
  "I2C bus: /dev/i2c-N", "DRM_connector:", "Model:", and "current value"/
  "max value" from getvcp. If a Noctalia update stops listing the Studio
  Display, look there first. Run `ddcutil detect` to see what Noctalia sees.

  Only one Studio Display is supported: asdbctl is not told which one to
  address, and its --serial is the USB serial, which the EDID does not carry.

  The asdbctl udev rule (hidraw access for the logged-in user) is the NixOS
  half of this feature, in configuration.nix next to this file.
*/
{ ... }:
{
  flake.homeModules.studioDisplayBrightness =
    { lib, pkgs, ... }:
    let
      ddcutilShim = pkgs.writeShellApplication {
        name = "ddcutil";
        runtimeInputs = [
          pkgs.asdbctl
          pkgs.coreutils
          pkgs.gnugrep
        ];
        text = ''
          real=${lib.getExe pkgs.ddcutil}

          # The first subcommand word, and --bus N / --bus=N if given.
          cmd="" bus="" prev=""
          for a in "$@"; do
              if [ "$prev" = --bus ] || [ "$prev" = -b ]; then bus=$a; fi
              case "$a" in
                  --bus=*) bus=''${a#--bus=} ;;
                  detect | getvcp | setvcp) [ -z "$cmd" ] && cmd=$a ;;
              esac
              prev=$a
          done

          # "connector bus" for each connected Studio Display connector. The
          # EDID's manufacturer (APP: 06 10) and product code (0xae3a, little
          # endian) identify it; the connector's i2c-N directory is the bus
          # ddcutil reports for it.
          studio_displays() {
              local c d
              for c in /sys/class/drm/card*-*; do
                  [ "$(cat "$c/status" 2>/dev/null)" = connected ] || continue
                  [ "$(od -An -tx1 -j8 -N4 "$c/edid" 2>/dev/null | tr -d ' \n')" = 06103aae ] || continue
                  for d in "$c"/i2c-*; do
                      [ -d "$d" ] && echo "''${c##*/} ''${d##*/i2c-}"
                  done
              done
          }

          brightness() {
              { asdbctl get 2>/dev/null || true; } | grep -o '[0-9]\+' | tail -n1 || true
          }

          is_studio_bus() {
              local s; s=$(studio_displays); [ -n "$1" ] && grep -q " $1\$" <<<"$s"
          }

          case "$cmd" in
              detect)
                  out=$("$real" "$@") || status=$?
                  studio=$(studio_displays)
                  if [ -z "$studio" ] || [ -z "$(brightness)" ]; then
                      printf '%s\n' "$out"
                      exit "''${status:-0}"
                  fi
                  # ddcutil separates displays with blank lines. Keep every
                  # block except the Studio Display's own, and count the valid
                  # ones so the synthesized entry gets the next number.
                  n=0 block="" kept=""
                  flush() {
                      if [ -n "$block" ]; then
                          if ! grep -q 'Model: *StudioDisplay' <<<"$block"; then
                              kept+="$block"$'\n\n'
                              grep -q '^Display [0-9]' <<<"$block" && n=$((n + 1))
                          fi
                      fi
                      block=""
                  }
                  while IFS= read -r line; do
                      if [ -z "$line" ]; then flush; else block+="''${block:+$'\n'}$line"; fi
                  done <<<"$out"
                  flush
                  printf '%s' "$kept"
                  while read -r connector i2c; do
                      n=$((n + 1))
                      printf 'Display %d\n' "$n"
                      printf '   I2C bus:  /dev/i2c-%s\n' "$i2c"
                      printf '   DRM_connector:           %s\n' "$connector"
                      printf '   EDID synopsis:\n'
                      printf '      Mfg id:               APP - Apple Computer Inc\n'
                      printf '      Model:                StudioDisplay\n'
                      printf '      Product code:         44602  (0xae3a)\n'
                      printf '   VCP version:         2.2\n\n'
                  done <<<"$studio"
                  exit 0
                  ;;
              getvcp | setvcp)
                  if is_studio_bus "$bus"; then
                      # Positional arguments after the subcommand: feature
                      # code, and for setvcp the value.
                      pos=() seen="" skip=""
                      for a in "$@"; do
                          if [ -n "$skip" ]; then skip=""; continue; fi
                          case "$a" in
                              --bus | -b | --sleep-multiplier) skip=1; continue ;;
                              -*) continue ;;
                          esac
                          if [ -z "$seen" ]; then [ "$a" = "$cmd" ] && seen=1; continue; fi
                          pos+=("$a")
                      done
                      feature=$(printf '%s' "''${pos[0]:-}" | tr 'A-F' 'a-f')
                      case "$feature" in 10 | 0x10 | x10) ;; *)
                          echo "Feature ''${pos[0]:-} not supported on this display (ddcutil shim for Apple Studio Display)" >&2
                          exit 1
                          ;;
                      esac
                      if [ "$cmd" = getvcp ]; then
                          value=$(brightness)
                          [ -n "$value" ] || { echo "Display not found" >&2; exit 1; }
                          printf 'VCP code 0x10 (Brightness                    ): current value = %5d, max value = %5d\n' "$value" 100
                      else
                          asdbctl set "''${pos[1]:?setvcp needs a value}" >/dev/null
                      fi
                      exit 0
                  fi
                  ;;
          esac

          exec "$real" "$@"
        '';
      };
    in
    {
      # Above whichever plain ddcutil another module (the niri feature, for
      # Noctalia) puts on PATH.
      home.packages = [
        (lib.hiPrio ddcutilShim)
        pkgs.asdbctl
      ];
    };
}
