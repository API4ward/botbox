# All that differs between macOS (Docker Desktop), Linux, and Linux in WSL2 on Windows. box and tests/run.sh load this file,
# and nothing else asks on which computer it runs. Every platform sets the same names:
#   ACCOUNTS         folder with the logins
#   NOBODY           user of the login proxy, which must be able to read them
#   TOOLS            commands that box needs here, next to those it needs everywhere
#   START, GROUP, SERVE_HELP   what the owner has to do if Docker is off, Docker is forbidden, or tailscale serve fails
#   install_help     install_help <command...>: how to install them
#   lock             lock <file descriptor>: wait until no other ./box command holds it
#   listening        the TCP ports in use
#   clock            clock <seconds since 1970>: as date and time
#   size_in          size_in <backup>: the disk size that is written in it
#   adopt            adopt <folder>: give files that Docker made to the owner
#   room             bytes left on the drive, if Docker cannot know that; $DRIVE is its name
ACCOUNTS=$D/accounts DRIVE=

if [ "$(uname)" = Darwin ]; then
  NOBODY=65534:65534                        # Docker Desktop lets everybody read files of the Mac
  TOOLS=(lockf netstat)
  START="Open Docker Desktop, wait until it says that the engine is running, and try again"
  GROUP="Open Docker Desktop as the user who runs ./box, and try again"
  SERVE_HELP="Tailscale shows the reason above"
  install_help() {
    local i brew= docker=
    for i; do case $i in docker|buildx) docker=yes ;; *) brew="$brew $i" ;; esac; done
    [ -z "$docker" ] || echo "  Docker Desktop: https://docs.docker.com/desktop/setup/install/mac-install/"
    [ -z "$brew" ] || echo "  brew install$brew      (Homebrew: https://brew.sh)"; }
  lock() { lockf -s -t 0 "$1" || { echo "waiting for another ./box command to finish" >&2; lockf -s "$1"; }; }
  listening() { netstat -anp tcp | awk '/LISTEN/ { n = split($4, part, "."); print part[n] }'; }
  clock() { date -r "$1" '+%F %H:%M'; }
  size_in() { tar -xzOqf "$1" project/disk; }      # -q: stop after the first
  adopt() { :; }                            # they are the owner's already
  room() { :; }
  app=${BOX_TAILSCALE:-/Applications/Tailscale.app/Contents/MacOS/Tailscale}      # the app brings the command, but does not put it in PATH
  if ! command -v tailscale >/dev/null && [ -x "$app" ]; then tailscale() { TAILSCALE_BE_CLI=1 "$app" "$@"; }; fi
else
  NOBODY=$(id -u):$(id -g)                  # the owner's files are closed for all others
  TOOLS=(flock ss)
  START="Start it with: sudo systemctl enable --now docker"
  GROUP="Run: sudo usermod -aG docker $(id -un)   Then log out and in again. (This group can do on this computer what root can.)"
  SERVE_HELP="If it says that access is denied, run this once: sudo tailscale set --operator=$(id -un)"
  install_help() {      # the names are those of Debian and Ubuntu
    local i list= docker= apt="with the package manager of this Linux:"; ! command -v apt-get >/dev/null || apt="sudo apt update && sudo apt install"
    for i; do case $i in docker) docker="docker.io docker-buildx" ;; buildx) docker=${docker:-docker-buildx}; ! dpkg -s docker-ce >/dev/null 2>&1 || docker=docker-buildx-plugin ;;
      flock) list="$list util-linux" ;; ss) list="$list iproute2" ;; column) list="$list bsdextrautils" ;; *) list="$list $i" ;; esac; done
    [ -z "$list" ] || echo "  $apt$list"
    [ -z "$docker" ] || printf '  %s\n' "$apt $docker" "or, if there is no such package or it is older than version 26: https://docs.docker.com/engine/install/"; }
  lock() { flock -n "$1" || { echo "waiting for another ./box command to finish" >&2; flock "$1"; }; }
  listening() { ss -ltnH | awk '{ n = split($4, part, ":"); print part[n] }'; }
  clock() { date -d "@$1" '+%F %H:%M'; }
  size_in() { tar -xzOf "$1" --occurrence=1 project/disk; }
  adopt() { docker run --rm --network none -v "$1:/adopt" --entrypoint chown "$P" -R "$NOBODY" /adopt; }
  room() { :; }

  windows=/mnt/c/Windows/System32
  if grep -qi microsoft /proc/version && [ -d "$windows" ]; then
    [ -d /run/systemd/system ] || START="Write these two lines into /etc/wsl.conf, run \"wsl --shutdown\" in Windows, and open Ubuntu again: [boot] and systemd=true. Then: sudo systemctl enable --now docker"
    # Ports of Windows and of WSL are the same for 127.0.0.1.
    listening() { ss -ltnH | awk '{ n = split($4, part, ":"); print part[n] }'; "$windows/NETSTAT.EXE" -an -p TCP < /dev/null | awk '/LISTENING/ { n = split($2, part, ":"); print part[n] }'; }
    # All of Linux is one file on a Windows drive. It grows when needed, so Linux does not know how little room is left.
    DRIVE=${BOX_DRIVE:-/mnt/c}
    room() { df -B1 --output=avail "$DRIVE" | tail -1; }
    app=${BOX_TAILSCALE:-/mnt/c/Program Files/Tailscale/tailscale.exe}      # Tailscale runs in Windows
    if ! command -v tailscale >/dev/null && [ -e "$app" ]; then SERVE_HELP="Tailscale shows the reason above"; tailscale() { "$app" "$@" < /dev/null | tr -d '\r'; }; fi
  fi
fi
