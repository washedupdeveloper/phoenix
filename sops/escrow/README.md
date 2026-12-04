# Escrow

A machine's private key, encrypted to the user's keys. **Not deployed anywhere** — this
directory is not `sops/secrets/`, because nothing reads it at build or switch time. It
exists so that a lost or reinstalled machine can be given back the key that opens the
`vars/` already committed for it.

`workstation.age` is the key whose public half is `sops/machines/workstation/key.json`.

## Restoring a machine from it

```console
age -d -i ~/.config/sops/age/keys.txt sops/escrow/workstation.age \
  | sudo tee /var/lib/sops-nix/key.txt >/dev/null
sudo chown root:root /var/lib/sops-nix/key.txt && sudo chmod 600 /var/lib/sops-nix/key.txt
```

## Verifying it, which is the point

An escrow that decrypts to the wrong key is worse than none: it restores a machine that
cannot read its own vars. Measured 2026-12-04, the copy that had been committed since
September decrypted to `age1mykgezh…`, an **older** workstation key — still a recipient of
the existing var ciphertexts, so it looked fine, and it was not the machine's key. It was
replaced with the live key and now verifies:

```console
age -d -i ~/.config/sops/age/keys.txt sops/escrow/workstation.age \
  | age-keygen -y | diff - <(jq -r '.[0].publickey' sops/machines/workstation/key.json) && echo ok
```

Run that after any key rotation. Nothing in the gate can run it — decryption needs a key the
gate must not have — so it is a manual step, and it is cheap.

## Rotating a machine key

Generate the new key on the machine, replace `sops/machines/<name>/key.json` with its public
half, re-encrypt this escrow to the user keys, and re-generate every var for that machine.
The old ciphertexts stay readable only to the old key, which is why the escrow is replaced
last, not first.
