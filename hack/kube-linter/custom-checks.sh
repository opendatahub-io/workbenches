#!/usr/bin/env bash
# Fixture controls for the custom CEL checks in .kube-linter.yaml.
# Positive controls must fire; negative controls must stay silent.
#
# Usage: hack/kube-linter/custom-checks.sh [config]
#
# Requires go; downloads the pinned kube-linter on first use.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fixtures="$(cd "$(dirname "${BASH_SOURCE[0]}")/fixtures" && pwd)"
config="${1:-$root/.kube-linter.yaml}"
version="v0.8.3"

[ -f "$config" ] || { printf 'config not found: %s\n' "$config" >&2; exit 2; }

out='' status=0
run() {
  out="$(env GOFLAGS= GOWORK=off GOTOOLCHAIN=auto go run "golang.stackrox.io/kube-linter/cmd/kube-linter@$version" lint \
    --config "$config" --format plain "$1" 2>&1)" && status=0 || status=$?
}

failures=0
boolean_like_scalars='(y|Y|n|N|yes|Yes|YES|no|No|NO|on|On|ON|off|Off|OFF)'
assert() { # label check-name expected-count fixture
  local label="$1" check="$2" expected="$3" fixture="$4" count
  if grep -Eq ":[[:space:]]*${boolean_like_scalars}([[:space:]]+#.*)?\$" "$fixture"; then
    printf 'FAIL %s: fixture has an unquoted YAML 1.1 boolean-like scalar\n' "$label" >&2
    failures=$((failures + 1))
    return
  fi
  run "$fixture"
  if grep -qF 'no valid objects found' <<<"$out"; then
    printf 'FAIL %s: no valid objects found — fixture decoded to nothing\n' "$label" >&2
    failures=$((failures + 1))
    return
  fi
  count="$(grep -c "check: ${check}" <<<"$out" || true)"
  if [ "$status" -gt 1 ]; then
    printf 'FAIL %s: kube-linter exited %s (operational failure)\n' "$label" "$status" >&2
    failures=$((failures + 1))
  elif [ "$expected" -gt 0 ]; then
    if [ "$status" -ne 1 ]; then
      printf 'FAIL %s: positive control exited %s, expected 1\n' "$label" "$status" >&2
      failures=$((failures + 1))
    elif [ "$count" -eq "$expected" ]; then
      printf 'PASS %s: %s finding(s)\n' "$label" "$count"
    else
      printf 'FAIL %s: %s finding(s) for %s, expected %s\n' "$label" "$count" "$check" "$expected" >&2
      failures=$((failures + 1))
    fi
  elif [ "$count" -eq 0 ]; then
    # Negative: the named check must be silent; other checks may still fire.
    printf 'PASS %s: %s silent\n' "$label" "$check"
  else
    printf 'FAIL %s: negative control has %s finding(s) for %s\n' "$label" "$count" "$check" >&2
    failures=$((failures + 1))
  fi
}

assert 'no-system-group-binding fires' no-system-group-binding 1 \
  "$fixtures/no-system-group-binding-positive.yaml"
assert 'no-system-group-binding silent' no-system-group-binding 0 \
  "$fixtures/no-system-group-binding-negative.yaml"

assert 'sa-subject-namespace fires' sa-subject-namespace 1 \
  "$fixtures/sa-subject-namespace-positive.yaml"
assert 'sa-subject-namespace silent' sa-subject-namespace 0 \
  "$fixtures/sa-subject-namespace-negative.yaml"

assert 'sa-subject-exists fires' sa-subject-exists 1 \
  "$fixtures/sa-subject-exists-positive.yaml"
assert 'sa-subject-exists silent' sa-subject-exists 0 \
  "$fixtures/sa-subject-exists-negative.yaml"

exit "$failures"
