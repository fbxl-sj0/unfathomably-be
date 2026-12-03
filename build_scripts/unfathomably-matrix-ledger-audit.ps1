<#
    Project: Unfathomably Federation Matrix
    ---------------------------------------

    File: unfathomably-matrix-ledger-audit.ps1

    Purpose:

        Summarize commit identities, recorded dispositions, and review-document
        references for a saved federation-matrix CSV window.

    Responsibilities:

        - validate the expected CSV columns
        - count unique repository/SHA identities and duplicate rows
        - report missing disposition data without guessing its meaning
        - join repository/SHA references exactly when repository identity exists
        - report SHA-only references as candidates, never exact review matches

    This file intentionally does NOT contain:

        - automatic review dispositions
        - a claim that a referenced commit was fully reviewed
        - network access or repository mutation
#>

[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$WindowPath,

  [Parameter(Mandatory = $false)]
  [string]$ReferenceIndexPath,

  [Parameter(Mandatory = $false)]
  [switch]$IncludeDispositionDetails
)

$ErrorActionPreference = 'Stop'

function Assert-Columns {
  param(
    [Parameter(Mandatory = $true)]
    [string[]]$Required,

    [Parameter(Mandatory = $true)]
    [string[]]$Actual,

    [Parameter(Mandatory = $true)]
    [string]$Path
  )

  foreach ($column in $Required) {
    if ($column -notin $Actual) {
      throw "Missing required column '$column' in '$Path'."
    }
  }
}

function New-OrdinalSet {
  $set = [System.Collections.Generic.HashSet[string]]::new(
    [System.StringComparer]::OrdinalIgnoreCase
  )

  return ,$set
}

function Normalize-RepositoryIdentity {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Repository
  )

  return $Repository.Trim().TrimEnd('/').TrimEnd('.').ToLowerInvariant()
}

$resolvedWindowPath = [System.IO.Path]::GetFullPath($WindowPath)
if (-not (Test-Path -LiteralPath $resolvedWindowPath -PathType Leaf)) {
  throw "Window CSV does not exist: $resolvedWindowPath"
}

$windowRows = @(Import-Csv -LiteralPath $resolvedWindowPath)
if ($windowRows.Count -eq 0) {
  throw "Window CSV contains no data rows: $resolvedWindowPath"
}

$windowColumns = @($windowRows[0].PSObject.Properties.Name)
Assert-Columns -Required @('Project', 'Repository', 'SHA', 'Disposition') `
  -Actual $windowColumns -Path $resolvedWindowPath

$identitySet = New-OrdinalSet
$shaSet = New-OrdinalSet
$projectSet = New-OrdinalSet
$shaToIdentities = @{}
$identityDispositionSets = @{}
$identityDispositions = @{}
$duplicateIdentityRows = 0
$missingIdentityRows = 0
$blankDispositionRows = 0

foreach ($row in $windowRows) {
  $repository = Normalize-RepositoryIdentity ([string]$row.Repository)
  $sha = ([string]$row.SHA).Trim().ToLowerInvariant()
  $project = ([string]$row.Project).Trim()

  if (-not $repository -or -not $sha -or -not $project) {
    $missingIdentityRows++
    continue
  }

  $identity = "$repository`t$sha"
  if (-not $identitySet.Add($identity)) {
    $duplicateIdentityRows++
  }

  [void]$shaSet.Add($sha)
  [void]$projectSet.Add($project)

  if (-not $shaToIdentities.ContainsKey($sha)) {
    $shaToIdentities[$sha] = New-OrdinalSet
  }

  [void]$shaToIdentities[$sha].Add($identity)

  $disposition = ([string]$row.Disposition).Trim()

  if (-not $disposition) {
    $blankDispositionRows++
  } else {
    if (-not $identityDispositionSets.ContainsKey($disposition)) {
      $identityDispositionSets[$disposition] = New-OrdinalSet
    }

    if (-not $identityDispositions.ContainsKey($identity)) {
      $identityDispositions[$identity] = New-OrdinalSet
    }

    [void]$identityDispositionSets[$disposition].Add($identity)
    [void]$identityDispositions[$identity].Add($disposition)
  }
}

$dispositionIdentityCounts = [ordered]@{}
foreach ($disposition in ($identityDispositionSets.Keys | Sort-Object)) {
  $dispositionIdentityCounts[$disposition] = $identityDispositionSets[$disposition].Count
}

$identitiesWithConflictingDispositions = @(
  $identityDispositions.Values | Where-Object { $_.Count -gt 1 }
).Count

$terminalDispositionSets = [ordered]@{
  explicit_open = New-OrdinalSet
  explicit_pending = New-OrdinalSet
  explicit_partial = New-OrdinalSet
  explicit_closed = New-OrdinalSet
  other = New-OrdinalSet
}

foreach ($identity in $identityDispositions.Keys) {
  $matchedTerminalStatuses = New-OrdinalSet

  foreach ($disposition in $identityDispositions[$identity]) {
    if ($disposition -match '(?:^|_)open$') {
      [void]$terminalDispositionSets.explicit_open.Add($identity)
      [void]$matchedTerminalStatuses.Add('open')
    }

    if ($disposition -match '(?:^|_)pending$') {
      [void]$terminalDispositionSets.explicit_pending.Add($identity)
      [void]$matchedTerminalStatuses.Add('pending')
    }

    if ($disposition -match '(?:^|_)partial$') {
      [void]$terminalDispositionSets.explicit_partial.Add($identity)
      [void]$matchedTerminalStatuses.Add('partial')
    }

    if ($disposition -match '(?:^|_)closed$') {
      [void]$terminalDispositionSets.explicit_closed.Add($identity)
      [void]$matchedTerminalStatuses.Add('closed')
    }
  }

  if ($matchedTerminalStatuses.Count -eq 0) {
    [void]$terminalDispositionSets.other.Add($identity)
  }
}

$terminalDispositionCounts = [ordered]@{}
foreach ($status in $terminalDispositionSets.Keys) {
  $terminalDispositionCounts[$status] = $terminalDispositionSets[$status].Count
}

$report = [ordered]@{
  window_path = $resolvedWindowPath
  window_rows = $windowRows.Count
  project_count = $projectSet.Count
  distinct_shas = $shaSet.Count
  distinct_repository_sha_identities = $identitySet.Count
  duplicate_repository_sha_rows = $duplicateIdentityRows
  rows_missing_project_repository_or_sha = $missingIdentityRows
  rows_with_blank_disposition = $blankDispositionRows
  unique_repository_sha_identities_by_explicit_terminal_status = $terminalDispositionCounts
  recorded_disposition_details_included = [bool]$IncludeDispositionDetails
  identities_with_conflicting_dispositions = $identitiesWithConflictingDispositions
  note = 'Terminal-status buckets match only literal open, pending, partial, or closed suffixes. Other labels are not interpreted, and recorded dispositions are not proof of patch-level review.'
}

if ($IncludeDispositionDetails) {
  $report.unique_repository_sha_identities_by_recorded_disposition = $dispositionIdentityCounts
}

if ($ReferenceIndexPath) {
  $resolvedIndexPath = [System.IO.Path]::GetFullPath($ReferenceIndexPath)
  if (-not (Test-Path -LiteralPath $resolvedIndexPath -PathType Leaf)) {
    throw "SHA reference index does not exist: $resolvedIndexPath"
  }

  $indexRows = @(Import-Csv -LiteralPath $resolvedIndexPath -Delimiter "`t")
  if ($indexRows.Count -eq 0) {
    throw "SHA reference index contains no data rows: $resolvedIndexPath"
  }

  $indexColumns = @($indexRows[0].PSObject.Properties.Name)
  Assert-Columns -Required @('sha', 'patch_review_docs') `
    -Actual $indexColumns -Path $resolvedIndexPath

  $indexHasRepositoryIdentity = 'repository' -in $indexColumns

  $indexShaSet = New-OrdinalSet
  $patchReviewedShaSet = New-OrdinalSet
  $shaCandidatesMatchingWindow = New-OrdinalSet
  $shaCandidatesWithPatchReviewDocs = New-OrdinalSet
  $ambiguousShaCandidates = New-OrdinalSet
  $exactIdentityMatches = New-OrdinalSet
  $exactIdentitiesWithPatchReviewDocs = New-OrdinalSet
  $exactIdentitiesWithoutPatchReviewDocs = New-OrdinalSet
  $indexIdentitySet = New-OrdinalSet
  $duplicateIndexIdentityRows = 0

  foreach ($row in $indexRows) {
    $sha = ([string]$row.sha).Trim().ToLowerInvariant()
    if (-not $sha) {
      continue
    }

    [void]$indexShaSet.Add($sha)
    $hasPatchReviewDocs = ([string]$row.patch_review_docs).Trim()

    if ($hasPatchReviewDocs) {
      [void]$patchReviewedShaSet.Add($sha)
    }

    if ($shaSet.Contains($sha)) {
      if ($hasPatchReviewDocs) {
        [void]$shaCandidatesWithPatchReviewDocs.Add($sha)
      }

      [void]$shaCandidatesMatchingWindow.Add($sha)

      if ($shaToIdentities[$sha].Count -gt 1) {
        [void]$ambiguousShaCandidates.Add($sha)
      }

      if ($indexHasRepositoryIdentity) {
        # SHA-only rows remain candidates; exact matches require a repository.
        $repositoryValue = ([string]$row.repository).Trim()

        if ($repositoryValue) {
          $repository = Normalize-RepositoryIdentity $repositoryValue
          $identity = "$repository`t$sha"

          if (-not $indexIdentitySet.Add($identity)) {
            $duplicateIndexIdentityRows++
          }

          if ($identitySet.Contains($identity)) {
            [void]$exactIdentityMatches.Add($identity)

            if ($hasPatchReviewDocs) {
              [void]$exactIdentitiesWithPatchReviewDocs.Add($identity)
              [void]$exactIdentitiesWithoutPatchReviewDocs.Remove($identity)
            } elseif (-not $exactIdentitiesWithPatchReviewDocs.Contains($identity)) {
              [void]$exactIdentitiesWithoutPatchReviewDocs.Add($identity)
            }
          }
        }
      }
    }
  }

  $report.reference_index_path = $resolvedIndexPath
  $report.reference_index_rows = $indexRows.Count
  $report.reference_index_distinct_shas = $indexShaSet.Count
  $report.reference_index_shas_with_patch_review_docs = $patchReviewedShaSet.Count
  $report.reference_index_has_repository_identity = $indexHasRepositoryIdentity
  $report.reference_index_sha_candidates_matching_window =
    $shaCandidatesMatchingWindow.Count
  $report.reference_index_sha_candidates_with_patch_review_docs =
    $shaCandidatesWithPatchReviewDocs.Count
  $report.reference_index_ambiguous_sha_candidates = $ambiguousShaCandidates.Count
  $report.reference_index_exact_repository_sha_matches = $exactIdentityMatches.Count
  $report.reference_index_exact_matches_with_patch_review_docs =
    $exactIdentitiesWithPatchReviewDocs.Count
  $report.reference_index_exact_matches_without_patch_review_docs =
    $exactIdentitiesWithoutPatchReviewDocs.Count
  $report.reference_index_duplicate_repository_sha_rows = $duplicateIndexIdentityRows
  $report.window_identities_without_exact_reference_index_match =
    $identitySet.Count - $exactIdentityMatches.Count
  $report.note += ' SHA-only index hits are candidates, not exact repository/SHA matches. Index references are evidence pointers, not completion proof.'
}

[pscustomobject]$report | ConvertTo-Json -Depth 4

<# end of unfathomably-matrix-ledger-audit.ps1 #>
