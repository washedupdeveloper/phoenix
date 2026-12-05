# The repository is public: everything in it must be safe to read. That makes one rule
# load-bearing -- a secret is a sops envelope, never a value -- and a rule nobody can
# enforce by remembering is a rule that will be broken quietly. This check is the rule, so
# a plaintext key or password committed to `vars/`, `sops/` or `docs/` fails the gate
# before anyone has to notice it in a browser.
_: {
  perSystem =
    { pkgs, ... }:
    {
      checks.repo-secrets =
        pkgs.runCommand "repo-secrets"
          {
            nativeBuildInputs = [
              pkgs.gnugrep
              pkgs.coreutils
            ];
            vars = ../../vars;
            sops = ../../sops;
            docs = ../../docs;
          }
          ''
            fail=0

            # Every `secret` blob clan writes must be a sops envelope. The public `value`
            # files beside them are not checked: they are addresses, hashes and versions.
            for f in $(find "$vars" "$sops" -type f -name secret); do
              if ! head -c 1 "$f" | grep -q '{' || ! grep -q '"sops"' "$f"; then
                echo "not a sops envelope: ''${f#"$PWD"/}"
                fail=1
              fi
            done

            # The escrow is a key, so it is an age file and nothing else. Every one is
            # checked: naming a single machine's escrow would leave the next machine's
            # unchecked, and a per-system module must not know a machine (`checks.shape`, R3).
            for k in "$sops"/escrow/*.age; do
              if ! head -c 18 "$k" | grep -q 'age-encryption'; then
                echo "the escrow is not age-encrypted: ''${k#"$PWD"/}"
                fail=1
              fi
            done

            # Nothing anywhere in the published surface may carry a private key, in any
            # format, in the clear.
            if grep -rIE 'AGE-SECRET-KEY-1|BEGIN [A-Z ]*PRIVATE KEY' "$vars" "$sops" "$docs"; then
              echo "a private key is present in the clear"
              fail=1
            fi

            if [ "$fail" = 0 ]; then
              touch "$out"
            else
              echo "repo-secrets: the repository would not be safe to publish"
              exit 1
            fi
          '';
    };
}
