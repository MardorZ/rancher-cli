# Offline tests use independent pins, including across a minor version rollover.
$ErrorActionPreference = 'Stop'
function New-Pin($version, $hash) {
    return [ordered]@{ version = $version; amd64 = $hash * 64; arm64 = 'f' * 64 }
}

function Invoke-RestMethod {
    param($Uri, $TimeoutSec, $MaximumRetryCount, $RetryIntervalSec, $Headers)
    if ($Uri -ceq 'https://api.github.com/repos/rancher/cli/releases/latest') {
        if ($case -eq 'authenticated') {
            if ($Headers.Authorization -cne 'Bearer test-token') { throw 'Missing GitHub authorization' }
        } elseif ($null -ne $Headers.Authorization) { throw 'Unexpected authorization' }
        $assets = foreach ($arch in 'amd64','arm64') {
            if ($arch -eq 'arm64' -and $case -eq 'missing') { continue }
            [pscustomobject]@{
                name = "rancher-linux-$arch-v$($rancher.version).tar.gz"
                digest = "sha256:$($rancher.$arch)"
            }
        }
        if ($case -eq 'duplicate') { $assets += $assets[0] }
        return @{
            tag_name = "v$($rancher.version)"
            draft = $case -eq 'draft'
            prerelease = $case -eq 'preview'
            assets = $assets
        }
    }

    if ($null -ne $Headers.Authorization) { throw "Unexpected authorization for $Uri" }
    $base = 'https://dl.k8s.io/release'
    if ($Uri -eq "$base/stable.txt") { return "v$stable`n" }
    foreach ($line in $lines.Keys) {
        $pin = $lines[$line]
        if ($Uri -eq "$base/stable-$line.txt") { return "v$($pin.version)`n" }
        foreach ($arch in 'amd64','arm64') {
            if ($Uri -eq "$base/v$($pin.version)/bin/linux/$arch/kubectl.sha256") { return $pin.$arch }
        }
    }
    throw "Unexpected URL $Uri"
}

$path = [IO.Path]::GetTempFileName()
$originalToken = $env:GH_TOKEN
try {
    $failures = @{
        draft = 'Expected a stable'; preview = 'Expected a stable'
        missing = 'Missing or invalid'; duplicate = 'Missing or invalid'
        checksum = 'Upstream checksum changed'; armChecksum = 'Upstream checksum changed'
        malformed = 'Invalid SHA-256'; unstable = 'Invalid kubectl version'
        wrongMinor = 'Unexpected kubectl'; duplicatePin = 'Duplicate kubectl minor'
    }
    foreach ($case in @('current','authenticated','rancher','patch','rollover','both','older','staleMinor') + $failures.Keys) {
        $env:GH_TOKEN = if ($case -eq 'authenticated') { 'test-token' } else { $null }
        $fixture = [ordered]@{
            rancher = New-Pin '2.9.0' 'a'
            kubectl = @((New-Pin '1.38.0' 'b'), (New-Pin '1.37.2' 'c'), (New-Pin '1.36.1' 'd'))
        }
        if ($case -eq 'duplicatePin') { $fixture.kubectl[1] = $fixture.kubectl[0] }
        $before = ($fixture | ConvertTo-Json -Depth 4).Replace("`r`n","`n") + "`n"
        Set-Content -LiteralPath $path -Value $before -NoNewline
        $expected = $before | ConvertFrom-Json
        $rancher = New-Pin '2.9.0' 'a'
        $lines = @{
            '1.38' = New-Pin '1.38.0' 'b'
            '1.37' = New-Pin '1.37.2' 'c'
            '1.36' = New-Pin '1.36.1' 'd'
        }
        $stable = '1.38.0'
        if ($case -in 'rancher','both','malformed') {
            $rancher = New-Pin '2.10.0' 'e'
            $expected.rancher = $rancher
        }
        if ($case -in 'patch','both') {
            $lines['1.37'] = New-Pin '1.37.3' 'e'
            $expected.kubectl[1] = $lines['1.37']
        }
        switch ($case) {
            rollover {
                $stable = '1.39.0'
                $lines['1.39'] = New-Pin $stable 'e'
                $expected.kubectl = @($lines['1.39'], $lines['1.38'], $lines['1.37'])
            }
            older {
                $rancher.version = '2.8.9'
                $lines['1.37'].version = '1.37.1'
            }
            staleMinor { $stable = '1.37.2' }
            checksum { $rancher.amd64 = 'e' * 64 }
            armChecksum { $lines['1.36'].arm64 = 'e' * 64 }
            malformed { $lines['1.36'].arm64 = 'bad' }
            unstable { $stable = '1.39.0-rc.1' }
            wrongMinor { $lines['1.37'].version = '1.35.0' }
        }

        try {
            & "$PSScriptRoot/../update_versions.ps1" -Path $path
            if ($failures.ContainsKey($case)) { throw "Unexpected success for $case" }
            $after = ($expected | ConvertTo-Json -Depth 4).Replace("`r`n","`n") + "`n"
        } catch {
            if (-not $failures.ContainsKey($case) -or -not $_.Exception.Message.StartsWith($failures[$case])) { throw }
            $after = $before
        }
        if ((Get-Content -LiteralPath $path -Raw) -cne $after) { throw "Unexpected pins for $case" }
        Write-Host "Passed $case"
    }
} finally {
    $env:GH_TOKEN = $originalToken
    Remove-Item -LiteralPath $path
}
