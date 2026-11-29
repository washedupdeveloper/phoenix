#!/usr/bin/env bash
# Prove every claim the sandbox makes, in one run.
#
#   bash scripts/proof-sandbox.sh
#
# Prints PASS/FAIL per scenario and exits with the number of failures, so it can
# be read by a human and used as a gate by a machine. It proves behaviour, not
# flags: nothing here greps an argv, it runs commands and checks the host after.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

M="PROOF$$"
PASS=0
FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL  %s  -> %s\n' "$1" "$2"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "got '$3', want '$2'"; fi; }
nonzero() { if [ "$2" -ne 0 ]; then ok "$1"; else bad "$1" "exited 0"; fi; }

H=$HOME
WT="$H/.cache/$M-wt"
TMPBEFORE=$(ls -d /tmp/tmp.* 2>/dev/null | wc -l)

echo "=== 1. exit status is the command's, not the sandbox's ==="
nix run .#sandbox -- sh -c 'exit 7' >/dev/null 2>&1; check "exit status 7 propagates" 7 "$?"
nix run .#sandbox -- true >/dev/null 2>&1;         check "success propagates as 0"  0 "$?"

echo "=== 2. writes to HOME, TMPDIR and /tmp do not reach the host ==="
nix run .#sandbox -- sh -c "echo leak > \$HOME/$M-home; echo leak > \$TMPDIR/$M-tmp; echo leak > /tmp/$M-abs" >/dev/null 2>&1
check "no $M-home in the host home" 0 "$(find "$H" -maxdepth 2 -name "$M-home" 2>/dev/null | wc -l)"
check "no $M-tmp in the host home"  0 "$(find "$H" -maxdepth 2 -name "$M-tmp"  2>/dev/null | wc -l)"
check "no $M-abs in the host /tmp"  0 "$(ls /tmp/"$M"-abs 2>/dev/null | wc -l)"
check "HOME is redirected" /tmp "$(nix run .#sandbox -- sh -c 'echo "$HOME"' 2>/dev/null | tail -1)"

echo "=== 3. the work tree cannot be changed on disk ==="
mkdir -p "$WT" && echo original > "$WT/f.txt"
nix run .#sandbox --worktree "$WT" -- sh -c 'echo changed > f.txt; echo new > created.txt; cat f.txt' >/dev/null 2>&1
check "host file unchanged after an overlay write" original "$(cat "$WT/f.txt")"
check "created file did not reach the host" 0 "$(ls "$WT/created.txt" 2>/dev/null | wc -l)"
nix run .#sandbox -- sh -c 'echo x > ./ro-probe' >/dev/null 2>&1
check "read-only work tree refused the write" 0 "$(ls ./ro-probe 2>/dev/null | wc -l)"

echo "=== 4. the boundary itself ==="
nix run .#sandbox -- sh -c 'exec 3<>/dev/tcp/1.1.1.1/443' >/dev/null 2>&1; nonzero "no network by default" "$?"
check "hostname is the sandbox's" sandbox "$(nix run .#sandbox -- sh -c 'cat /proc/sys/kernel/hostname' 2>/dev/null | tail -1)"
PIDS=$(nix run .#sandbox -- sh -c 'ls -d /proc/[0-9]* | wc -l' 2>/dev/null | tail -1)
[ "${PIDS:-999}" -lt 20 ] && ok "process tree is private ($PIDS procs)" || bad "process tree" "$PIDS procs"
nix run .#sandbox -- sh -c 'touch /nix/store/x' >/dev/null 2>&1; nonzero "the store refuses a write" "$?"
check "/root is an empty mask" 0 "$(nix run .#sandbox -- sh -c 'ls -A /root 2>/dev/null | wc -l' 2>/dev/null | tail -1)"

echo "=== 5. the devshell path (ease of use) ==="
DEV=$(nix run .#sandbox -- --devshell -- sh -c 'command -v nix' 2>/dev/null | tail -1)
case "$DEV" in
  /nix/store/*) ok "devshell tool resolves to the store ($DEV)" ;;
  *)            bad "devshell tool" "got '$DEV'" ;;
esac
WIN=$(nix run .#sandbox -- --devshell -- sh -c 'printf %s "$PATH" | tr ":" "\n" | grep -c mnt/c' 2>/dev/null | tail -1)
check "no Windows PATH entries leak into the sandbox" 0 "${WIN:-x}"

echo "=== 6. nothing survives the run ==="
check "no new scratch dirs in /tmp" "$TMPBEFORE" "$(ls -d /tmp/tmp.* 2>/dev/null | wc -l)"
check "no marker files anywhere in the home" 0 "$(find "$H" -maxdepth 3 \( -name "$M-home" -o -name "$M-tmp" -o -name "$M-abs" -o -name "$M-killed" \) 2>/dev/null | wc -l)"

echo "=== 7. a killed command leaves nothing ==="
nix run .#sandbox -- --timeout 2 -- sh -c "echo x > \$HOME/$M-killed; sleep 30" >/dev/null 2>&1
check "timed-out run reports 124" 124 "$?"
check "no file from the killed run" 0 "$(find "$H" -maxdepth 2 -name "$M-killed" 2>/dev/null | wc -l)"

echo "=== 8. refusals ==="
nix run .#sandbox -- --nonsense >/dev/null 2>&1; check "an unknown option is a refusal" 2 "$?"

echo "=== 9. the nix daemon is not a way out ==="
SOCK=$(nix run .#sandbox -- sh -c 'ls -A /nix/var/nix/daemon-socket 2>/dev/null | wc -l' 2>/dev/null | tail -1)
check "no daemon socket inside the sandbox" 0 "${SOCK:-x}"
NIXDIR=$(dirname "$(dirname "$(readlink -f "$(command -v nix)")")")
ADDED=$(nix run .#sandbox -- --pkg "$NIXDIR" -- sh -c 'echo probe > /tmp/p; nix store add-file /tmp/p 2>/dev/null' 2>/dev/null | tail -1)
case "$ADDED" in
  /nix/store/*) bad "a sandboxed client added a store path" "$ADDED" ;;
  *)            ok "a sandboxed client cannot add a store path" ;;
esac

rm -rf "$WT" 2>/dev/null
echo
echo "================ SUMMARY ================"
echo "PASS: $PASS    FAIL: $FAIL"
[ "$FAIL" -eq 0 ] && echo "RESULT: ALL SCENARIOS PASSED" || echo "RESULT: FAILURES PRESENT"
exit "$FAIL"
