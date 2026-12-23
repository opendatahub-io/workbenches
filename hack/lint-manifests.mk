# Manifest lint profile registry for kube-linter.
#
# Include from the root Makefile (GNU Make):
#
#     include hack/lint-manifests.mk
#
# One explicit target per deployment context calls the generic engine
# (hack/lint-manifests.sh). Targets are enumerated — not a pattern rule —
# so a mistyped profile name fails with "No rule to make target".
#
# Profiles (RHAI-138233 assessment):
# - controller-gateway: ODH/RHOAI production via workbenches-operator
#   (workbenches/workspaces-controller/overlays/gateway @ 11d16fa)
# - controller-istio / backend-istio / frontend-istio: Kubeflow/Istio install
#   path (make deploy / Tilt)
#
# Findings fail closed by default (KUBE_LINTER_FAIL_ON_FINDINGS=true).

LINT_PROFILES := controller-gateway controller-istio backend-istio frontend-istio

.PHONY: lint-manifests print-lint-profiles $(addprefix lint-manifests/,$(LINT_PROFILES))

lint-manifests/controller-gateway:
	bash ./hack/lint-manifests.sh controller-gateway \
	  workspaces/controller/manifests/kustomize/overlays/gateway/kustomization.yaml \
	  sigs.k8s.io/kustomize/kustomize/v5@v5.5.0 \
	  build --enable-helm workspaces/controller/manifests/kustomize/overlays/gateway

lint-manifests/controller-istio:
	bash ./hack/lint-manifests.sh controller-istio \
	  workspaces/controller/manifests/kustomize/overlays/istio/kustomization.yaml \
	  sigs.k8s.io/kustomize/kustomize/v5@v5.5.0 \
	  build --enable-helm workspaces/controller/manifests/kustomize/overlays/istio

lint-manifests/backend-istio:
	bash ./hack/lint-manifests.sh backend-istio \
	  workspaces/backend/manifests/kustomize/overlays/istio/kustomization.yaml \
	  sigs.k8s.io/kustomize/kustomize/v5@v5.5.0 \
	  build --enable-helm workspaces/backend/manifests/kustomize/overlays/istio

lint-manifests/frontend-istio:
	bash ./hack/lint-manifests.sh frontend-istio \
	  workspaces/frontend/manifests/kustomize/overlays/istio/kustomization.yaml \
	  sigs.k8s.io/kustomize/kustomize/v5@v5.5.0 \
	  build --enable-helm workspaces/frontend/manifests/kustomize/overlays/istio

lint-manifests: ## Lint every manifest profile (all run; fails afterwards)
	@failed=0; for profile in $(LINT_PROFILES); do \
	  $(MAKE) --no-print-directory lint-manifests/$$profile || failed=1; done; exit $$failed

# CI discovers its matrix from this target: the workflow converts the
# output to a JSON matrix object. The contract — one plain profile per
# line, nothing else — is load-bearing.
print-lint-profiles: ## Print the lint profile list, one per line
	@printf '%s\n' $(LINT_PROFILES)
