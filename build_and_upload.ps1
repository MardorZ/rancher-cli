# Local builds never replace a multi-platform tag on a registry.
# -BuildOnly remains accepted for existing callers.
[CmdletBinding()]
param(
    [switch]$BuildOnly,
    [switch]$All,
    [ValidateSet('amd64', 'arm64')]
    [string]$Architecture = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLower().Replace('x64','amd64')
)

$ErrorActionPreference = 'Stop'
$image = 'mardorz/rancher-kubectl'
$pins = Get-Content -Raw -LiteralPath "$PSScriptRoot/versions.json" | ConvertFrom-Json
$rancher = $pins.rancher.version
$platform = "linux/$Architecture"

function Invoke-DockerCommand {
    & docker @args
    if ($LASTEXITCODE -ne 0) { throw "docker $($args[0]) failed with exit code $LASTEXITCODE" }
}

$clients = if ($All) { $pins.kubectl } else { $pins.kubectl[0] }
foreach ($client in $clients) {
    $kubectl = $client.version
    $pair = "$rancher-kubectl-$kubectl"
    $ref = "${image}:$pair"
    Write-Host "Building $ref for $platform"
    $options = @('build', '--pull', '--platform', $platform, '--tag', $ref,
        '--label', "org.opencontainers.image.version=$rancher",
        '--label', "io.k8s.kubectl.version=$kubectl")
    if ($env:GITHUB_SHA) { $options += @('--label', "org.opencontainers.image.revision=$env:GITHUB_SHA") }
    if ($kubectl -ne $pins.kubectl[0].version) { $options += @('--build-arg', "KUBECTL_VERSION=$kubectl") }
    Invoke-DockerCommand @options $PSScriptRoot

    $actual = Invoke-DockerCommand image inspect --format '{{.Os}}/{{.Architecture}}' $ref
    if ($actual -cne $platform) { throw "Built $actual instead of $platform" }

    # Exercise the actual tools with no cluster, network, root access or writable root filesystem.
    $run = @('run', '--rm', '--platform', $platform, '--network', 'none', '--read-only',
        '--user', '10001:10001', '--tmpfs', '/tmp', '--env', 'HOME=/tmp', $ref)
    $reported = Invoke-DockerCommand @run rancher --version
    $info = Invoke-DockerCommand @run kubectl version --client -o json | ConvertFrom-Json
    if ($reported -cne "rancher version v$rancher" -or $info.clientVersion.gitVersion -cne "v$kubectl") {
        throw "Unexpected clients for $ref ($reported, kubectl $($info.clientVersion.gitVersion))"
    }
    Invoke-DockerCommand @run sh -ec 'test -s /etc/ssl/certs/ca-certificates.crt && curl --version >/dev/null && kubectl create configmap smoke --from-literal=ci=ok --dry-run=client -o json | jq -e ''.data.ci == "ok"'''
    Write-Host "Verified $pair on $platform"
    if ($kubectl -eq $pins.kubectl[0].version) {
        Invoke-DockerCommand tag $ref "${image}:$rancher"
        Invoke-DockerCommand tag $ref "${image}:latest"
    }
}
