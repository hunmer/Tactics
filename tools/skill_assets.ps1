#requires -Version 7
<#
.SYNOPSIS
  Prepare a reference, explicitly generate with LibTV, or split an inspected sheet.
.PARAMETER Batch
  UTF-8 CSV with columns ref,name,item in reading order. PNG references are relative
  to the CSV. Its stem is the LibTV node name and the adjacent output directory.
.EXAMPLE
  ./tools/skill_assets.ps1 Tree .tmp/oaks.csv Prepare
  ./tools/skill_assets.ps1 Tree .tmp/oaks.csv Generate
  ./tools/skill_assets.ps1 Tree .tmp/oaks.csv Split
#>
param(
    [Parameter(Mandatory)] [ValidateSet('Tree','Plant','Terrain')] [string]$Kind,
    [Parameter(Mandatory)] [string]$Batch,
    [ValidateSet('Prepare','Generate','Split')] [string]$Stage = 'Prepare',
    [string]$ExtraRules = '',
    [switch]$SizeOnly
)
$ErrorActionPreference = 'Stop'
$file = Get-Item -LiteralPath $Batch
$job = Join-Path $file.DirectoryName $file.BaseName
$cells = @(Import-Csv -LiteralPath $file.FullName -Encoding utf8)
$wide = $Kind -eq 'Tree' -and $cells.Count -eq 4
if (-not $wide -and $cells.Count -ne 9) { throw 'Expected 9 rows (or 4 for trees)' }
if ($SizeOnly -and $Kind -ne 'Terrain') { throw '-SizeOnly is for raised terrain details' }
$refs = foreach ($cell in $cells) {
    if ($cell.name -notmatch '^[\w-]+$' -or [string]::IsNullOrWhiteSpace($cell.item)) {
        throw 'Each cell needs a filename stem (letters, numbers, underscore, hyphen) and description'
    }
    $path = [IO.Path]::GetFullPath($cell.ref, $file.DirectoryName)
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing reference: $path" }
    if ($path.StartsWith($job + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Keep source art outside the batch output directory'
    }
    $path
}
if (($cells.name | Sort-Object -Unique).Count -ne $cells.Count) { throw 'Duplicate output name' }

$skill = @{Tree='tree-sprite-3x3'; Plant='plant-sprite-3x3'; Terrain='terrain-tile-3x3'}[$Kind]
$scripts = Join-Path $PSScriptRoot "../.agents/skills/$skill/scripts"
$reference = Join-Path $job 'ref.png'
$raw = Join-Path $job 'raw'
$sheet = Join-Path $raw "$($file.BaseName).png"
$plan = Join-Path $job 'batch.sha256'
$digest = "$skill $((Get-FileHash -LiteralPath $file.FullName).Hash)"
if ($Stage -eq 'Prepare') {
    if (Test-Path -LiteralPath $sheet) { throw "Already generated: $sheet" }
    $grid = @()
    if ($Kind -eq 'Tree' -and -not $wide) { $grid = @('--cols',3,'--count',9,'--ratio','1:1') }
    & python3 "$scripts/make_ref.py" $reference @refs @grid
    if ($LASTEXITCODE) { throw 'Reference preparation failed' }
    Set-Content -LiteralPath $plan -Value $digest
    return
}
if ((Get-Content -LiteralPath $plan) -ne $digest -or -not (Test-Path -LiteralPath $reference)) {
    throw 'Batch changed or missing reference. Prepare a fresh batch first.'
}
if ($Stage -eq 'Generate') {
    if (Test-Path -LiteralPath $sheet) { throw "Already generated: $sheet" }
    $options = @{}
    if ($Kind -eq 'Tree' -and -not $wide) { $options = @{Rows=3; Cols=3; Ratio='1:1'} }
    & "$scripts/generate.ps1" -Ref $reference -Name $file.BaseName -OutDir $raw -Items $cells.item `
        -ExtraRules $ExtraRules -Quality high -Resolution 2K @options
    return
}
$split = 'split_sprites.py'
$options = @('--ref-sheet',$reference)
if (-not $wide) { $options += @('--rows',3,'--cols',3) }
if ($Kind -eq 'Terrain') {
    $split = 'split_tiles.py'
    $mode = if ($SizeOnly) { '--like' } else { '--mask' }
    $options = @($mode,$refs[0])
}
& python3 "$scripts/$split" $sheet "$job/tiles" --names ($cells.name -join ',') --preview "$job/preview.png" @options
if ($LASTEXITCODE) { throw 'Sheet split failed' }
