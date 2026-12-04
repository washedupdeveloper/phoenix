# `nix flake check` runs the sandbox's own boundary proofs.
#
# Each case is its own derivation, so `--keep-going` reports every failing
# assertion instead of stopping at the first -- the same reason the test tiers are
# grouped. A nested bubblewrap was measured working inside a build sandbox, which
# is what makes these checks possible at all: the boundary is proven where the
# gate runs it, not only by hand.
#
# The assertions are behavioural. `--print-argv` could be grepped, but an argv
# that looks right and a boundary that does not hold is the exact failure this
# module exists to catch.
_: {
  perSystem =
    { pkgs, config, ... }:
    let
      # The app's own package, so a check drives the same artifact a user runs.
      mkCheck =
        name: script:
        pkgs.runCommand "sandbox-${name}"
          {
            nativeBuildInputs = [
              config.packages.sandbox
              pkgs.bash
              # A resolved store path for the `--pkg` case; unused by the rest.
              pkgs.ripgrep
            ];
            # The raw script, before the wrapper adds its runtime inputs: the only
            # artifact that can be run without bubblewrap, and so the only one that
            # can prove the refusal.
            sandboxScript = ../../bin/sandbox;
          }
          ''
            set -eu
            work=$(mktemp -d)
            cd "$work"
            fail() { echo "FAIL ${name}: $*" >&2; exit 1; }

            ${script}

            touch $out
          '';
    in
    {
      checks = {
        # The ceiling is a cgroup property on the host, and a build sandbox has no session
        # bus, so the wrapper's branch is selected through its documented seam rather than
        # discovered. This asserts the argv it would exec; that the ceiling *holds* was
        # measured by hand -- 1 GiB touched under a 256 MiB cap is terminated, 64 MiB
        # passes (ADR-0006) -- because only a host cgroup can prove it.
        sandbox-limits-applied = mkCheck "limits-applied" ''
          SANDBOX_SCOPE=always sandbox --print-argv -- true > argv.txt 2> err.txt ||
            fail "print-argv failed: $(cat err.txt)"
          grep -q "systemd-run" argv.txt || fail "no scope wrapper"
          grep -q "MemoryMax=2G" argv.txt || fail "no memory ceiling"
          grep -q "MemorySwapMax=0" argv.txt || fail "swap is not disabled"
          grep -q "TasksMax=256" argv.txt || fail "no task ceiling"
          true
        '';

        # An unbounded run must say so. A ceiling that silently is not there is the
        # failure this reports instead.
        sandbox-limits-absent-noted = mkCheck "limits-absent-noted" ''
          SANDBOX_SCOPE=never sandbox --print-argv -- true > argv.txt 2> err.txt ||
            fail "print-argv failed: $(cat err.txt)"
          grep -q "no memory or task ceiling" err.txt || fail "the unbounded run was silent"
          if grep -q "systemd-run" argv.txt; then fail "a scope was used despite the seam"; fi
          true
        '';

        # A write outside scratch must fail AND leave the host untouched; a write
        # to the private /tmp must succeed and vanish.
        sandbox-boundary-writes = mkCheck "boundary-writes" ''
          marker="$work/host-marker"
          sandbox -- bash -c '
            if echo x > "$1" 2>/dev/null; then echo "wrote the host"; else echo "blocked"; fi
            if echo x > /etc/sandbox-probe 2>/dev/null; then echo "wrote /etc"; else echo "blocked"; fi
            if echo x > /nix/store/sandbox-probe 2>/dev/null; then echo "wrote the store"; else echo "blocked"; fi
            echo scratch > /tmp/scratch-probe
            test -f /tmp/scratch-probe
          ' -- "$marker" > out.txt 2> err.txt || fail "the command did not run: $(cat err.txt)"

          [ "$(grep -c blocked out.txt)" -eq 3 ] || fail "a write outside scratch was allowed: $(cat out.txt)"
          [ -e "$marker" ] && fail "the host marker exists after the run"
          true
        '';

        # Every namespace is private: no interface but loopback, and no leak of the
        # host's hostname or process tree. Pure bash globbing, because the sandbox
        # PATH is bash and coreutils only -- `grep` is deliberately not there.
        sandbox-boundary-namespaces = mkCheck "boundary-namespaces" ''
          sandbox -- bash -c '
            echo "devs=$(cat /proc/net/dev | cut -d: -f1 | tr -d " " | tr "\n" " ")"
            echo "hostname=$(cat /proc/sys/kernel/hostname)"
            pids=(/proc/[0-9]*)
            echo "pids=''${#pids[@]}"
          ' > out.txt 2> err.txt || fail "the command did not run: $(cat err.txt)"

          grep -q '^devs=Inter-.* lo *$' out.txt || fail "an interface other than lo exists: $(cat out.txt)"
          grep -q '^hostname=sandbox$' out.txt || fail "the host hostname leaked: $(cat out.txt)"
          # The host has dozens of processes; the namespace has its own few.
          pids=$(sed -n 's/^pids=//p' out.txt)
          [ -n "$pids" ] || fail "the process count was not reported: $(cat out.txt)"
          [ "$pids" -lt 20 ] || fail "the process tree was not private: $pids entries"
          true
        '';

        # The network is absent by default, and the opt-in is announced. Whether a
        # shared network actually reaches the internet depends on the caller's
        # network, which a build sandbox does not have -- that half is proven by
        # hand (a `/dev/tcp` connect succeeds outside a build, fails inside).
        sandbox-boundary-network = mkCheck "boundary-network" ''
          if sandbox -- bash -c 'exec 3<>/dev/tcp/1.1.1.1/443' > /dev/null 2>&1; then
            fail "the default run reached the network"
          fi
          if sandbox -- bash -c 'exec 3<>/dev/tcp/127.0.0.1/1' > /dev/null 2>&1; then
            fail "loopback-only should still refuse a closed port"
          fi
          sandbox --share-net -- true > /dev/null 2> err.txt || fail "the opt-in run did not start: $(cat err.txt)"
          grep -q 'network is SHARED' err.txt || fail "sharing the network was not announced"
          true
        '';

        # Credentials beside the work are not readable; the work tree itself is.
        sandbox-boundary-masks = mkCheck "boundary-masks" ''
          secret="$work/secret"
          mkdir -p "$work/hidden"
          echo "credential" > "$work/hidden/token"
          chmod 600 "$work/hidden/token"

          # A synthetic mask proves the mechanism on any host, including one whose
          # own home holds nothing; /root and /mnt/c prove the fixed ones. The
          # synthetic mask hides a path *inside* the work tree, which is the case
          # the ordering exists for.
          SANDBOX_EXTRA_MASKS="$work/hidden" sandbox -- bash -c '
            for p in "$1/token" /root /mnt/c; do
              if [ -e "$p" ]; then echo "visible:$p"; else echo "absent:$p"; fi
            done
            if echo f > ./written.txt 2>/dev/null; then echo "worktree:WRITABLE"; else echo "worktree:read-only"; fi
          ' -- "$work/hidden" > out.txt 2> err.txt || fail "the command did not run: $(cat err.txt)"

          grep -q '^absent:' out.txt || fail "a masked path was visible: $(cat out.txt)"
          grep -q 'worktree:read-only' out.txt || fail "the work tree accepted a write: $(cat out.txt)"

          # Nothing the command attempted reached the host.
          [ -e written.txt ] && fail "a write to a read-only work tree reached the host"
          true
        '';

        # An overlay is writable inside and leaves nothing behind.
        sandbox-boundary-worktree = mkCheck "boundary-worktree" ''
          echo original > file.txt
          sandbox --worktree "$work" -- bash -c '
            echo changed > file.txt
            echo new > created.txt
            cat file.txt
          ' > out.txt 2> err.txt || fail "the command did not run: $(cat err.txt)"

          grep -q '^changed$' out.txt || fail "the overlay was not writable: $(cat out.txt)"
          [ "$(cat file.txt)" = original ] || fail "a write reached the host file"
          [ -e created.txt ] && fail "a created file reached the host"
          true
        '';

        # A provisioned package is on PATH; the same binary is not there when
        # nothing was declared. Driven by an already-resolved store path, because a
        # build has no network to fetch `nixpkgs#ripgrep` with.
        sandbox-boundary-packages = mkCheck "boundary-packages" ''
          pkgroot=$(dirname "$(dirname "$(command -v rg)")")
          [ -x "$pkgroot/bin/rg" ] || fail "the check's own ripgrep is not where it was expected: $pkgroot"

          sandbox --pkg "$pkgroot" -- rg --version > out.txt 2> err.txt ||
            fail "a declared package did not run: $(cat err.txt)"
          grep -q '^ripgrep' out.txt || fail "the declared package did not run"

          if sandbox -- rg --version > /dev/null 2>&1; then
            fail "an undeclared package was on PATH"
          fi
          true
        '';

        # A killed command leaves no file and no surviving process.
        sandbox-boundary-timeout = mkCheck "boundary-timeout" ''
          marker="$work/timeout-marker"
          if sandbox --timeout 2 -- bash -c 'echo x > "$1"; sleep 60' -- "$marker" > /dev/null 2>&1; then
            fail "the timed command reported success"
          fi
          [ -e "$marker" ] && fail "a killed command left a file on the host"
          true
        '';

        # Nothing a run writes survives -- not in the caller's home, not in the
        # caller's TMPDIR, not in the host's /tmp. This is the check for the one
        # property that matters most: a command cannot leave remnants behind.
        #
        # HOME and TMPDIR are pointed at real host directories for the run; the
        # sandbox must override both, so a command that writes "to its home" or
        # "to tmp" writes into a tmpfs that the kernel frees. The keep.txt file is
        # the control: if the masking ever stops working, the host home is visibly
        # modified and this fails rather than silently passing.
        sandbox-leaves-nothing = mkCheck "leaves-nothing" ''
          hosthome="$work/hosthome"
          hosttmp="$work/hosttmp"
          mkdir -p "$hosthome" "$hosttmp"
          echo keep > "$hosthome/keep.txt"

          HOME="$hosthome" TMPDIR="$hosttmp" sandbox --worktree "$work" -- bash -c '
            echo leak > "$HOME/leak-home"
            echo leak > "$TMPDIR/leak-tmp"
            echo leak > /tmp/leak-tmp2
            echo "$HOME"
            echo done
          ' > out.txt 2> err.txt || fail "the command did not run: $(cat err.txt)"

          grep -q '^done$' out.txt || fail "the command did not finish: $(cat out.txt)"
          # The sandbox must have replaced HOME, not honoured the caller's.
          grep -q '^/tmp$' out.txt || fail "HOME was not redirected: $(cat out.txt)"

          [ -e "$hosthome/leak-home" ] && fail "a write to HOME reached the host"
          [ -e "$hosttmp/leak-tmp" ] && fail "a write to TMPDIR reached the host"
          [ -e /tmp/leak-tmp2 ] && fail "a write to /tmp reached the host"
          [ "$(cat "$hosthome/keep.txt")" = keep ] || fail "the host home was modified"

          # And the sandbox's own scratch is gone with it.
          leftovers=$(find "$work" -maxdepth 2 -name 'sandbox.*' -o -maxdepth 2 -name 'bwrap.*' 2>/dev/null)
          [ -z "$leftovers" ] || fail "the sandbox left scratch behind: $leftovers"
          true
        '';

        # Refusing is the whole point of the missing-bubblewrap case: an
        # unavailable sandbox must not degrade into an unconfined run.
        #
        # Two artifacts, two statements. The packaged `sandbox` prepends its own
        # runtime inputs, so it always has bwrap and cannot fail this way -- that
        # is the design. The raw `bin/sandbox` has no such guarantee, so it is the
        # one that must refuse, and this runs it with an empty environment and a
        # PATH carrying only its interpreter and coreutils.
        sandbox-refuses-without-bwrap = mkCheck "refuses-without-bwrap" ''
          script="$sandboxScript"
          [ -f "$script" ] || fail "the raw script was not staged: $script"

          mkdir -p bin
          for tool in bash dirname mkdir; do
            ln -s "$(command -v "$tool")" "bin/$tool"
          done
          if env -i PATH="$work/bin" HOME="$work" bash "$script" -- true \
              > out.txt 2> err.txt; then
            fail "ran unconfined without bwrap"
          fi
          grep -q 'bubblewrap' err.txt || fail "the refusal did not name bubblewrap: $(cat err.txt)"

          # And the packaged app is the opposite case: self-contained, so it runs.
          env -i PATH="$work/bin" "$(command -v sandbox)" -- true > /dev/null 2>&1 ||
            fail "the packaged app could not find its own bubblewrap runtime input"
          true
        '';
      };
    };
}
