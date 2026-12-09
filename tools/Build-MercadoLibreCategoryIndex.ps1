param(
  [Parameter(Mandatory = $true)]
  [string]$Source,

  [Parameter(Mandatory = $true)]
  [string]$Target,

  [Parameter(Mandatory = $true)]
  [string]$Indexer,

  [Parameter(Mandatory = $true)]
  [string]$WorkRoot,

  [string]$ExistingIndexDirectory
)

$ErrorActionPreference = "Stop"
$utf8 = [System.Text.UTF8Encoding]::new($false)
$sourcePath = (Resolve-Path -LiteralPath $Source).Path
$indexerPath = (Resolve-Path -LiteralPath $Indexer).Path
$workRootPath = [System.IO.Path]::GetFullPath($WorkRoot)
[System.IO.Directory]::CreateDirectory($workRootPath) | Out-Null
$workPath = if ($ExistingIndexDirectory) {
  (Resolve-Path -LiteralPath $ExistingIndexDirectory).Path
}
else {
  $createdWorkPath = Join-Path $workRootPath ("llc-index-" + [guid]::NewGuid().ToString("N"))
  [System.IO.Directory]::CreateDirectory($createdWorkPath) | Out-Null
  $createdWorkPath
}

$sourceData = Get-Content -Raw -Encoding UTF8 -LiteralPath $sourcePath | ConvertFrom-Json
$categories = @($sourceData.PSObject.Properties | ForEach-Object { $_.Value })
$rows = @($categories | ForEach-Object {
  $category = $_
  $path = @($category.path_from_root | ForEach-Object { $_.name }) -join " / "
  ,@(
    [string]$category.id,
    [string]$category.name,
    [string]$path,
    [long]$category.total_items_in_this_category,
    [int]@($category.children_categories).Count,
    [string]$category.permalink,
    [string]$category.settings.catalog_domain
  )
})

$indexLogPath = Join-Path $workPath "website-index.log"
if (!$ExistingIndexDirectory) {
  $rowNumber = -1
  $rows | ForEach-Object {
    $rowNumber++
    $documentPath = Join-Path $workPath ("{0:D5}.md" -f $rowNumber)
    $document = "# $($_[1])`n$($_[0]) $($_[1]) $($_[2]) $($_[6])"
    [System.IO.File]::WriteAllText($documentPath, $document, $utf8)
  }

  $indexOutput = @(& $indexerPath $workPath 2>&1)
  $indexExitCode = $LASTEXITCODE
  [System.IO.File]::WriteAllLines($indexLogPath, [string[]]$indexOutput, $utf8)
  if ($indexExitCode -ne 0) {
    throw "LLC website-index failed with exit code $indexExitCode. See $indexLogPath"
  }
}

$llcOutputPath = Join-Path $workPath "website-index.js"
$llcOutput = [System.IO.File]::ReadAllText($llcOutputPath, $utf8)
$recordsMarker = "records:["
$assetsMarker = "],assets:["
$namesMarker = "],names:["
$indicesMarker = "],indices:["
$endMarker = "]};"
$recordsStart = $llcOutput.IndexOf($recordsMarker) + $recordsMarker.Length
$assetsStart = $llcOutput.IndexOf($assetsMarker, $recordsStart)
$namesStart = $llcOutput.IndexOf($namesMarker, $assetsStart) + $namesMarker.Length
$indicesStart = $llcOutput.IndexOf($indicesMarker, $namesStart) + $indicesMarker.Length
$indicesEnd = $llcOutput.IndexOf($endMarker, $indicesStart)
if ($recordsStart -lt $recordsMarker.Length -or $assetsStart -lt 0 -or $namesStart -lt $namesMarker.Length -or $indicesStart -lt $indicesMarker.Length -or $indicesEnd -lt 0) {
  throw "The LLC index output did not have the expected websiteIndex structure."
}

$recordText = $llcOutput.Substring($recordsStart, $assetsStart - $recordsStart)
$recordPaths = @([regex]::Matches($recordText, '\["([^"]+)"') | ForEach-Object {
  [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($_.Groups[1].Value))
})
if ($recordPaths.Count -ne $rows.Count) {
  throw "LLC indexed $($recordPaths.Count) records for $($rows.Count) rows."
}
$recordNumber = -1
$recordPaths | ForEach-Object {
  $recordNumber++
  $expectedPath = "{0:D5}.md" -f $recordNumber
  if ($_ -ne $expectedPath) {
    throw "LLC record $recordNumber is $_ instead of $expectedPath; postings cannot be mapped safely."
  }
}

[object[]]$encodedNames = ConvertFrom-Json -InputObject ("[" + $llcOutput.Substring($namesStart, ($indicesStart - $indicesMarker.Length) - $namesStart) + "]")
[object[]]$llcIndices = ConvertFrom-Json -InputObject ("[" + $llcOutput.Substring($indicesStart, $indicesEnd - $indicesStart) + "]")
if ($encodedNames.Count -ne $llcIndices.Count) {
  throw "LLC emitted $($encodedNames.Count) names and $($llcIndices.Count) posting lists."
}

$names = [System.Collections.Generic.List[string]]::new()
$indices = [System.Collections.Generic.List[object]]::new()
$nameNumber = -1
$encodedNames | ForEach-Object {
  $nameNumber++
  $name = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($_))
  if ($name -eq "file" -or $name -eq "md" -or $name -match '^\d+(?:\.md)?$') {
    return
  }
  $names.Add($name)
  $indices.Add(@($llcIndices[$nameNumber]))
}

$indexerHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $indexerPath).Hash.ToLowerInvariant()
$payload = [ordered]@{
  schema_version = 2
  source = "https://api.mercadolibre.com/sites/MLA/categories/all"
  source_created = "2026-12-09T05:04:10.000Z"
  index_engine = "llc_index"
  index_generator = [System.IO.Path]::GetFileName($indexerPath)
  index_generator_sha256 = $indexerHash
  fields = @("id", "name", "path", "total_items", "children", "permalink", "catalog_domain")
  rows = $rows
  names = @($names)
  indices = @($indices)
}

$json = $payload | ConvertTo-Json -Compress -Depth 8
$script = "// Generated from the official MLA complete category dump with LLC llc_index. No runtime request is required.`n'use strict';`nglobalThis.mercadoLibreCatalog=$json;`n"
$targetPath = [System.IO.Path]::GetFullPath($Target)
[System.IO.File]::WriteAllText($targetPath, $script, $utf8)

[pscustomobject]@{
  Source = $sourcePath
  Target = $targetPath
  Rows = $rows.Count
  Terms = $names.Count
  Bytes = ([System.IO.FileInfo]::new($targetPath)).Length
  SHA256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $targetPath).Hash.ToLowerInvariant()
  IndexEngine = "llc_index"
  Indexer = $indexerPath
  IndexerSHA256 = $indexerHash
  WorkDirectory = $workPath
  IndexLog = $indexLogPath
}
