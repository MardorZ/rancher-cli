# No network or Docker daemon required. Use independent pins so the tests
# still exercise upgrades after the real Dockerfile changes.
$ErrorActionPreference = 'Stop'
$fixture = @"
FROM debian:stable-slim
ARG RANCHER_VERSION=2.9.0
ARG RANCHER_SHA256=$('a' * 64)
ARG KUBECTL_VERSION=1.38.0
ARG KUBECTL_SHA256=$('b' * 64)
"@

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $MaximumRetryCount, $RetryIntervalSec, $Headers)
    if ($Uri -ceq 'https://api.github.com/repos/rancher/cli/releases/latest' -and $case -eq 'authenticated') {
        if ($Headers.Authorization -cne 'Bearer test-token') { throw 'Missing GitHub authorization' }
    } elseif ($null -ne $Headers.Authorization) {
        throw "Unexpected authorization for $Uri"
    }
    switch ($Uri) {
        'https://api.github.com/repos/rancher/cli/releases/latest' {
            return @{
                tag_name = $rancher
                draft = $false
                prerelease = $preview
                assets = @([pscustomobject]@{
                    name = "rancher-linux-amd64-$rancher.tar.gz"
                    digest = "sha256:$rancherHash"
                })
            }
        }
        'https://dl.k8s.io/release/stable.txt' { return "$kubectl`n" }
        "https://dl.k8s.io/release/$kubectl/bin/linux/amd64/kubectl.sha256" { return $kubectlHash }
        default { throw "Unexpected URL $Uri" }
    }
}

$path = [IO.Path]::GetTempFileName()
$originalToken = $env:GH_TOKEN
try {
    foreach ($case in 'current','authenticated','rancher','kubectl','both','older','preview','checksum','malformed') {
        $env:GH_TOKEN = if ($case -eq 'authenticated') { 'test-token' } else { $null }
        $rancher = 'v2.9.0'
        $kubectl = 'v1.38.0'
        $rancherHash = 'a' * 64
        $kubectlHash = 'b' * 64
        $preview = $case -eq 'preview'
        $expected = $fixture
        if ($case -in 'rancher','both','malformed') {
            $rancher = 'v2.10.0'
            $rancherHash = 'c' * 64
            $expected = $expected.Replace('2.9.0', '2.10.0').Replace(('a' * 64), $rancherHash)
        }
        if ($case -in 'kubectl','both') {
            $kubectl = 'v1.38.1'
            $kubectlHash = 'd' * 64
            $expected = $expected.Replace('1.38.0', '1.38.1').Replace(('b' * 64), $kubectlHash)
        }
        if ($case -eq 'older') { $kubectl = 'v1.37.9' }
        if ($case -eq 'checksum') { $rancherHash = 'e' * 64 }
        if ($case -eq 'malformed') { $kubectlHash = 'invalid' }

        Set-Content -LiteralPath $path -Value $fixture -NoNewline
        $failed = $false
        try {
            & "$PSScriptRoot/../update_versions.ps1" -Path $path
        } catch {
            if ($_.Exception.Message -notmatch '^(Expected a stable|Upstream checksum changed|Invalid stable release)') { throw }
            $failed = $true
        }
        if ($failed -ne ($case -in 'preview','checksum','malformed')) { throw "Unexpected outcome for $case" }
        if ($failed) { $expected = $fixture }
        if ((Get-Content -LiteralPath $path -Raw).Replace("`r`n","`n") -cne $expected.Replace("`r`n","`n")) {
            throw "Unexpected Dockerfile for $case"
        }
        Write-Host "Passed $case"
    }
} finally {
    $env:GH_TOKEN = $originalToken
    Remove-Item -LiteralPath $path
}
