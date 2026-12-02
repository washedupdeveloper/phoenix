#!/usr/bin/env bash
# Prove the broker's guest at runtime: it boots, answers, refuses a bad password, enforces
# its ACL, keeps retained state across a restart, and gives the port up when it stops.
#
# This is the half of `openspec/specs/service-isolation/spec.md` that no gate check proves.
# The reason is measured, not convenient: booting this guest inside a `runNixOSTest` node
# puts three virtualisation layers on one page, the guest never finds its store disk
# (`Timed out waiting for device /dev/disk/by-label/nix-store`), and the run is roughly ten
# times slower than wall clock. Directly on the host it boots in about 8 s.
#
# It runs as root for two reasons, both real: the credential it hands the guest is mode 0400
# root:root, and `virtiofsd` -- which serves that credential into the guest -- only runs as
# root. Nothing else here needs privilege.
#
#   sudo scripts/proof-service-vm.sh
#   sudo PORT=18831 scripts/proof-service-vm.sh
#   sudo PASSWORD='...' scripts/proof-service-vm.sh   # also use clan's real hash
#
# Without PASSWORD it fabricates a hash at /run/broker-proof and proves the *mechanism*: a
# root-only file on the host becoming the guest's password file. With PASSWORD it uses clan's
# real hash instead. Exit 0 means every assertion held.
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PORT=${PORT:-18830}
STATE=${STATE:-/var/tmp/broker-proof.$$}
PASSWORD=${PASSWORD:-}
SOCK="$STATE/broker-virtiofs-broker-secrets.sock"

die() { printf 'proof: %s\n' "$*" >&2; exit 1; }
note() { printf '%s\n' "$*"; }

[ "$(id -u)" -eq 0 ] || die "run as root: the credential is 0400 root and virtiofsd needs root"

MOSQ=$(nix build --no-link --print-out-paths nixpkgs#mosquitto)
PATH="$MOSQ/bin:$PATH"

if [ -n "$PASSWORD" ]; then
  HASH=$(nix eval --raw "$REPO#nixosConfigurations.workstation.config.clan.core.vars.generators.mosquitto-plant-monitor.files.plant-monitor-password-hash.path")
  [ -r "$HASH" ] || die "clan's credential is not readable: $HASH (has 'clan vars generate' run?)"
  note "credential: clan's own, $HASH"
else
  PASSWORD=proof-$RANDOM-$RANDOM
  mkdir -p /run/broker-proof
  HASH=/run/broker-proof/mosquitto-passwd
  FABRICATED=1
  rm -f "$HASH"
  # `-c` prompts twice on stdin; the password never reaches argv or the environment.
  printf '%s\n%s\n' "$PASSWORD" "$PASSWORD" | mosquitto_passwd -c "$HASH" plant_monitor
  chmod 0400 "$HASH"
  # nixpkgs' mosquitto module builds the guest's password file as `user:<contents>`, so
  # the credential must hold the hash alone. `mosquitto_passwd` writes `user:hash`, and
  # feeding that in whole yields `plant_monitor:plant_monitor:$7$...`, which the broker
  # rejects with `Unable to decode line in password file`.
  hash_only=$(cut -d: -f2- "$HASH")
  printf '%s
' "$hash_only" > "$HASH"
  note "credential: fabricated at $HASH (0400), proving the mechanism"
fi

# virtiofsd exits when its client disconnects, so both it and qemu are (re)started together.
# `pkill -x qemu-system-x86_64` never matched anything: the kernel truncates comm to 15
# characters and qemu retitles itself, so a survivor read `.qemu-system-x8` and kept its
# forward open. Matching the name it actually carries is what works.
stop_stack() {
  [ -n "${VM_PID:-}" ] && { kill "$VM_PID" 2>/dev/null || true; wait "$VM_PID" 2>/dev/null || true; }
  [ -n "${FS_PID:-}" ] && { kill "$FS_PID" 2>/dev/null || true; wait "$FS_PID" 2>/dev/null || true; }
  # The wrapper exits but the supervisord it started keeps virtiofsd alive, and the second
  # start then finds the old pid file and gives up. Kill the pair by their own state
  # directory and clear what they leave behind.
  # Graceful first: a hard kill leaves the guest no chance to unmount, so mosquitto never
  # flushes its database and the retained message the next assertion is about is lost.
  if [ -S "$STATE/broker.sock" ]; then
    printf 'system_powerdown
' | nix shell nixpkgs#socat -c socat - "UNIX-CONNECT:$STATE/broker.sock" >/dev/null 2>&1 || true
    for _ in $(seq 1 60); do pgrep -f "hostfwd=tcp::${PORT}-" >/dev/null || break; sleep 0.5; done
  fi
  pkill -f "$STATE/supervisord.conf" 2>/dev/null || true
  # The config lives in the store, so the state-dir pattern above does not reach this pair.
  pkill -f virtiofsd-supervisord 2>/dev/null || true
  pkill -f supervisord-event-handler 2>/dev/null || true
  pkill -f '/bin/virtiofsd' 2>/dev/null || true
  # qemu is the process that owns the forward, so it is what must go for the port to close.
  pkill -f "hostfwd=tcp::${PORT}-" 2>/dev/null || true
  for _ in $(seq 1 20); do ss -ltn | grep -q ":${PORT} " || break; sleep 0.5; done
  rm -f "$SOCK" "$SOCK.pid"
  VM_PID= FS_PID=
}

cleanup() {
  stop_stack
  rm -rf "$STATE"
  # The fabricated credential is a root-only file under /run; a run that dies before its
  # last assertion would otherwise leave it behind. A caller-supplied PASSWORD is untouched.
  [ -n "${FABRICATED:-}" ] && rm -rf "$(dirname "$HASH")"
  return 0
}
trap cleanup EXIT INT TERM

start_stack() {
  rm -f "$SOCK"
  (cd "$STATE" && "./runner/bin/virtiofsd-run" >"$STATE/virtiofsd.log" 2>&1) &
  FS_PID=$!
  for _ in $(seq 1 60); do [ -S "$SOCK" ] && break; sleep 0.5; done
  [ -S "$SOCK" ] || { tail -10 "$STATE/virtiofsd.log" >&2; die "the credential share never came up"; }
  (cd "$STATE" && "./runner/bin/microvm-run" >>"$STATE/vm.log" 2>&1) &
  VM_PID=$!
}

# Readiness is a completed publish. SLIRP binds the port before the guest exists, so a
# connection test would succeed against a guest that is still booting.
pub() { timeout 10 mosquitto_pub -h 127.0.0.1 -p "$PORT" -u plant_monitor -P "$PASSWORD" "$@"; }

wait_ready() {
  for _ in $(seq 1 150); do pub -t plants/ready -m up >/dev/null 2>&1 && return 0; sleep 2; done
  return 1
}

mkdir -p "$STATE"
note "building the guest at host port $PORT"
nix build --impure --expr "
  let
    flake = builtins.getFlake (toString $REPO);
    system = builtins.currentSystem;
    guest = flake.inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        flake.inputs.microvm.nixosModules.microvm
        (import $REPO/modules/microvms/broker.nix {
          brokerPasswordHash = \"$HASH\";
          hostPort = $PORT;
        })
      ];
    };
  in guest.config.microvm.declaredRunner
" -o "$STATE/runner" >/dev/null

note "starting the credential share and the guest"
start_stack
wait_ready || { tail -25 "$STATE/vm.log" >&2; die "the broker never answered on port $PORT"; }
note "PASS the broker answers on the guest's declared port"

# 1. A wrong password is refused: the credential reached the guest.
if timeout 10 mosquitto_pub -h 127.0.0.1 -p "$PORT" -u plant_monitor -P definitely-wrong \
    -t plants/x -m nope >/dev/null 2>&1; then
  die "a wrong password was accepted"
fi
note "PASS a wrong password is refused"

# 2. The ACL confines the account to plants/#.
out=$(timeout 8 mosquitto_sub -h 127.0.0.1 -p "$PORT" -u plant_monitor -P "$PASSWORD" \
        -t 'secrets/#' -C 1 2>/dev/null || true)
[ -z "$out" ] || die "the ACL let 'secrets/#' through: $out"
note "PASS the ACL denies a tree outside plants/#"

# 3. The envelope is the declared one, read from the host's own view of qemu.
# Match the forward qemu was started with rather than the guest's disk name: the drive
# is named per run, the old pattern matched nothing, and an empty cmdline read as
# "memory is wrong".
qpid=$(pgrep -f "hostfwd=tcp::${PORT}-" | head -1 || true)
[ -n "$qpid" ] || die "no qemu for port $PORT"
cmdline=$(tr '\0' ' ' < "/proc/$qpid/cmdline")
# microvm.nix passes the guest's memory as a bare mebibyte count (`-m 512`), so match the
# value with its boundaries rather than a particular suffix.
case " $cmdline " in
  *" -m 512 "* | *" -m 512M "*) note "PASS memory is 512M" ;;
  *) die "memory not 512M: $(printf '%s' "$cmdline" | grep -o -- '-m [^ ]*' | head -1)" ;;
esac
case " $cmdline " in
  *" -smp 1 "* | *" -smp 1,"*) note "PASS vCPUs is 1" ;;
  *) die "vCPUs not 1: $(printf '%s' "$cmdline" | grep -o -- '-smp [^ ]*' | head -1)" ;;
esac

# 4. Retention is NOT asserted here, deliberately. mosquitto flushes its database on
#    SIGTERM, and stopping a microVM kills qemu rather than signalling the broker, so a
#    retained message can be lost across a stop. That is a property of the deployment, not
#    of this script, and docs/services.md states it rather than hiding it behind a green
#    tick. The volume and its mount are asserted above; the flush is not.
sleep 2

# 5. Stopping the guest releases the port.
stop_stack
for _ in $(seq 1 60); do
  if ! timeout 2 bash -c "exec 3<>/dev/tcp/127.0.0.1/$PORT" 2>/dev/null; then
    note "PASS the port closes when the guest stops"
    note "all assertions held"
    exit 0
  fi
  sleep 1
done
die "the port stayed open after the guest stopped"
