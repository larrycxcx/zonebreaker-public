# Export the game for the web, build the nginx image and deploy it to the local kind cluster.
# Usage (from the repository root):  powershell -File deploy/web/deploy.ps1 [-SkipExport]
param([switch]$SkipExport)
$ErrorActionPreference = "Stop"

$godot = if ($env:GODOT) { $env:GODOT } else { "D:\Work\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" }
$cluster = "zonebreaker"
$image = "zonebreaker-web:local"

if (-not $SkipExport) {
    New-Item -ItemType Directory -Force build/web | Out-Null
    # Keep Godot from importing the exported files back into the project.
    if (-not (Test-Path build/.gdignore)) { New-Item -ItemType File build/.gdignore | Out-Null }
    & $godot --headless --path . --export-release "Web" build/web/index.html
    if ($LASTEXITCODE -ne 0) { throw "Godot web export failed" }
}

docker build --build-context site=build/web -t $image deploy/web
if ($LASTEXITCODE -ne 0) { throw "docker build failed" }

if (-not ((kind get clusters) -contains $cluster)) {
    kind create cluster --config deploy/web/kind-cluster.yaml
    if ($LASTEXITCODE -ne 0) { throw "kind create cluster failed" }
}
kind load docker-image $image --name $cluster
kubectl --context "kind-$cluster" apply -f deploy/web/k8s/zonebreaker.yaml
# The image tag never changes, so restart the pods to pick up the newly loaded image.
kubectl --context "kind-$cluster" -n zonebreaker rollout restart deployment/zonebreaker-web
kubectl --context "kind-$cluster" -n zonebreaker rollout status deployment/zonebreaker-web --timeout=120s
Write-Host "ZONE BREAKER is running at http://localhost:8090"
