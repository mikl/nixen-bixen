/**
  Use the SSH agent of the most recent SSH login, wherever it came from.

  Each SSH login forwards its agent on a socket of its own, which dies with
  that login. Terminals in herdr outlive logins, so they need a stable path:

  - herdr-core (`hc`) doesn't forward the client's environment. Its terminals
    get the core's own, which normally has no SSH_AUTH_SOCK at all.
  - The herdr TUI keeps one symlink for all its panes and points it at the
    agent of whichever client attached last. That can be an older login that
    is still alive but no longer answers, such as one left behind on another
    device, and then ssh-add and git signing hang.

  So sshd's per-login rc script points a stable symlink at each new login's
  agent, and herdr's terminals use that. Panes that are already open follow
  along, because the path stays the same.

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
      # leave the link alone. sshd starts it through the login shell, which
      # may already have defaulted SSH_AUTH_SOCK to the link itself (below);
      # linking it to itself would break it. Renaming a temporary link into
      # place swaps it atomically.
      home.file.".ssh/rc".text = ''
        if [ "$SSH_AUTH_SOCK" != "${latest}" ] && [ -S "$SSH_AUTH_SOCK" ]; then
          ln -sfn "$SSH_AUTH_SOCK" "${latest}.$$"
          mv -fT "${latest}.$$" "${latest}"
        fi
      '';

      # herdr-core takes its environment from a login shell, so this also
      # reaches agents and commands it starts without fish. SSH logins keep
      # the socket sshd gave them.
      home.sessionVariables.SSH_AUTH_SOCK = "\${SSH_AUTH_SOCK:-${latest}}";

      # An empty value means a core that started without the variable above.
      programs.fish.shellInit = ''
        if test -z "$SSH_AUTH_SOCK"; or test "$SSH_AUTH_SOCK" = "${herdrAgent}"
          set -gx SSH_AUTH_SOCK "${latest}"
        end
      '';
    };
}
