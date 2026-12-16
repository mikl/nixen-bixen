/**
  Use the SSH agent of the most recent SSH login, wherever it came from.

  Each SSH login forwards its agent on a socket of its own, which dies with
  that login. herdr keeps one symlink for all its panes and points it at the
  agent of whichever client attached last. That can be an older login that
  is still alive but no longer answers, such as one left behind on another
  device, and then ssh-add and git signing hang.

  So sshd's per-login rc script points a stable symlink at each new login's
  agent, and fish swaps herdr's symlink for that one. Panes that are already
  open follow along, because the path stays the same.

  With ~/.ssh/rc present, sshd no longer runs xauth for X11 forwarding. That
  doesn't matter on a headless host.
*/
{ ... }:
{
  flake.homeModules.sshAgentLatest =
    { config, ... }:
    let
      latest = "${config.home.homeDirectory}/.ssh/agent-latest.sock";
      herdrAgent = "${config.home.homeDirectory}/.config/herdr/herdr.sock.agent";
    in
    {
      # sshd runs this with /bin/sh on every login, including non-interactive
      # ones such as herdr's client bridge. Logins without agent forwarding
      # have no socket and leave the link alone. Renaming a temporary link
      # into place swaps it atomically.
      home.file.".ssh/rc".text = ''
        if [ -S "$SSH_AUTH_SOCK" ]; then
          ln -sfn "$SSH_AUTH_SOCK" "${latest}.$$"
          mv -fT "${latest}.$$" "${latest}"
        fi
      '';

      programs.fish.shellInit = ''
        if test "$SSH_AUTH_SOCK" = "${herdrAgent}"
          set -gx SSH_AUTH_SOCK "${latest}"
        end
      '';
    };
}
