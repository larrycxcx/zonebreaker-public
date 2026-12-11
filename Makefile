# Web build on the shared platform (D:/Work/platform, its SPEC.md). Needs Docker, kubectl, Godot 4.7.2
# with the Web export templates, and the platform's cluster (`make up` there).
#
#   make deploy        export, build, push to the local registry, roll out to k3d-apps
#   make check         platform rules and quota fit on every overlay (no cluster needed)
GODOT ?= D:/Work/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe
KUBECTL ?= kubectl
CONTEXT ?= k3d-apps
OVERLAY ?= local
REGISTRY ?= localhost:5005
NAMESPACE = zonebreaker
KCTL = $(KUBECTL) --context $(CONTEXT)
# A checkout of the platform repository, for its rule checker (CI checks out the pinned tag)
PLATFORM_DIR ?= ../../platform
# python3 where it works (Linux, macOS), python otherwise (Windows has a python3 stub)
PYTHON ?= $(shell python3 -c "" >/dev/null 2>&1 && echo python3 || echo python)

# The git short sha, plus -dirty-<epoch> with uncommitted changes (platform SPEC §5)
TAG := $(shell git rev-parse --short HEAD)$(shell test -z "$$(git status --porcelain)" || echo -dirty-$$(date +%s))
IMAGE = $(REGISTRY)/zonebreaker-web:$(TAG)
SITE = build/web
# `make image EXPORT=` builds from an export already in $(SITE) (CI exports in another job)
EXPORT ?= export
# The overlay as it is applied: the placeholder tag replaced, and the LAN hostname added when the
# platform's LAN mode is on (SPEC §4.1).
LAN_DOMAIN = $(shell $(KCTL) -n gateway get configmap platform-info -o jsonpath='{.data.lanDomain}' 2>/dev/null)
ADD_LAN_HOST = $(if $(and $(filter local,$(OVERLAY)),$(LAN_DOMAIN)),| sed -E 's/^( *)- zonebreaker\.localhost$$/&\n\1- zonebreaker.$(LAN_DOMAIN)/')
RENDER = $(KUBECTL) kustomize deploy/k8s/overlays/$(OVERLAY) \
	| sed -E 's|image: .*zonebreaker-web:unset$$|image: $(IMAGE)|' $(ADD_LAN_HOST)

.PHONY: help export image image-multiarch deploy undeploy status check

help:
	@echo "export          - export the game for the web into $(SITE)"
	@echo "image           - export and build $(IMAGE)"
	@echo "image-multiarch - build linux/amd64 and linux/arm64 and push them to REGISTRY"
	@echo "deploy          - build, push, apply the $(OVERLAY) overlay to $(CONTEXT), wait for the rollout"
	@echo "undeploy        - delete the zonebreaker namespace"
	@echo "status          - pods, route and recent events"
	@echo "check           - platform rules and quota fit on every overlay"

export:
	mkdir -p $(SITE)
	touch build/.gdignore   # keeps Godot from importing the export back into the project
	"$(GODOT)" --headless --path . --export-release Web $(SITE)/index.html

image: $(EXPORT)
	docker build --build-context site=$(SITE) -t $(IMAGE) deploy/web

image-multiarch: $(EXPORT)
	docker buildx build --platform linux/amd64,linux/arm64 --build-context site=$(SITE) \
		-t $(IMAGE) --push deploy/web

deploy: image
	docker push -q $(IMAGE)
	$(RENDER) | $(KCTL) apply -f -
	$(KCTL) -n $(NAMESPACE) rollout status deployment/zonebreaker-web --timeout=180s
	@echo "ZONE BREAKER $(TAG) is up at http://zonebreaker.localhost:8088"
	@$(if $(LAN_DOMAIN),echo "  and on the LAN at https://zonebreaker.$(LAN_DOMAIN):8443",true)

undeploy:
	$(KCTL) delete namespace $(NAMESPACE) --ignore-not-found

status:
	$(KCTL) -n $(NAMESPACE) get pods,httproute -o wide
	$(KCTL) -n $(NAMESPACE) get events --sort-by=.lastTimestamp | tail -15

check:
	@for overlay in local cloud; do \
		echo "== $$overlay"; \
		$(KUBECTL) kustomize deploy/k8s/overlays/$$overlay \
			| $(PYTHON) $(PLATFORM_DIR)/tools/check_app_layer.py --namespace $(NAMESPACE) || exit 1; \
		$(KUBECTL) kustomize deploy/k8s/overlays/$$overlay | $(PYTHON) deploy/check_quota.py || exit 1; \
	done
