# Web build on the shared platform

The game is exported for the browser, served by nginx, and deployed to the shared local Kubernetes
cluster of the [platform](https://github.com/larrycxcx/platform) repository (its `SPEC.md` is the
source of the conventions followed here):

- **http://zonebreaker.localhost:8088** on this machine;
- **https://zonebreaker.&lt;lan-ip-with-dashes&gt;.sslip.io:8443** from phones on the LAN, when the platform's
  LAN mode is on.

Godot's web build only starts in a *secure context*. Browsers count `http://*.localhost` as secure,
but not plain HTTP to a LAN address, so phones go through the platform gateway's HTTPS listener.

## Requirements

- Godot 4.7.2 with the **export templates** installed (Editor → Manage Export Templates).
- Docker, `kubectl`, `make`, and Python 3 with PyYAML (for `make check`).
- The platform's cluster: in a checkout of the platform repository, `make up`.

## Deploy

From the repository root:

```bash
make deploy
```

It exports the `Web` preset (`export_presets.cfg`) to `build/web/`, builds the image
`localhost:5005/zonebreaker-web:<git sha>` (plus `-dirty-<time>` with uncommitted changes), pushes
it to the platform's registry, applies `deploy/k8s/overlays/local` and waits for the rollout.
A new tag every time is what makes Kubernetes roll the pods.

Variables: `GODOT` (the Godot console executable), `CONTEXT` (`k3d-apps`), `REGISTRY`
(`localhost:5005`), `OVERLAY` (`local`), `PLATFORM_DIR` (the platform checkout, `../../platform`).

| Target | What it does |
|---|---|
| `make export` | Export the game into `build/web/` |
| `make image` | Export and build the image (`EXPORT=` reuses the last export) |
| `make image-multiarch` | Build linux/amd64 and linux/arm64 and push to `REGISTRY` |
| `make deploy` | Build, push, apply the overlay, wait for the rollout |
| `make undeploy` | Delete the `zonebreaker` namespace |
| `make status` | Pods, the route and recent events |
| `make check` | Platform rules (`tools/check_app_layer.py` of the platform) and quota fit on every overlay |

## Phones (LAN mode)

1. In the platform repository: `make lan` (Windows asks for a firewall rule; allow private networks only).
2. Here: `make deploy` again — it reads the platform's LAN domain and adds
   `zonebreaker.<lan-domain>` to the route.
3. On the phone, install mkcert's root certificate once (`make lan-ca` in the platform repository
   prints where it is; its README has the Android and iOS steps). Without it the browser refuses
   to register the PWA's service worker.

If this machine's IP changes, run `make lan` and `make deploy` again.

## Layout

- `web/Dockerfile`, `web/nginx.conf`: `nginx-unprivileged` serving the export on port 8080, with
  `/healthz`. No TLS here: the platform gateway terminates it.
- `k8s/base/`: namespace (with the platform labels), ResourceQuota and LimitRange, a two-replica
  Deployment, a ClusterIP Service and an HTTPRoute on the platform Gateway `public`. The route
  raises the request timeout to 300 s, because the gateway cuts responses after 15 s by default
  and the `.wasm` / `.pck` are tens of MB.
- `k8s/overlays/local/`: `zonebreaker.localhost` and the local registry. `k8s/overlays/cloud/`:
  an empty shell until the platform's cloud phase.
- `check_quota.py`: the quota is sized for the worst moment of a rollout — two replicas, the surge
  pod and an old pod still terminating, four pods of 20m / 32Mi requests and 120m / 128Mi limits.
  Memory is exactly at the quota, so a sidecar or a larger memory limit needs a quota change first.

## Notes

- **Single-threaded build** (`variant/thread_support=false`): no cross-origin isolation headers
  (COOP/COEP) needed.
- The web build always uses the **Compatibility** renderer (Godot's web platform does not support
  Forward+).
- Saves live in the browser's storage (IndexedDB), separate from the desktop build's saves, and
  separate per hostname.
- Browsers only start audio after the first click or key press on the page.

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
- The PWA's service worker caches the game, so after a redeploy a phone may need one or two reloads
  to pick up the new build. It belongs to the hostname: a home-screen icon added from the old
  address has to be added again.

## CI

`.github/workflows/ci.yml` (on `main` only): the behaviour tests and `make check`; a web export;
a deploy smoke test on a throwaway cluster made by the platform's `make up` at a pinned tag; and an
arm64 build of the image, started once.
