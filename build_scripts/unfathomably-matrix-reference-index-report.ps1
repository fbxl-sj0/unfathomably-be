<#
    Project: Unfathomably Federation Matrix

    File: unfathomably-matrix-reference-index-report.ps1

    Purpose:

        Report the completeness and duplication of the matrix SHA reference
        index without treating missing metadata as unreviewed work.

    Responsibilities:

        - validate the reference-index columns
        - count rows, unique SHAs, duplicate SHAs, and blank identities
        - expose a small sample of rows that need source attribution

    This file intentionally does not contain:

        - source edits or network access
        - automatic repository-name inference
        - a claim that an unmatched SHA is unreviewed
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$ReferenceIndexPath = (Join-Path $PSScriptRoot '..\docs\UPSTREAM_MATRIX_SHA_REFERENCE_INDEX_2026-10-19.tsv')
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $ReferenceIndexPath -PathType Leaf)) {
    throw "Matrix reference index not found: $ReferenceIndexPath"
}

$rows = @(Import-Csv -LiteralPath $ReferenceIndexPath -Delimiter "`t")

if ($rows.Count -eq 0) {
    throw "Matrix reference index is empty: $ReferenceIndexPath"
}

$columnNames = @($rows[0].PSObject.Properties.Name)
$requiredColumns = @('sha', 'patch_review_docs', 'repository')
$missingColumns = @($requiredColumns | Where-Object { $_ -notin $columnNames })

if ($missingColumns.Count -gt 0) {
    throw "Matrix reference index is missing required columns: $($missingColumns -join ', ')"
}

# ---------------------------------------------------------------------------
# Reference index accounting
# ---------------------------------------------------------------------------

$shaCounts = @{}
$repositoriesBySha = @{}
$distinctRepositories = @{}
$missingShaCount = 0
$missingRepositoryCount = 0
$missingReviewDocumentCount = 0
$missingRepositoryExamples = [System.Collections.Generic.List[object]]::new()

foreach ($row in $rows) {
    $sha = ([string]$row.sha).Trim().ToLowerInvariant()
    $repository = ([string]$row.repository).Trim()
    $reviewDocuments = ([string]$row.patch_review_docs).Trim()

    if ([string]::IsNullOrWhiteSpace($sha)) {
        $missingShaCount++
    } else {
        if (-not $shaCounts.ContainsKey($sha)) {
            $shaCounts[$sha] = 0
            $repositoriesBySha[$sha] = @{}
        }

        $shaCounts[$sha]++

        if (-not [string]::IsNullOrWhiteSpace($repository)) {
            $repositoryKey = $repository.ToLowerInvariant()
            $repositoriesBySha[$sha][$repositoryKey] = $true
        }
    }

    if ([string]::IsNullOrWhiteSpace($repository)) {
        $missingRepositoryCount++

        if ($missingRepositoryExamples.Count -lt 10) {
            $missingRepositoryExamples.Add([pscustomobject]@{
                sha = $sha
                patch_review_docs = $reviewDocuments
            })
        }
    } else {
        $distinctRepositories[$repository.ToLowerInvariant()] = $true
    }

    if ([string]::IsNullOrWhiteSpace($reviewDocuments)) {
        $missingReviewDocumentCount++
    }
}

$duplicateShaGroups = @($shaCounts.GetEnumerator() | Where-Object { $_.Value -gt 1 })
$multiRepositoryShaCount = @(
    $repositoriesBySha.GetEnumerator() |
        Where-Object { $_.Value.Count -gt 1 }
).Count

$repositoryCoveragePercent = [math]::Round(
    (($rows.Count - $missingRepositoryCount) / $rows.Count) * 100,
    1
)

$report = [pscustomobject][ordered]@{
    reference_index = [System.IO.Path]::GetFileName((Resolve-Path -LiteralPath $ReferenceIndexPath).Path)
    rows = $rows.Count
    unique_shas = $shaCounts.Count
    rows_missing_sha = $missingShaCount
    duplicate_sha_groups = $duplicateShaGroups.Count
    duplicate_shas_with_multiple_repository_values = $multiRepositoryShaCount
    rows_with_repository_identity = $rows.Count - $missingRepositoryCount
    rows_missing_repository_identity = $missingRepositoryCount
    distinct_repository_values = $distinctRepositories.Count
    repository_identity_coverage_percent = $repositoryCoveragePercent
    rows_missing_patch_review_document = $missingReviewDocumentCount
    missing_repository_examples = @($missingRepositoryExamples)
    interpretation = 'Index rows and unique SHAs are inventory counts, not remaining-work counts. Missing repository identity is reported separately from unmatched review results.'
}

$report | ConvertTo-Json -Depth 5

# end of unfathomably-matrix-reference-index-report.ps1
