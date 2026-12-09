param(
  [Parameter(Mandatory = $true)]
  [string]$Source,

  [Parameter(Mandatory = $true)]
  [string]$Target
)

$ErrorActionPreference = "Stop"
$sourcePath = (Resolve-Path -LiteralPath $Source).Path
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

$postings = [System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[int]]]::new([System.StringComparer]::Ordinal)
$rowNumber = -1
$rows | ForEach-Object {
  $rowNumber++
  $searchable = (($_[0], $_[1], $_[2], $_[6]) -join " ").ToLowerInvariant()
  $tokens = @([regex]::Matches($searchable, '[\p{L}\p{N}]+') | ForEach-Object { $_.Value } | Sort-Object -Unique)
  $tokens | ForEach-Object {
    if (!$postings.ContainsKey($_)) {
      $postings.Add($_, [System.Collections.Generic.List[int]]::new())
    }
    $postings[$_].Add($rowNumber)
  }
}

$names = @($postings.Keys | Sort-Object)
$indices = @($names | ForEach-Object { ,@($postings[$_]) })
$payload = [ordered]@{
  schema_version = 1
  source = "https://api.mercadolibre.com/sites/MLA/categories/all"
  source_created = "2026-12-09T05:04:10.000Z"
  fields = @("id", "name", "path", "total_items", "children", "permalink", "catalog_domain")
  rows = $rows
  names = $names
  indices = $indices
}

$json = $payload | ConvertTo-Json -Compress -Depth 8
$script = "// Generated from the official MLA complete category dump. No runtime request is required.`n'use strict';`nglobalThis.mercadoLibreCatalog=$json;`n"
$targetPath = [System.IO.Path]::GetFullPath($Target)
[System.IO.File]::WriteAllText($targetPath, $script, [System.Text.UTF8Encoding]::new($false))

[pscustomobject]@{
  Source = $sourcePath
  Target = $targetPath
  Rows = $rows.Count
  Terms = $names.Count
  Bytes = ([System.IO.FileInfo]::new($targetPath)).Length
  SHA256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $targetPath).Hash.ToLowerInvariant()
}
