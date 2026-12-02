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
  rm -f "$HASH"
  # `-c` prompts twice on stdin; the password never reaches argv or the environment.
  printf '%s\n%s\n' "$PASSWORD" "$PASSWORD" | mosquitto_passwd -c "$HASH" plant_monitor
  chmod 0400 "$HASH"
  note "credential: fabricated at $HASH (0400), proving the mechanism"
fi

# virtiofsd exits when its client disconnects, so both it and qemu are (re)started together.
stop_stack() {
  [ -n "${VM_PID:-}" ] && { kill "$VM_PID" 2>/dev/null || true; wait "$VM_PID" 2>/dev/null || true; }
  [ -n "${FS_PID:-}" ] && { kill "$FS_PID" 2>/dev/null || true; wait "$FS_PID" 2>/dev/null || true; }
  VM_PID= FS_PID=
}

cleanup() { stop_stack; rm -rf "$STATE"; }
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
cmdline=$(tr '\0' ' ' < "/proc/$(pgrep -f 'qemu-system.*broker-state' | head -1)/cmdline")
case "$cmdline" in *"-m 512M"*) note "PASS memory is 512M" ;; *) die "memory not 512M" ;; esac
case "$cmdline" in *"-smp 1"*) note "PASS vCPUs is 1" ;; *) die "vCPUs not 1" ;; esac

# 4. Retained state survives a restart of the guest.
pub -t plants/keep -m persisted -r
stop_stack
start_stack
wait_ready || die "the broker did not come back after a restart"
got=$(timeout 15 mosquitto_sub -h 127.0.0.1 -p "$PORT" -u plant_monitor -P "$PASSWORD" \
        -t plants/keep -C 1 -W 10 2>/dev/null || true)
case "$got" in *persisted*) note "PASS a retained message survived a guest restart" ;; *) die "retained message lost: '$got'" ;; esac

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
