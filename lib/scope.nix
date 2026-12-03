# Scope resolution over clan's four-part export key.
#
# A key is `service:instance:role:machine`, and the fields it fills are what it is
# specific *about*. Specificity is that set, not its size: `a:b::` constrains the
# service and instance axes and `::c:` constrains the role axis, so neither is
# closer than the other even though one fills more fields. A key is closer than
# another only when it constrains everything the other does and something more
# (strict set inclusion). Two keys that constrain different axes are incomparable,
# and a query they both answer is ambiguous -- not a coin flip.
#
# Clan can filter (`selectExports` takes a predicate) and it can look up an exact
# key (`getExport`); neither decides between two matches. That decision is this
# file. It is a *selection* among candidates, not a replacement for
# `selectExports`, which returns the whole matching set.
#
# Deliberately not Den/Gen. Den's `nix/lib/fx.nix`, `nix/lib/schema.nix` and
# `nix/flake-packages.nix` call `builtins.fetchTarball`, so importing it keeps code
# outside `flake.lock` and needs the network to evaluate; `modules/outputs.nix` sets
# `systems = den.systems`, re-opening the platform contract this repository closed.
# Both statements are about importing Den, which is the only way Gen arrives; they
# are not per-library claims. See docs/adr/0004.
#
# Neron's `P*.I*` well-formedness is not implemented: clan's key is a product, not a
# path. `buildScopeKey { machineName = "jon"; }` is documented in clan's
# `lib/exports/exports.nix` and returns `":::jon"`, so a gap is meaningful and a
# prefix requirement would reject a form clan uses.
{ lib }:
let
  fields = [
    "service"
    "instance"
    "role"
    "machine"
  ];

  field =
    scope: name:
    let
      v = scope.${name} or "";
    in
    if v == null then "" else v;

  isFilled = v: v != "";

  # A target axis must be a string. `null` was documented here as "unconstrained"
  # and never implemented: it became "" and then excluded every key that fills the
  # axis, so a wildcard query matched nothing and reported "no entry". It is refused
  # now -- widening a query to "any value" is `selectExports`' job, and a resolver
  # that guessed would return an entry that is right for no particular machine.
  normalise =
    scope:
    lib.genAttrs fields (
      name:
      let
        v = scope.${name} or "";
      in
      if v == null then
        throw "scope: target axis '${name}' is null; omit the axis or give a string"
      else
        v
    );

  join = scope: lib.concatMapStringsSep ":" (field scope) fields;

  split =
    key:
    let
      parts = lib.splitString ":" key;
    in
    if lib.length parts != 4 then
      throw "scope: '${key}' is not a four-part key (service:instance:role:machine)"
    else
      lib.listToAttrs (lib.zipListsWith (name: value: { inherit name value; }) fields parts);

  # The axes a key constrains. Specificity lives here, not in the count below.
  filledFields =
    key:
    let
      parsed = split key;
    in
    lib.filter (name: isFilled parsed.${name}) fields;

  # A display convenience, and nothing else: two keys with different counts can be
  # incomparable, so this must never be used to rank one against the other.
  rank = key: lib.length (filledFields key);

  # A key matches when every axis it constrains equals the target's. An axis the key
  # leaves empty is a wildcard. `t` is already validated by `normalise`.
  matchesTarget =
    key: t:
    let
      k = split key;
    in
    lib.all (name: !(isFilled k.${name}) || k.${name} == t.${name}) fields;

  matches = key: target: matchesTarget key (normalise target);

  # Every matching entry, in attribute order (which carries no meaning). A `null` target
  # axis is refused only when some key fills that axis: matching short-circuits on the
  # axes a key leaves empty, so an unread axis is never forced. Forcing the target
  # eagerly is not an option -- the only caller builds it from
  # `config.networking.hostName`, and forcing that while a module's definitions are
  # collected recurses (measured; docs/adr/0005-scoped-aspects.md).
  # `test_a_wildcard_only_registry_answers_a_null_target` pins the consequence.
  candidates =
    { entries, target }:
    let
      t = normalise target;
    in
    # Not `deepSeq`: the target is usually built from `config.networking.hostName`,
    # and forcing it while a module evaluates that same config is an infinite
    # recursion (measured). Validation therefore happens when a comparison is made,
    # which is every case except an empty registry -- where there is nothing to
    # compare and the honest answer is the empty list.
    lib.mapAttrsToList (key: value: {
      inherit key value;
      rank = rank key;
    }) (lib.filterAttrs (key: _: matchesTarget key t) entries);

  # Strict set inclusion: `a` is closer than `b` when it constrains every axis `b`
  # does and at least one more.
  dominates =
    a: b:
    let
      fa = filledFields a;
      fb = filledFields b;
    in
    lib.all (name: lib.elem name fa) fb && fa != fb;

  # The maximality rule, on a list that is already built. `resolve` needs the candidate
  # list for its own error paths, so sharing this keeps one definition of "closest"
  # rather than two that can drift apart.
  maximalOf = all: lib.filter (c: !(lib.any (d: dominates d.key c.key) all)) all;

  # The candidates no other candidate dominates. More than one is a genuine
  # ambiguity: they constrain different axes and neither is closer.
  maximal =
    { entries, target }:
    maximalOf (candidates {
      inherit entries target;
    });

  resolve =
    {
      entries,
      target,
      what ? "scope",
    }:
    let
      all = candidates { inherit entries target; };
      # Derived from `all` rather than by calling `maximal`, which would build the
      # same candidate list a second time.
      top = maximalOf all;
    in
    if all == [ ] then
      throw "${what}: no entry matches '${join target}'"
    else if lib.length top > 1 then
      throw "${what}: ambiguous — ${
        lib.concatMapStringsSep " and " (c: "'${c.key}'") top
      } constrain different axes and none is closer for '${join target}'"
    else
      (lib.head top).value;
in
{
  inherit
    candidates
    dominates
    fields
    filledFields
    join
    matches
    maximal
    maximalOf
    normalise
    rank
    resolve
    split
    ;
}
