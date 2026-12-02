<#
.SYNOPSIS
  Makes the content of group2_final_delivery\ the content of the repository root (final layout).

.DESCRIPTION
  Run it from group2_final_delivery\tools inside the cloned repository
  (Doordash-cloud_computing\group2_final_delivery\tools\promote_to_repo_root.ps1).
  1. Renames Delivery_N\ and Prototype\ at the repository root to delivery_N\ and prototype\ with
     "git mv" (two steps, so the case change is recorded on Windows).
  2. Copies every file of group2_final_delivery\ over the repository root (robocopy /E, no deletions):
     the final folder is a superset of the root content, with the corrected Delivery 4 sources,
     final_delivery\, the updated README, tools and CI workflow.
  3. Stages and commits the result. The group2_delivery4\ and group2_final_delivery\ working copies
     are ignored by the new .gitignore and are never committed.
  Without -Apply it only prints what it would do.

.EXAMPLE
  .\promote_to_repo_root.ps1            # dry run
  .\promote_to_repo_root.ps1 -Apply     # rename + copy + commit
  Then, from the repository root: .\tools\finalize_repo.ps1 -Evidence <zip> ; .\tools\finalize_repo.ps1 -Release -Push
#>
param([switch]$Apply)
$ErrorActionPreference = 'Stop'
$Final = Split-Path -Parent $PSScriptRoot
$Repo  = Split-Path -Parent $Final
if (-not (Test-Path (Join-Path $Repo '.git'))) { throw "No .git folder in $Repo - run this script from <repo>\group2_final_delivery\tools." }
Set-Location $Repo

function Invoke-Git { & git @args; if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') failed" } }
function Find-Dir([string]$name) { Get-ChildItem -Directory -Force | Where-Object { $_.Name -ieq $name } | Select-Object -First 1 }

Write-Host "Repository root : $Repo"
Write-Host "Final folder    : $Final"
$renames = @()
foreach ($n in 1..4) { $d = Find-Dir "delivery_$n"; if ($d -and $d.Name -cne "delivery_$n") { $renames += ,@($d.Name, "delivery_$n") } }
$p = Find-Dir 'prototype'; if ($p -and $p.Name -cne 'prototype') { $renames += ,@($p.Name, 'prototype') }
foreach ($r in $renames) { Write-Host "  rename  $($r[0]) -> $($r[1])" }
Write-Host "  copy    group2_final_delivery\* -> repository root (no deletions)"
Write-Host "  commit  'Final Delivery: integrated report, paper, poster, presentation; final layout'"
if (-not $Apply) { Write-Host "`nDry run only. Re-run with -Apply." -ForegroundColor Yellow; exit 0 }

foreach ($r in $renames) {
  Invoke-Git mv $r[0] "tmp_rename_$($r[1])"
  Invoke-Git mv "tmp_rename_$($r[1])" $r[1]
}
& robocopy $Final $Repo /E /XD node_modules .git /XF *.aux *.log *.fls *.fdb_latexmk /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed with code $LASTEXITCODE" }

Invoke-Git add -A
$sh = & git ls-files -- '*.sh'
foreach ($f in $sh) { Invoke-Git update-index --chmod=+x -- $f }
& git diff --cached --quiet
if ($LASTEXITCODE -ne 0) { Invoke-Git commit -m "Final Delivery: integrated report, paper, poster, presentation; final layout" }
Write-Host "`nDone. Next: git push; run prototype/run_all.sh in the Learner Lab; then tools\finalize_repo.ps1 -Evidence <zip> and -Release -Push." -ForegroundColor Green
