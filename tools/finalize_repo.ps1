<#
.SYNOPSIS
  Final repository steps for Delivery 4 (Windows PowerShell 5.1+ or PowerShell 7).

.EXAMPLE
  .\tools\finalize_repo.ps1 -Layout
    Commits the Delivery 4 work, installs the CI workflow, marks *.sh as executable,
    renames Delivery_N/Prototype to delivery_N/prototype, fixes README links and commits.

.EXAMPLE
  .\tools\finalize_repo.ps1 -PackPrototype
    Creates prototype_upload.zip (prototype/ only) to upload to AWS CloudShell when the
    repository is private and cannot be cloned there.

.EXAMPLE
  .\tools\finalize_repo.ps1 -Evidence "$HOME\Downloads\evidence_bundle.zip"
    Unzips the evidence produced in the Learner Lab into delivery_4\evidence.

.EXAMPLE
  .\tools\finalize_repo.ps1 -Release -Push
    Rebuilds the Delivery 3, Delivery 4 and Final Delivery PDFs, commits, creates the tag v1.0-final and pushes.
#>
param(
  [switch]$Layout,
  [switch]$PackPrototype,
  [string]$Evidence,
  [switch]$Release,
  [switch]$Push
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

function Invoke-Git {
  & git @args
  if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') failed" }
}
function Find-Dir([string]$name) {
  # Case-insensitive lookup that returns the real on-disk name (or $null).
  Get-ChildItem -Directory -Force | Where-Object { $_.Name -ieq $name } | Select-Object -First 1
}
function Write-Step([string]$text) { Write-Host "`n==> $text" -ForegroundColor Cyan }
$Utf8 = New-Object System.Text.UTF8Encoding($false)

if (-not ($Layout -or $PackPrototype -or $Evidence -or $Release)) {
  Get-Help $PSCommandPath -Detailed; exit 0
}

# --------------------------------------------------------------------------------- -Layout
if ($Layout) {
  Write-Step "Committing pending Delivery 4 work"
  Invoke-Git add -A
  & git diff --cached --quiet
  if ($LASTEXITCODE -ne 0) { Invoke-Git commit -m "Delivery 4: prototype, resilience analysis and final report" }

  Write-Step "Installing the CI workflow in .github/workflows"
  $proto = Find-Dir 'prototype'
  $ciSrc = Join-Path $proto.FullName 'ci\prototype-ci.yml'
  New-Item -ItemType Directory -Force -Path '.github\workflows' | Out-Null
  Copy-Item $ciSrc '.github\workflows\prototype-ci.yml' -Force

  Write-Step "Marking shell scripts as executable in Git (needed on Linux / CloudShell)"
  Invoke-Git add -A
  $sh = & git ls-files -- '*.sh'
  foreach ($f in $sh) { Invoke-Git update-index --chmod=+x -- $f }

  Write-Step "Renaming folders to lower case (delivery_1..4, prototype)"
  foreach ($n in 1..4) {
    $d = Find-Dir "delivery_$n"
    if ($d -and $d.Name -cne "delivery_$n") {
      Invoke-Git mv $d.Name "tmp_rename_$n"
      Invoke-Git mv "tmp_rename_$n" "delivery_$n"
    }
  }
  $p = Find-Dir 'prototype'
  if ($p -and $p.Name -cne 'prototype') {
    Invoke-Git mv $p.Name 'tmp_rename_p'
    Invoke-Git mv 'tmp_rename_p' 'prototype'
  }

  Write-Step "Updating links and paths in the README files"
  $docs = @('README.md') + (Get-ChildItem -Recurse -Filter README.md -File |
          Where-Object { $_.FullName -notmatch 'node_modules|\\\.git\\' } |
          ForEach-Object { Resolve-Path -Relative $_.FullName })
  foreach ($doc in ($docs | Select-Object -Unique)) {
    $text = [IO.File]::ReadAllText((Resolve-Path $doc), $Utf8)
    $new = [regex]::Replace($text, '(?<![\w])Delivery_(\d)/', 'delivery_$1/')
    $new = [regex]::Replace($new, '(?<![\w-])Prototype/', 'prototype/')
    $new = [regex]::Replace($new, '(cd (\.\./)?)Prototype\b', '${1}prototype')
    if ($new -cne $text) {
      [IO.File]::WriteAllText((Resolve-Path $doc), $new, $Utf8)
      Write-Host "  updated $doc"
    }
  }

  Invoke-Git add -A
  Invoke-Git commit -m "Final repository layout: lower-case delivery_N/ and prototype/, CI workflow"
  Write-Host "`nLayout done. Push it (git push) before cloning the repository in CloudShell." -ForegroundColor Green
}

# --------------------------------------------------------------------------- -PackPrototype
if ($PackPrototype) {
  Write-Step "Creating prototype_upload.zip from the committed prototype/ folder"
  $p = Find-Dir 'prototype'
  Invoke-Git archive --format=zip -o prototype_upload.zip HEAD $p.Name
  Write-Host "Upload prototype_upload.zip in CloudShell (Actions > Upload file), then:" -ForegroundColor Green
  Write-Host "  unzip -o prototype_upload.zip && cd $($p.Name) && chmod +x *.sh chaos/*.sh && nohup ./run_all.sh > run_all.log 2>&1 &"
}

# -------------------------------------------------------------------------------- -Evidence
if ($Evidence) {
  Write-Step "Importing evidence from $Evidence"
  $d4 = Find-Dir 'delivery_4'
  $dest = Join-Path $d4.FullName 'evidence'
  New-Item -ItemType Directory -Force -Path $dest | Out-Null
  Expand-Archive -Path $Evidence -DestinationPath $dest -Force
  Get-ChildItem $dest -File | Select-Object Name, Length | Format-Table -AutoSize
  Write-Host "Add your console screenshots (PNG) to $dest\screenshots and run -Release." -ForegroundColor Green
}

# --------------------------------------------------------------------------------- -Release
if ($Release) {
  $d4 = Find-Dir 'delivery_4'
  $ev = Join-Path $d4.FullName 'evidence'
  Write-Step "Checking evidence files"
  $expected = '00_deployment.md', '01_end_to_end.md', '02_load_test.md', '03_scenario_a.md', '04_scenario_b.md', '05_scenario_c.md'
  $missing = $expected | Where-Object { -not (Test-Path (Join-Path $ev $_)) }
  if ($missing) { Write-Warning ("Missing evidence: " + ($missing -join ', ') + " - the PDF will show 'Evidence pending' for them.") }
  $shots = @(Get-ChildItem (Join-Path $ev 'screenshots') -Include *.png, *.jpg -Recurse -ErrorAction SilentlyContinue)
  Write-Host "  screenshots found: $($shots.Count)"

  Write-Step "Building the Delivery 3, Delivery 4 and Final Delivery PDFs"
  if (-not (Test-Path 'tools\node_modules')) { & npm --prefix tools install; if ($LASTEXITCODE) { throw 'npm install failed' } }
  & npm --prefix tools run build -- delivery_3 delivery_4 final
  if ($LASTEXITCODE -ne 0) { throw 'PDF build failed (set CHROME_PATH if Edge/Chrome is not found)' }

  Write-Step "Committing and tagging v1.0-final"
  Invoke-Git add -A
  & git diff --cached --quiet
  if ($LASTEXITCODE -ne 0) { Invoke-Git commit -m "Final Delivery: AWS Academy evidence and final PDFs" }
  & git rev-parse -q --verify 'refs/tags/v1.0-final' | Out-Null
  if ($LASTEXITCODE -eq 0) { throw 'Tag v1.0-final already exists. Delete it first: git tag -d v1.0-final (and git push origin :refs/tags/v1.0-final)' }
  Invoke-Git tag -a v1.0-final -m "Cloud Computing 2026-III - Team 2 DoorDash - final delivery"
  if ($Push) {
    Invoke-Git push origin HEAD
    Invoke-Git push origin v1.0-final
    Write-Host "Pushed. Submit final_delivery\group2_final_delivery.pdf (+ paper, poster, presentation), delivery_4\group2_delivery4.pdf and the repository link with tag v1.0-final." -ForegroundColor Green
  } else {
    Write-Host "Tag created locally. Push with: git push origin HEAD; git push origin v1.0-final" -ForegroundColor Green
  }
}
