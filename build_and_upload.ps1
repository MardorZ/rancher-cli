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
Invoke-DockerCommand run --rm --platform linux/amd64 $latest rancher --version
Invoke-DockerCommand run --rm --platform linux/amd64 $latest kubectl version --client
Invoke-DockerCommand tag $latest "${image}:$version"

if (-not $BuildOnly) {
    Invoke-DockerCommand push "${image}:$version"
    Invoke-DockerCommand push $latest
}
