# Fork Delta Registry

Workbenches is a downstream fork of [`kubeflow/notebooks`](https://github.com/kubeflow/notebooks),
adapted for OpenShift. This file records **every intentional divergence** from upstream, why it
exists, who owns it, and — where applicable — what would let us drop it.

If you change something that differs from upstream, update this file in the same PR. A divergence
that is not recorded here is a bug, not a feature: the next person to resolve a merge conflict has
no way to tell a deliberate choice from an accident.

Tracked under [RHAI-50016](https://redhat.atlassian.net/browse/RHAI-50016).

---

## Upstream relationship

| | |
|---|---|
| Upstream repository | `github.com/kubeflow/notebooks` |
| Branch we track | `notebooks-v2` (the development branch) |
| Current sync point | upstream `v2.0.0` (`565ca5b7` on `notebooks-v2`) |

### We sync from the development branch, never from release tags

Upstream cuts release branches (`v2.0-branch`, `v2.0-beta-branch`, …) and **never merges them back**
into `notebooks-v2`. Merging a release tag therefore welds a dead-end side branch into our history
and leaves our merge base against `notebooks-v2` frozen at the point the release branch was cut.

Release branches carry no unique functional content. Every fix lands on `notebooks-v2` too; the only
release-branch-exclusive commits are version stamps touching `releasing/version/VERSION` and three
kustomization image tags. We apply our own version stamp and build our own images, so those commits
are irrelevant to us.

**Tags are lookup keys, not merge sources.** To sync "at tag `T`", find the `notebooks-v2` commit
whose patch-id matches `T`'s parent, and merge that commit:

A fresh clone has no upstream remote, so add one first. The name `kubeflow` is used
throughout this file; `upstream` is avoided because it usually means
`opendatahub-io/workbenches` in this project.

```bash
git remote add kubeflow https://github.com/kubeflow/notebooks.git
git fetch kubeflow notebooks-v2
git fetch kubeflow --tags          # needed to resolve <TAG> below

git rev-list --no-merges <LAST_SYNC>..kubeflow/notebooks-v2 | while read s; do
  [ "$(git show $s | git patch-id --stable | awk '{print $1}')" \
  = "$(git show <TAG>^ | git patch-id --stable | awk '{print $1}')" ] \
  && echo "dev equivalent: $s"
done
```

Known mappings:

| Upstream tag | Release commit | `notebooks-v2` equivalent |
|---|---|---|
| `v2.0.0-rc.0` | `cc039491` | `064dd90a` |
| `v2.0.0-rc.1` | `0a7a9b75` | `11abebb1` |
| `v2.0.0` | `fa2f9a3f` | `565ca5b7` |

### History: why this rule exists

Earlier syncs merged release tags, and one merged replayed copies of upstream commits rather than
the commits themselves. The result was that no real `notebooks-v2` commit after `bbeb6a75`
(2026-08-20) was reachable from `main`. The merge base stayed frozen for three months with no
visible symptom, and every sync re-presented already-applied upstream work as conflicts.

Repaired in [#119](https://github.com/opendatahub-io/workbenches/pull/119) with a `-s ours` merge
recording `064dd90a` as a parent — purely additive, zero file changes. That reduced the subsequent
v2.0.0 sync from 69 conflicted files to 13.

Two consequences worth remembering:

- **Never squash-merge a sync PR.** Squashing drops the second parent, silently reverting the
  lineage with no symptom until the next sync balloons.
- **The merge base must advance on every sync.** If it does not, the sync did not do what it
  looked like it did. A weekly drift check that reports it is in review
  ([#135](https://github.com/opendatahub-io/workbenches/pull/135)); until that lands,
  check it by hand after each sync with the commands above.

---

## Classification

Every entry below is classified as one of:

| Class | Meaning |
|---|---|
| **upstreamable** | Generic improvement with no OpenShift coupling. Should be contributed upstream and returned to us via sync. Carrying it downstream is temporary by intent. |
| **openshift-only** | Permanently ours. Upstream has no reason to take it. |
| **temporary** | Carried until a stated exit condition is met. Every entry must name that condition. |

**Rule of thumb:** if a change would make sense to a Kubernetes user who has never heard of
OpenShift, it is `upstreamable` and belongs upstream first.

---

## Ownership

Entries here are owned collectively by the approvers listed in the root
[`OWNERS`](./OWNERS) file. **Ask any one of them** — there is no per-entry assignee to look up.

This matters most during a sync. When a conflict lands in a file carrying deliberate divergence
and it is not obvious which side to take, the entry below tells you *what* the divergence is and
*why*; the approvers are who to ask when that still is not enough. Do not guess, and do not take
upstream's side by default — reverting a deliberate divergence during conflict resolution is the
failure mode this file exists to prevent.

Owners are deliberately not duplicated into this file. A second copy of the list goes stale the
first time the team changes, and then the stale copy is the one people read.

---

## Delta summary

Measured against `565ca5b7`, the `notebooks-v2` commit equivalent to upstream `v2.0.0`.

```
154 files changed, 11586 insertions(+), 2353 deletions(-)
```

| Area | Files | Added | Removed |
|---|---:|---:|---:|
| `workspaces/controller` | 46 | 4381 | 179 |
| `workspaces/frontend` | 31 | 2423 | 1024 |
| `.github` | 27 | 1099 | 845 |
| `workspaces/backend` | 24 | 1265 | 99 |
| `.tekton` | 5 | 238 | 0 |
| `developing` | 4 | 38 | 9 |
| Security/CI config (root) | 6 | 2124 | 0 |
| Project governance (root) | 8 | 10 | 192 |

Regenerate with:

```bash
git diff --stat 565ca5b7 main
```

> Roughly 2,800 lines of the frontend figure are `package-lock.json` and `package.json`
> (`+1898/−880` and `+64/−11`), carried by the Module Federation dependencies and the security
> floors recorded under Frontend below. The hand-written
> frontend divergence is far smaller than the raw number suggests.

---

## Controller

### `pkg/tls/` — OpenShift TLS profile and FIPS support

**Class:** `openshift-only`

ODH-owned package (`tls.go`, `proxy.go`, `watcher.go` + tests, ~1,750 lines incl. tests). Resolves
the cluster's TLS security profile from the OpenShift `config.openshift.io` `APIServer` resource,
maps it to cipher suites and TLS versions for the kube-rbac-proxy sidecar, watches the profile for
changes, and detects FIPS mode.

Hard-coupled to `config.openshift.io`, which does not exist on vanilla Kubernetes. Already cleanly
separated, and it has never produced a merge conflict — this is the structural shape the rest of
the OpenShift code should move toward.

### Gateway API support as an alternative to Istio

**Class:** `upstreamable` · **Upstream issue:** _not yet filed_

Adds `--use-kube-gateway`, `--kube-gateway-name`, `--kube-gateway-namespace`; generates
`gatewayv1.HTTPRoute` and `gatewayv1beta1.ReferenceGrant`; adds `CopyHTTPRouteFields` and
`CopyReferenceGrantFields` helpers. Mutually exclusive with upstream's `--use-istio`.

Gateway API is upstream Kubernetes, not OpenShift. Upstream currently supports only Istio, and an
alternative ingress path is plausibly of general interest. **This is our strongest upstream
candidate** and the largest single chunk of avoidable divergence in the controller.

### kube-rbac-proxy sidecar injection

**Class:** `upstreamable` (mechanism) / `openshift-only` (TLS wiring)

`generateKubeRBACProxySidecar`, `generateKubeRBACProxyService`, `generateKubeRBACProxyConfigMap`,
`generateKubeRBACProxyClusterRoleBinding`, `kubeRBACProxySidecarNeeded`, plus the
`--kube-rbac-proxy-image` flag. Required when Gateway API is in use, to authenticate requests
reaching the workspace.

kube-rbac-proxy is a generic Kubernetes component; the sidecar mechanism is not OpenShift-specific.
Its coupling to `pkg/tls` for cipher configuration is. Split the two when proposing upstream.

### `internal/controller/workspace_controller.go` — inline reconciler changes

**Class:** mixed

`+862/−78`. The highest-conflict file in the repository, and the one upstream also changes most —
it conflicted in the v2.0.0 sync and will conflict in every future one. Carries the inline call
sites for everything above.

**Primary target of [RHAI-50023](https://redhat.atlassian.net/browse/RHAI-50023).** The goal is to
reduce its delta toward zero by moving logic into ODH-owned packages invoked from narrow, stable
hook points.

### `cmd/main.go` — flag and scheme wiring

**Class:** mixed

`+142/−23`. Registers the Gateway API schemes, adds the flags above, validates mutually exclusive
options. Append-shaped and low-conflict; the intended long-term home for OpenShift wiring once
logic moves out of the reconciler.

### `internal/helper/helper.go` — resource comparison helpers

**Class:** `upstreamable`

Adds `CopyHTTPRouteFields`, `CopyReferenceGrantFields`, `CopyConfigMapFields`,
`replaceStringMapFields`, following upstream's existing `Copy*Fields` convention. Generic; should
travel upstream with the Gateway API work.

### Kustomize components and overlays

**Class:** `openshift-only`

Additive, zero-conflict, and the pattern to follow for all future OpenShift configuration:

| Path | Purpose |
|---|---|
| `components/gateway/` | Gateway API manager and RBAC patches |
| `components/openshift-rbac/` | OpenShift user ClusterRoles |
| `components/openshift-webhook/` | Webhook cert, service, and NetworkPolicy patches |
| `overlays/openshift/` | OpenShift deployment overlay, metrics NetworkPolicy |
| `overlays/openshift/rbac/tls/` | TLS profile ClusterRole and binding |
| `overlays/gateway/` | Gateway API overlay and `params.env` |

**No OpenShift concern should require editing a shared base manifest.** If you find yourself doing
that, add a component instead.

---

## Backend

**Class:** mixed

| Change | Class | Notes |
|---|---|---|
| `api/user_handler.go` | `openshift-only` | User identity endpoint for ODH dashboard integration |
| `cmd/odh_contract_harness.go` | `openshift-only` | ODH API contract verification harness |
| `cmd/mock_k8s_enabled.go` / `mock_k8s_disabled.go` | `upstreamable` | Build-tag-gated mock Kubernetes mode for local dev and tests |
| `internal/integrations/kubernetes/testenv/` | `upstreamable` | Shared envtest setup helper |
| `internal/auth/authentication.go` + test | `openshift-only` | OpenShift auth integration |
| `internal/server/server.go` + test | mixed | Route registration for the above |
| `internal/repositories/pvcs/repo.go` | `openshift-only` | Adds `LabelOdhDashboard: "true"` to created PVCs so the ODH dashboard can discover them |
| `openapi/`, `api/app.go`, `api/constants/paths.go` | follow-on | Generated/wired from the above |

The new test infrastructure (`testenv`, `server_test.go`, `authentication_test.go`) is largely
generic and worth offering upstream regardless of the rest.

---

## Frontend

**Class:** `openshift-only`

Almost entirely ODH dashboard integration via Module Federation:

| Path | Purpose |
|---|---|
| `src/odh/NotebooksWrapper.tsx` | Entry point when embedded in the ODH dashboard |
| `src/odh/WorkspacesProjectDetailsTab.tsx` | Workspaces tab inside an ODH project |
| `src/bootstrap.tsx`, `src/index.tsx` | Module Federation bootstrap split |
| `config/moduleFederation.js` | Federation configuration |
| `src/app/components/NamespaceSelector.tsx` | Namespace selection for the embedded context |
| `src/generated/User.ts`, `data-contracts.ts` | Generated from the backend user endpoint |
| `package.json`, `package-lock.json` | Module Federation dependencies **and** security floors — see below |

### Navigation after submit and cancel

**Class:** `openshift-only`

`src/app/pages/Workspaces/Form/WorkspaceForm.tsx` uses `navigate(-1)` where upstream uses
`navigate('workspaces')`, at both the submit and cancel call sites.

Embedded in the ODH dashboard the form is reached from several places, and an absolute route
would send the user out of the context they came from. Returning to the previous entry keeps
them in it.

**Do not take upstream's side on this during a sync.** It looks like an incidental difference
and it is not.

### Security dependency floors

**Class:** `openshift-only`

Beyond the Module Federation packages, our dependency manifests carry Red Hat security
remediation that upstream does not:

| Where | Example |
|---|---|
| `workspaces/frontend/package.json` → `overrides` | 56 entries pinning transitive packages (`brace-expansion`, `@babel/core`, `ajv`, `body-parser`, …) |
| `workspaces/frontend/package.json` → `dependencies` | `axios` `^1.15.0` upstream → `^1.20.0` |
| `workspaces/backend/go.mod` | `golang.org/x/net` `v0.58.0` upstream → `v0.62.0` |

These come from our security tooling and are raised on a different cadence than upstream's.
**A sync must never lower them.** When upstream bumps the same package, take the higher of the
two rather than upstream's value.

### Pinned API schema version

**Class:** `temporary`
**Exit condition:** our backend OpenAPI changes are upstreamed, or we adopt a generation strategy
that tolerates a downstream-extended schema.

`workspaces/frontend/scripts/swagger.version` is pinned to a merged schema that includes our backend
additions. It conflicts with upstream on every regeneration commit — it did so in the v2.0.0 sync —
and drags the generated artifacts (`data-contracts.ts`, `mockBuilder.ts`,
`workspaceKindUpdateSchema.json`) with it. A recurring, predictable merge cost.

---

## CI, build, and security configuration

**Class:** `openshift-only`

We run our own pipelines and Red Hat security tooling. Upstream's community automation is removed
rather than carried.

| Path | Purpose |
|---|---|
| `.tekton/` | Konflux build pipelines (PR + push, early-gate CI) |
| `.github/workflows/odh-workbenches-release-*.yaml` | ODH release pipeline and tagging |
| `.github/workflows/sync-branches.yaml` | Branch synchronisation |
| `.github/workflows/upstream-drift.yaml` | Weekly upstream drift detection — **in review**, see below |
| `.github/workflows/tls-lint.yml`, `semgrep-tls.yml` | TLS policy enforcement |
| `.github/workflows/disconnected-readiness.yaml` | Disconnected-install readiness checks |
| `.github/workflows/fullsend.yaml`, `.fullsend/`, `repos.yaml` | fullsend tooling; `repos.yaml` is the source of truth shared with `workbenches-operator` |
| `.github/workflows/prioritize.yml` | Issue prioritisation |
| `semgrep.yaml`, `.gitleaks.toml`, `.gitleaksignore` | Red Hat security scanning configuration |
| `codecov.yml` | Coverage configuration |
| `.github/dependabot.yml` | Adjusted for our branch layout |

### Upstream drift detection

Not yet on `main` — in review as
[#135](https://github.com/opendatahub-io/workbenches/pull/135). Once merged,
`.github/workflows/upstream-drift.yaml` trial-merges `notebooks-v2` weekly and reports the merge
base, commits behind, and conflicted files, opening a tracking issue when conflicts appear.

It reports the **merge base** deliberately. A base that stops advancing while syncs keep landing is
the signature of the 2026 lineage break described above, and nothing else in CI surfaces it.

### Removed upstream automation

`.github/ISSUE_TEMPLATE/*`, `.github/PULL_REQUEST_TEMPLATE.md`, `slash-commands.yaml`,
`stale.yaml`, `validate-planning-label.yml`. These drive the Kubeflow community process; we track
work in Jira.

---

## Development environment

**Class:** `openshift-only`

`developing/Tiltfile` (`+35/−3`), `developing/kind-1-35.yaml`, and
`developing/manifests/dev-resources-dashboard/` carry the federated ODH dashboard dev setup.

---

## Project governance files

**Class:** `openshift-only` (fork policy)

Removed, as they describe the Kubeflow project rather than this distribution:
`ADOPTERS.md`, `CODE_OF_CONDUCT.md`, `RELEASE.md`, `ROADMAP.md`, `SECURITY.md`.

Modified for downstream: `README.md`, `CONTRIBUTING.md`, `OWNERS`, `workspaces/*/OWNERS`.

> These are intentional. During the lineage audit, 50 upstream commits were found absent from our
> tree and **all of them touched only these files plus CI** — no functional code was lost. Recording
> that here is the point of this document: without it, the next audit has to rediscover it.

### Review gating

The repository uses Prow `OWNERS`, not GitHub `CODEOWNERS`. The root `OWNERS` approver list gates
every PR, so changes to high-conflict files already receive deliberate review.

Per-file `filters:` gating was considered and rejected: narrowing `approvers` on
`workspace_controller.go` — the most-touched file in the repo — would tax every routine change to
guard a risk that materialises only during syncs.

---

## Open items

- [ ] File the upstream issue for Gateway API support and link it here
- [ ] Decide whether the generic backend test infrastructure is offered upstream separately

---

## Maintaining this file

1. **Changing something that differs from upstream?** Update the relevant entry in the same PR.
2. **Adding a new divergence?** Add an entry with a class and an owner. If it is `temporary`, state
   the exit condition.
3. **Upstreaming something?** Link the upstream PR. When it merges and returns via sync, delete the
   entry.
4. **After each sync,** update the sync point and the delta summary, and re-read the `temporary`
   entries to check whether any exit conditions have been met.
