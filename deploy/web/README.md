# Web build on a local Kubernetes cluster

Exports the game for the browser, serves it with nginx, and runs it on a local
[kind](https://kind.sigs.k8s.io/) cluster at **http://localhost:8090**.

## Requirements

- Godot 4.7.2 with the **export templates** installed (Editor → Manage Export Templates).
- Docker Desktop, `kind` and `kubectl`.

## Deploy

From the repository root:

```powershell
powershell -File deploy/web/deploy.ps1
```

The script:

1. exports the `Web` preset (`export_presets.cfg`) to `build/web/`;
2. builds the `zonebreaker-web:local` nginx image from it;
3. creates the `zonebreaker` kind cluster if it does not exist yet (`kind-cluster.yaml` maps NodePort
   30090 to `localhost:8090`);
4. loads the image into the cluster and applies `k8s/zonebreaker.yaml` (namespace, a two-replica
   deployment and a NodePort service), then restarts the pods so they pick up the new image.

Use `-SkipExport` to rebuild and redeploy the last export without running Godot again.
Set `GODOT` to point at a different Godot console executable.

## Notes

- **Single-threaded build** (`variant/thread_support=false`): it runs from a plain web server, with
  no cross-origin isolation headers (COOP/COEP) needed.
- The web build always uses the **Compatibility** renderer (Godot's web platform does not support
  Forward+).
- Saves live in the browser's storage (IndexedDB), separate from the desktop build's saves.
- Browsers only start audio after the first click or key press on the page.
- The image contains the game's third-party art. Its license does not allow redistribution, so keep
  the image local: do not push it to a public registry.

## Remove

```powershell
kind delete cluster --name zonebreaker
```
