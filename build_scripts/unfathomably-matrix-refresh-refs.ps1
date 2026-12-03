# Project: Unfathomably Federation Matrix
# File: unfathomably-matrix-refresh-refs.ps1
# Purpose: Record current remote branch heads for the compatibility matrix.
# Responsibilities: Read the matrix inventory, resolve canonical remotes,
# query branch refs without cloning histories, and write a dated CSV receipt.
# This file intentionally does not fetch objects, review patches, or deploy code.

[CmdletBinding()]
param(
    [string]$InventoryPath = (Join-Path $PSScriptRoot '..\docs\UPSTREAM_MATRIX_COVERAGE_2026-10-01.csv'),
    [string]$OutputPath = (Join-Path $PSScriptRoot (
        '..\docs\UPSTREAM_MATRIX_HEADS_{0}.csv' -f [DateTime]::UtcNow.ToString('yyyy-MM-dd')
    ))
)

$ErrorActionPreference = 'Stop'
$gitPath = (Get-Command git -ErrorAction Stop).Source
$inventory = Import-Csv -LiteralPath $InventoryPath

$remoteOverrides = @{
    'Flohmarkt' = 'https://codeberg.org/flohmarkt/flohmarkt.git'
    'FediGroups' = 'https://git.ondrovo.com/MightyPork/group-actor.git'
    'Forgejo' = 'https://codeberg.org/forgejo/forgejo.git'
    'Friendica' = 'https://github.com/friendica/friendica.git'
    'Friendica addons' = 'https://git.friendi.ca/friendica/friendica-addons.git'
    'Funkwhale' = 'https://dev.funkwhale.audio/funkwhale/funkwhale.git'
    'Gancio' = 'https://framagit.org/les/gancio.git'
    'GoToSocial' = 'https://codeberg.org/superseriousbusiness/gotosocial.git'
    'Hubzilla' = 'https://framagit.org/hubzilla/core.git'
    'Hubzilla addons' = 'https://framagit.org/hubzilla/addons.git'
    'Iceshrimp JS' = 'https://iceshrimp.dev/iceshrimp/iceshrimp.git'
    'Iceshrimp.NET' = 'https://iceshrimp.dev/iceshrimp/Iceshrimp.NET.git'
    'Mitra' = 'https://codeberg.org/silverpill/mitra.git'
    'Mobilizon' = 'https://framagit.org/kaihuri/mobilizon.git'
    'PieFed' = 'https://codeberg.org/rimu/pyfedi.git'
    'Pleroma' = 'https://git.pleroma.social/pleroma/pleroma.git'
    'snac2' = 'https://codeberg.org/grunfink/snac2.git'
    'Sharkey' = 'https://activitypub.software/TransFem-org/Sharkey.git'
    'Streams' = 'https://codeberg.org/streams/streams.git'
    'Vervis' = 'https://codeberg.org/ForgeFed/Vervis.git'
    'WAFRN' = 'https://codeberg.org/wafrn/wafrn.git'
    'microblog.pub' = 'https://git.sr.ht/~tsileo/microblog.pub'
}

$branchOverrides = @{
    'Friendica' = @('2026.08-rc')
    'Friendica addons' = @('2026.08-rc')
    'Wanderer' = @('dev')
    'XWiki ActivityPub' = @('master')
    'Streams' = @('release', 'dev')
}

$results = New-Object 'System.Collections.Generic.List[object]'
$previousPromptSetting = $env:GIT_TERMINAL_PROMPT
$env:GIT_TERMINAL_PROMPT = '0'

try {
    foreach ($entry in $inventory) {
        $repository = ([string]$entry.Repository).Trim()
        if ($remoteOverrides.ContainsKey($entry.Project)) {
            $remote = $remoteOverrides[$entry.Project]
        } else {
            $remote = "https://github.com/$repository.git"
        }

        if ($branchOverrides.ContainsKey($entry.Project)) {
            $branches = $branchOverrides[$entry.Project]
        } else {
            $branches = @(([string]$entry.Branch).Trim())
        }

        foreach ($branch in $branches) {
            $status = 'ok'
            $headSha = ''
            $errorText = ''
            $ref = "refs/heads/$branch"

            if ([string]::IsNullOrWhiteSpace($repository) -or
                [string]::IsNullOrWhiteSpace($branch)) {
                $status = 'missing_inventory_value'
            } else {
                $savedErrorActionPreference = $ErrorActionPreference
                try {
                    $ErrorActionPreference = 'Continue'
                    $output = & $gitPath -c 'http.lowSpeedLimit=1024' `
                        -c 'http.lowSpeedTime=20' ls-remote --exit-code --heads $remote $ref 2>&1
                    $exitCode = $LASTEXITCODE
                } finally {
                    $ErrorActionPreference = $savedErrorActionPreference
                }

                $lines = @($output | ForEach-Object { [string]$_ })
                $headLine = $lines | Where-Object { $_ -match '^[0-9a-f]{40,64}\s+refs/heads/' } | Select-Object -First 1

                if ($exitCode -eq 0 -and $headLine -match '^([0-9a-f]{40,64})\s+') {
                    $headSha = $Matches[1]
                } elseif ($exitCode -eq 2) {
                    $status = 'branch_not_found'
                } else {
                    $status = 'remote_error'
                    $errorText = ($lines -join ' ')
                    if ($errorText.Length -gt 600) {
                        $errorText = $errorText.Substring(0, 600)
                    }
                }
            }

            $results.Add([pscustomobject]@{
                Project = $entry.Project
                Repository = $repository
                Branch = $branch
                Remote = $remote
                HeadSha = $headSha
                Status = $status
                Error = $errorText
            })
        }
    }
} finally {
    $env:GIT_TERMINAL_PROMPT = $previousPromptSetting
}

$outputDirectory = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $outputDirectory)) {
    New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
}

$results | Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
$resolved = @($results | Where-Object { $_.Status -eq 'ok' }).Count
$unresolved = $results.Count - $resolved
Write-Output "Matrix refs queried: $($results.Count); resolved: $resolved; unresolved: $unresolved. Receipt: $OutputPath"

# end of unfathomably-matrix-refresh-refs.ps1
