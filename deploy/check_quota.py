#!/usr/bin/env python3
"""Check that a rendered overlay fits its own ResourceQuota at the worst moment of a rollout.

Platform SPEC §8 counts, for each RollingUpdate Deployment, its replicas plus the surge pods plus
one old pod that still counts while it terminates. Reads `kubectl kustomize` output on standard
input; exits 1 when the sum of requests or limits exceeds the quota.

    kubectl kustomize deploy/k8s/overlays/local | python3 deploy/check_quota.py
"""

from __future__ import annotations

import sys

import yaml

UNITS = {"m": 0.001, "Ki": 2**10, "Mi": 2**20, "Gi": 2**30}


def quantity(text: str | int | float) -> float:
    """A Kubernetes quantity as a number (CPU in cores, memory in bytes)."""
    text = str(text)
    for suffix, scale in UNITS.items():
        if text.endswith(suffix):
            return float(text[: -len(suffix)]) * scale
    return float(text)


def show(key: str, value: float) -> str:
    return f"{value / 2**20:g}Mi" if key.endswith("memory") else f"{value * 1000:g}m"


def worst_pods(deployment: dict) -> int:
    spec = deployment["spec"]
    replicas = spec.get("replicas", 1)
    strategy = spec.get("strategy", {})
    if strategy.get("type") == "Recreate":
        return replicas
    surge = strategy.get("rollingUpdate", {}).get("maxSurge", 1)
    if isinstance(surge, str):
        raise SystemExit(f"{deployment['metadata']['name']}: percentage maxSurge is not supported")
    return replicas + surge + 1


def main() -> int:
    docs = [d for d in yaml.safe_load_all(sys.stdin) if d]
    quotas = [d for d in docs if d["kind"] == "ResourceQuota"]
    if len(quotas) != 1:
        print(f"expected one ResourceQuota, found {len(quotas)}")
        return 1
    hard = {key: quantity(value) for key, value in quotas[0]["spec"]["hard"].items()}
    used = {key: 0.0 for key in hard}
    for deployment in (d for d in docs if d["kind"] == "Deployment"):
        pods = worst_pods(deployment)
        pod_spec = deployment["spec"]["template"]["spec"]
        for container in pod_spec.get("initContainers", []) + pod_spec["containers"]:
            resources = container.get("resources", {})
            for kind in ("requests", "limits"):
                for resource, value in resources.get(kind, {}).items():
                    key = f"{kind}.{resource}"
                    if key in used:
                        used[key] += pods * quantity(value)
    failed = False
    for key, limit in hard.items():
        if key not in used:
            continue
        status = "OK" if used[key] <= limit + 1e-9 else "OVER"
        failed |= status == "OVER"
        print(f"{status:4} {key:16} worst case {show(key, used[key])} of {show(key, limit)}"
              f" (headroom {show(key, limit - used[key])})")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
