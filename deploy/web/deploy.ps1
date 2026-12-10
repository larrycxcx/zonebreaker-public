# Export the game for the web, build the nginx image and deploy it to the local kind cluster.
# Usage (from the repository root):  powershell -File deploy/web/deploy.ps1 [-SkipExport]
param([switch]$SkipExport)
$ErrorActionPreference = "Stop"

# kind and openssl write progress to stderr. With "Stop", Windows PowerShell 5.1 turns that into a terminating
# error, so these run with "Continue" and are judged by their exit code alone.
function Invoke-Chatty([scriptblock]$command, [string]$what) {
    $ErrorActionPreference = "Continue"
    & $command 2>&1 | ForEach-Object { "$_" } | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$what failed" }
}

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
    Invoke-Chatty { kind create cluster --config deploy/web/kind-cluster.yaml } "kind create cluster"
}
# A self-signed certificate for HTTPS on the LAN (the game needs a secure context there).
# It names localhost and this machine's current IPv4 addresses; it is regenerated when they change.
$openssl = (Get-Command openssl -ErrorAction SilentlyContinue).Source
if (-not $openssl) { $openssl = "C:\Program Files\Git\usr\bin\openssl.exe" }
$ips = @(Get-NetIPAddress -AddressFamily IPv4 | Where-Object {
        $_.IPAddress -notmatch '^(127\.|169\.254\.)' -and $_.InterfaceAlias -notmatch 'vEthernet|Loopback' } |
    ForEach-Object { $_.IPAddress } | Sort-Object -Unique)
$names = (@("DNS:localhost", "IP:127.0.0.1") + ($ips | ForEach-Object { "IP:$_" })) -join ","
$tls = "build/tls"
New-Item -ItemType Directory -Force $tls | Out-Null
if (-not (Test-Path "$tls/tls.crt") -or (Get-Content "$tls/names.txt" -ErrorAction SilentlyContinue) -ne $names) {
    Invoke-Chatty { & $openssl req -x509 -newkey rsa:2048 -nodes -days 825 -subj "/CN=ZONE BREAKER local" `
        -addext "subjectAltName=$names" -keyout "$tls/tls.key" -out "$tls/tls.crt" } "openssl"
    Set-Content "$tls/names.txt" $names
}

Invoke-Chatty { kind load docker-image $image --name $cluster } "kind load"
$kube = @("--context", "kind-$cluster")
kubectl @kube create namespace zonebreaker --dry-run=client -o yaml | kubectl @kube apply -f -
kubectl @kube -n zonebreaker create secret tls zonebreaker-tls --cert "$tls/tls.crt" --key "$tls/tls.key" `
    --dry-run=client -o yaml | kubectl @kube apply -f -
kubectl --context "kind-$cluster" apply -f deploy/web/k8s/zonebreaker.yaml
# The image tag never changes, so restart the pods to pick up the newly loaded image.
kubectl --context "kind-$cluster" -n zonebreaker rollout restart deployment/zonebreaker-web
kubectl --context "kind-$cluster" -n zonebreaker rollout status deployment/zonebreaker-web --timeout=120s
Write-Host "ZONE BREAKER is running at http://localhost:8090"
foreach ($ip in $ips) { Write-Host "  on the LAN (self-signed certificate, accept the warning): https://${ip}:8443" }
