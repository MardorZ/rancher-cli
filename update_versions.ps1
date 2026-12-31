# Resolve stable clients for both CPU architectures before changing any pins.
[CmdletBinding()]
param([string]$Path = (Join-Path $PSScriptRoot 'versions.json'))

$ErrorActionPreference = 'Stop'
$original = Get-Content -LiteralPath $Path -Raw
$pins = $original | ConvertFrom-Json
$architectures = 'amd64', 'arm64'
$request = @{ TimeoutSec = 30; MaximumRetryCount = 3; RetryIntervalSec = 5 }

function Assert-Pin {
    param($Pin)
    if ($Pin.version -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+\z') { throw 'Invalid pinned version' }
    foreach ($arch in $architectures) {
        if ($Pin.$arch -cnotmatch '^[0-9a-f]{64}\z') {
            throw "Invalid SHA-256 for $($Pin.version) linux/$arch"
        }
    }
}

function Select-Pin {
    param($Name, $Current, $Candidate)
    Assert-Pin $Candidate
    Write-Host "$Name pinned $($Current.version), upstream $($Candidate.version)"
    if ($null -eq $Current -or [version]$Candidate.version -gt [version]$Current.version) {
        return $Candidate
    }
    if ([version]$Candidate.version -lt [version]$Current.version) {
        Write-Warning "Ignoring older $Name $($Candidate.version)"
        return $Current
    }
    foreach ($arch in $architectures) {
        if ($Candidate.$arch -cne $Current.$arch) {
            throw "Upstream checksum changed for pinned $Name $($Current.version) linux/$arch"
        }
    }
    return $Current
}

function Get-KubectlVersion {
    param([string]$Channel)
    $tag = (Invoke-RestMethod @request -Uri "$base/$Channel.txt").Trim()
    if ($tag -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+\z') { throw "Invalid kubectl version for $Channel" }
    return [version]$tag.Substring(1)
}

Assert-Pin $pins.rancher
if ($pins.kubectl.Count -ne 3) { throw 'Expected three kubectl pins' }
$byMinor = @{}
foreach ($pin in $pins.kubectl) {
    Assert-Pin $pin
    $minor = ([version]$pin.version).ToString(2)
    if ($byMinor.ContainsKey($minor)) { throw "Duplicate kubectl minor $minor" }
    $byMinor[$minor] = $pin
}
$highest = ($pins.kubectl.version | ForEach-Object { [version]$_ } | Sort-Object -Descending)[0]

# Keep GitHub authorization separate from the options shared with dl.k8s.io.
$githubHeaders = @{}
if (-not [string]::IsNullOrWhiteSpace($env:GH_TOKEN)) {
    $githubHeaders.Authorization = "Bearer $env:GH_TOKEN"
}
$release = Invoke-RestMethod @request -Headers $githubHeaders -Uri 'https://api.github.com/repos/rancher/cli/releases/latest'
$tag = $release.tag_name
if ($release.draft -or $release.prerelease -or $tag -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+\z') {
    throw 'Expected a stable Rancher release'
}
$rancher = [ordered]@{ version = $tag.Substring(1) }
foreach ($arch in $architectures) {
    $assets = @($release.assets | Where-Object name -CEQ "rancher-linux-$arch-$tag.tar.gz")
    if ($assets.Count -ne 1 -or $assets[0].digest -cnotmatch '^sha256:([0-9a-f]{64})\z') {
        throw "Missing or invalid Rancher linux/$arch asset digest for $tag"
    }
    $rancher[$arch] = $Matches[1]
}
$pins.rancher = Select-Pin Rancher $pins.rancher $rancher

$base = 'https://dl.k8s.io/release'
$stable = Get-KubectlVersion stable
# A stale CDN response must not shift the entire window backwards.
$top = if ($stable -gt $highest) { $stable } else { $highest }
$pins.kubectl = foreach ($offset in 0..2) {
    $minor = "$($top.Major).$($top.Minor - $offset)"
    $version = if ($stable.ToString(2) -eq $minor) { $stable } else { Get-KubectlVersion "stable-$minor" }
    if ($version.ToString(2) -ne $minor) { throw "Unexpected kubectl $version for $minor" }
    $candidate = [ordered]@{ version = $version.ToString() }
    foreach ($arch in $architectures) {
        $url = "$base/v$version/bin/linux/$arch/kubectl.sha256"
        $candidate[$arch] = (Invoke-RestMethod @request -Uri $url).Trim()
    }
    Select-Pin kubectl $byMinor[$minor] $candidate
}

$json = ($pins | ConvertTo-Json -Depth 4).Replace("`r`n", "`n") + "`n"
if ($json -cne $original) {
    Set-Content -LiteralPath $Path -Value $json -Encoding utf8NoBOM -NoNewline
}
