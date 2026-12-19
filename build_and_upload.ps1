[CmdletBinding()]
param([switch]$BuildOnly)

$ErrorActionPreference = 'Stop'
$image = 'mardorz/rancher-kubectl'

function Invoke-DockerCommand {
    & docker @args
    if ($LASTEXITCODE -ne 0) {
        throw "docker $($args[0]) failed with exit code $LASTEXITCODE"
    }
}

$latest = "${image}:latest"
Invoke-DockerCommand build --pull --platform linux/amd64 --tag $latest $PSScriptRoot
$version = Invoke-DockerCommand image inspect --format '{{ index .Config.Labels "org.opencontainers.image.version" }}' $latest
if ($version -notmatch '^\d+\.\d+\.\d+$') {
    throw "Invalid Rancher CLI version label: $version"
}
$kubectl = Invoke-DockerCommand image inspect --format '{{ index .Config.Labels "io.k8s.kubectl.version" }}' $latest
if ($kubectl -notmatch '^\d+\.\d+\.\d+$') {
    throw "Invalid kubectl version label: $kubectl"
}
$rancherOutput = Invoke-DockerCommand run --rm --platform linux/amd64 $latest rancher --version
$client = Invoke-DockerCommand run --rm --platform linux/amd64 $latest kubectl version --client -o json | ConvertFrom-Json
Write-Host "$rancherOutput, kubectl $($client.clientVersion.gitVersion)"
if ($rancherOutput -ne "rancher version v$version" -or $client.clientVersion.gitVersion -ne "v$kubectl") {
    throw 'Installed client versions do not match the image labels'
}
$pair = "$version-kubectl-$kubectl"
Invoke-DockerCommand tag $latest "${image}:$pair"
Invoke-DockerCommand tag $latest "${image}:$version"
if ($env:GITHUB_OUTPUT) {
    "pair=$pair" >> $env:GITHUB_OUTPUT
    "version=$version" >> $env:GITHUB_OUTPUT
}

if (-not $BuildOnly) {
    Invoke-DockerCommand push "${image}:$pair"
    Invoke-DockerCommand push "${image}:$version"
    Invoke-DockerCommand push $latest
}
