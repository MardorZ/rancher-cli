# Resolve stable Linux/amd64 releases and update the Dockerfile only after
# both sets of metadata have passed validation.
[CmdletBinding()]
param([string]$Path = (Join-Path $PSScriptRoot 'Dockerfile'))

$ErrorActionPreference = 'Stop'
$file = Get-Content -LiteralPath $Path -Raw

function Set-ClientPin {
    param([string]$Client, [string]$Tag, [string]$Checksum)

    if ($Tag -cnotmatch '^v([0-9]+\.[0-9]+\.[0-9]+)$' -or
        $Checksum -cnotmatch '^[0-9a-f]{64}$') {
        throw "Invalid stable release or SHA-256 for $Client"
    }
    $version = $Tag.Substring(1)
    $pattern = "(?m)^ARG ${Client}_VERSION=([0-9]+\.[0-9]+\.[0-9]+)\r?\nARG ${Client}_SHA256=([0-9a-f]{64})(?=\r?$)"
    $pins = [regex]::Matches($script:file, $pattern)
    if ($pins.Count -ne 1) { throw "Expected one version and checksum for $Client" }
    $current = $pins[0].Groups[1].Value
    Write-Host "$Client pinned $current, upstream $version"
    if ([version]$version -lt [version]$current) {
        Write-Warning "Ignoring older release $Tag for $Client"
        return
    }
    if ([version]$version -eq [version]$current) {
        if ($Checksum -cne $pins[0].Groups[2].Value) {
            throw "Upstream checksum changed for the pinned $Client $Tag"
        }
        return
    }
    $script:file = $script:file.Replace($pins[0].Value,
        "ARG ${Client}_VERSION=$version`nARG ${Client}_SHA256=$Checksum")
}

$request = @{ TimeoutSec = 30; MaximumRetryCount = 3; RetryIntervalSec = 5 }
# Keep the token out of the shared request options used for dl.k8s.io.
$githubHeaders = @{}
if (-not [string]::IsNullOrWhiteSpace($env:GH_TOKEN)) {
    $githubHeaders.Authorization = "Bearer $env:GH_TOKEN"
}
$release = Invoke-RestMethod @request -Headers $githubHeaders -Uri 'https://api.github.com/repos/rancher/cli/releases/latest'
if ($release.draft -or $release.prerelease) { throw 'Expected a stable Rancher release' }
$tag = $release.tag_name
$assets = @($release.assets | Where-Object name -CEQ "rancher-linux-amd64-$tag.tar.gz")
if ($assets.Count -ne 1 -or $assets[0].digest -cnotmatch '^sha256:([0-9a-f]{64})$') {
    throw "Missing or invalid Rancher Linux/amd64 asset digest for $tag"
}
Set-ClientPin RANCHER $tag $Matches[1]

$base = 'https://dl.k8s.io/release'
$stable = (Invoke-RestMethod @request -Uri "$base/stable.txt").Trim()
if ($stable -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Invalid kubectl stable version' }
$sha = (Invoke-RestMethod @request -Uri "$base/$stable/bin/linux/amd64/kubectl.sha256").Trim()
Set-ClientPin KUBECTL $stable $sha

Set-Content -LiteralPath $Path -Value $file -Encoding utf8NoBOM -NoNewline
