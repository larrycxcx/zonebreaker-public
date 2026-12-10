# Web build on a local Kubernetes cluster

Exports the game for the browser, serves it with nginx, and runs it on a local
[kind](https://kind.sigs.k8s.io/) cluster:

- **http://localhost:8090** on this machine;
- **https://<this-machine-ip>:8443** from phones and other devices on the LAN.

Why two: Godot's web build only starts in a *secure context*. Browsers count `http://localhost` as
secure, but not plain HTTP to a LAN address — there the page stops with "Secure Context — use HTTPS".
The HTTPS port uses a self-signed certificate, so the browser warns once; accept it (Chrome: *Advanced →
Proceed*; Safari: *Show Details → visit this website*) and the game starts.

## Requirements

- Godot 4.7.2 with the **export templates** installed (Editor → Manage Export Templates).
- Docker Desktop, `kind` and `kubectl`.
- `openssl` (the one that ships with Git for Windows is found even when it is not on `PATH`).

## Deploy

From the repository root:

```powershell
powershell -File deploy/web/deploy.ps1
```

The script:

1. exports the `Web` preset (`export_presets.cfg`) to `build/web/`;
2. builds the `zonebreaker-web:local` nginx image from it;
3. creates the `zonebreaker` kind cluster if it does not exist yet (`kind-cluster.yaml` maps NodePorts
   30090 / 30443 to ports 8090 / 8443 on all of this machine's interfaces; port mappings are fixed at
   creation, so after changing them run `kind delete cluster --name zonebreaker` and the script again);
4. generates a self-signed certificate in `build/tls/` (git-ignored) naming `localhost` and this
   machine's current LAN addresses — regenerated whenever they change — and stores it as the
   `zonebreaker-tls` secret;
5. loads the image into the cluster and applies `k8s/zonebreaker.yaml` (namespace, a two-replica
   deployment and a NodePort service), then restarts the pods so they pick up the new image.

It prints the LAN addresses at the end. If a phone cannot connect at all, check that it is on the same
network and that the router does not isolate clients (guest networks usually do).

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

## Full screen

- **Desktop browsers**: choose FULL SCREEN on the title screen (third row) or in the pause menu. Esc or choosing it again leaves.
- **Android Chrome**: tap the full-screen button (four corner brackets, top right, next to pause).
  Browsers only allow full screen right after a tap, so it switches when the finger lifts. Tap again to leave.
  Chrome can also "Install app" from its menu, which then opens full screen from the home screen.
- **iPhone**: Safari has no full-screen mode for web pages, so the button is hidden there.
  Use Share → Add to Home Screen instead; opened from that icon the game runs without the address bar
  (the export is a PWA with `display: fullscreen`, landscape).
- **Phones are single-player**: the touch controls drive player 1 only, so the title shows no 2 PLAYERS there.
  A desktop browser keeps two players (two gamepads, or a gamepad plus the keyboard).
- The PWA needs a secure context (HTTPS or localhost). Its service worker caches the game, so after a redeploy
  a phone may need one or two reloads to pick up the new build.
