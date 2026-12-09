param(
  [Parameter(Mandatory = $true)]
  [string]$OutputDirectory,

  [int]$Port = 9413,
  [int]$LoadTrials = 20,
  [int]$SearchTrials = 4,
  [int]$WarmupCycles = 10,
  [int]$MeasuredCycles = 100
)

$ErrorActionPreference = "Stop"
$chromeProcess = $null
$socket = $null
$nextMessageId = 0
$eventWriter = $null
$sharedPath = Join-Path $PSScriptRoot 'ChromeDevTools.ps1'
. $sharedPath

$versions = [ordered]@{
  current = [ordered]@{
    url = 'file:///D:/enterprise/factor_nine_focus/index.html'
    engine = 'llc_index'
    terms = 24212
    bytes = 3011432
    sha256 = 'b9b55a551db2e41d98daa6cf16d64cee2e476209e3a008bd375864c333e8abf5'
  }
  reference = [ordered]@{
    url = 'file:///D:/enterprise/factor_nine_focus/reference/index.html'
    engine = ''
    terms = 20903
    bytes = 3066299
    sha256 = 'bac40d064c8d2733f07c87b2b9e402873b844e2f8a21a16c95cce31bee78587e'
  }
}
$queries = @('i', 'im', 'imp', 'computadoras', 'vehiculos', 'limpieza', 'MLA86838', 'zzzzzz')

function Wait-CatalogReady([string]$VersionName) {
  $expected = $versions[$VersionName]
  $deadline = [DateTime]::UtcNow.AddSeconds(30)
  $state = $null
  do {
    Start-Sleep -Milliseconds 10
    try {
      $state = (Send-Cdp 'Runtime.evaluate' @{expression = @'
(()=>{const c=globalThis.mercadoLibreCatalog;return {ready:document.readyState,rows:c?.rows.length||0,terms:c?.names.length||0,engine:c?.index_engine||'',visible:document.querySelectorAll('#catalog-results .catalog-row').length,resources:performance.getEntriesByType('resource').length};})()
'@; returnByValue = $true}).result.value
    }
    catch {
      $state = $null
    }
  } while ((!$state -or $state.ready -ne 'complete' -or $state.rows -ne 12375 -or $state.visible -ne 250) -and [DateTime]::UtcNow -lt $deadline)

  if (!$state -or $state.ready -ne 'complete' -or $state.rows -ne 12375 -or $state.visible -ne 250) {
    throw "$VersionName did not become ready with 12,375 rows and 250 rendered results."
  }
  if ($state.terms -ne $expected.terms -or $state.engine -ne $expected.engine) {
    throw "$VersionName loaded unexpected index provenance: engine '$($state.engine)', terms $($state.terms)."
  }
  $state
}

function Open-Catalog([string]$VersionName) {
  $version = $versions[$VersionName]
  Send-Cdp 'Network.emulateNetworkConditions' @{offline = $false; latency = 0; downloadThroughput = -1; uploadThroughput = -1} | Out-Null
  $timer = [Diagnostics.Stopwatch]::StartNew()
  Send-Cdp 'Page.navigate' @{url = $version.url} | Out-Null
  $state = Wait-CatalogReady $VersionName
  $timer.Stop()
  [pscustomobject]@{
    version = $VersionName
    elapsedMs = $timer.Elapsed.TotalMilliseconds
    rows = $state.rows
    terms = $state.terms
    engine = $state.engine
    resources = $state.resources
  }
}

function Measure-SearchBatch([string]$VersionName, [int]$Trial) {
  $opened = Open-Catalog $VersionName
  Send-Cdp 'Network.emulateNetworkConditions' @{offline = $true; latency = 0; downloadThroughput = 0; uploadThroughput = 0} | Out-Null
  $queryJson = $queries | ConvertTo-Json -Compress
  $expression = @"
(()=>{
  const queries=$queryJson;
  const input=document.getElementById('catalog-search');
  const run=query=>{
    input.value=query;
    const started=performance.now();
    input.dispatchEvent(new Event('input',{bubbles:true}));
    const dispatchElapsed=performance.now()-started;
    return {
      query,
      dispatchElapsed,
      reportedElapsed:parseFloat(document.getElementById('catalog-search-time').textContent),
      matches:Number(document.getElementById('catalog-result-count').textContent.replace(/[^0-9]/g,'')),
      visible:document.querySelectorAll('#catalog-results .catalog-row').length,
      selectedId:document.getElementById('catalog-detail-id').textContent
    };
  };
  Array.from({length:$WarmupCycles}).forEach(()=>queries.forEach(run));
  const samples=[];
  Array.from({length:$MeasuredCycles}).forEach(()=>queries.forEach(query=>samples.push(run(query))));
  return {samples,resources:performance.getEntriesByType('resource').length};
})()
"@
  $measured = (Send-Cdp 'Runtime.evaluate' @{expression = $expression; returnByValue = $true}).result.value
  if ($measured.resources -ne $opened.resources) {
    throw "$VersionName search trial $Trial loaded a runtime resource."
  }
  @($measured.samples | ForEach-Object {
    [pscustomobject]@{
      version = $VersionName
      trial = $Trial
      query = $_.query
      dispatchElapsedMs = [double]$_.dispatchElapsed
      reportedElapsedMs = [double]$_.reportedElapsed
      matches = [int]$_.matches
      visible = [int]$_.visible
      selectedId = [string]$_.selectedId
    }
  })
}

function Get-Stats([object[]]$Values) {
  [double[]]$sorted = @($Values | ForEach-Object { [double]$_ } | Sort-Object)
  if (!$sorted.Count) { return $null }
  $middle = [Math]::Floor($sorted.Count / 2)
  $median = if ($sorted.Count % 2) { $sorted[$middle] } else { ($sorted[$middle - 1] + $sorted[$middle]) / 2 }
  $p95Index = [Math]::Min($sorted.Count - 1, [Math]::Ceiling($sorted.Count * 0.95) - 1)
  [ordered]@{
    count = $sorted.Count
    min = $sorted[0]
    median = $median
    mean = ($sorted | Measure-Object -Average).Average
    p95 = $sorted[$p95Index]
    max = $sorted[-1]
  }
}

function Get-AlternatingPlan([int]$Trials) {
  @(1..$Trials | ForEach-Object {
    $trial = $_
    $order = if ($trial % 2) { @('current', 'reference') } else { @('reference', 'current') }
    $order | ForEach-Object { [pscustomobject]@{trial = $trial; version = $_} }
  })
}

try {
  New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
  $eventWriter = [IO.StreamWriter]::new((Join-Path $OutputDirectory 'browser-events.jsonl'), $false, [Text.UTF8Encoding]::new($false))
  $profilePath = Join-Path $OutputDirectory 'chrome-profile'
  $chromeProcess = Start-Process -FilePath 'C:\Program Files\Google\Chrome\Application\chrome.exe' -ArgumentList @('--headless=new', '--disable-extensions', '--no-first-run', '--no-default-browser-check', '--disable-background-networking', '--disable-component-update', '--remote-allow-origins=*', "--remote-debugging-port=$Port", '--window-size=1920,1080', '--force-device-scale-factor=1', ('--user-data-dir=' + $profilePath), 'about:blank') -PassThru -WindowStyle Hidden
  $deadline = [DateTime]::UtcNow.AddSeconds(90)
  $targets = $null
  do {
    try { $targets = Invoke-RestMethod -Uri "http://127.0.0.1:$Port/json" -TimeoutSec 1 }
    catch { Start-Sleep -Milliseconds 100 }
  } while (!$targets -and [DateTime]::UtcNow -lt $deadline)
  $page = $targets | Where-Object { $_.type -eq 'page' -and $_.webSocketDebuggerUrl } | Select-Object -First 1
  if (!$page) { throw 'Chrome DevTools page target was not available.' }
  $socket = [Net.WebSockets.ClientWebSocket]::new()
  $null = $socket.ConnectAsync([Uri]$page.webSocketDebuggerUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
  Send-Cdp 'Page.enable' | Out-Null
  Send-Cdp 'Runtime.enable' | Out-Null
  Send-Cdp 'Log.enable' | Out-Null
  Send-Cdp 'Network.enable' | Out-Null
  Send-Cdp 'Network.setCacheDisabled' @{cacheDisabled = $true} | Out-Null
  Send-Cdp 'Emulation.setDeviceMetricsOverride' @{width = 1920; height = 1080; deviceScaleFactor = 1; mobile = $false} | Out-Null

  $loadRuns = [Collections.Generic.List[object]]::new()
  Get-AlternatingPlan $LoadTrials | ForEach-Object {
    $run = Open-Catalog $_.version
    $loadRuns.Add([pscustomobject]@{version = $_.version; trial = $_.trial; elapsedMs = $run.elapsedMs})
  }

  $searchRuns = [Collections.Generic.List[object]]::new()
  Get-AlternatingPlan $SearchTrials | ForEach-Object {
    Measure-SearchBatch $_.version $_.trial | ForEach-Object { $searchRuns.Add($_) }
  }

  $loadSummary = [ordered]@{}
  $searchSummary = [ordered]@{}
  $querySummary = [ordered]@{}
  $versions.Keys | ForEach-Object {
    $versionName = $_
    $loadSummary[$versionName] = Get-Stats @($loadRuns | Where-Object version -eq $versionName | ForEach-Object elapsedMs)
    $versionSamples = @($searchRuns | Where-Object version -eq $versionName)
    $searchSummary[$versionName] = [ordered]@{
      dispatch = Get-Stats @($versionSamples | ForEach-Object dispatchElapsedMs)
      reported = Get-Stats @($versionSamples | ForEach-Object reportedElapsedMs)
    }
    $querySummary[$versionName] = [ordered]@{}
    $queries | ForEach-Object {
      $query = $_
      $samples = @($versionSamples | Where-Object query -eq $query)
      $querySummary[$versionName][$query] = [ordered]@{
        dispatch = Get-Stats @($samples | ForEach-Object dispatchElapsedMs)
        reported = Get-Stats @($samples | ForEach-Object reportedElapsedMs)
        matches = @($samples | Select-Object -ExpandProperty matches -Unique)
      }
    }
  }

  $resultDifferences = @($queries | ForEach-Object {
    $query = $_
    $currentMatches = @($querySummary.current[$query].matches)
    $referenceMatches = @($querySummary.reference[$query].matches)
    [ordered]@{
      query = $query
      currentMatches = $currentMatches
      referenceMatches = $referenceMatches
      same = (($currentMatches -join ',') -eq ($referenceMatches -join ','))
    }
  })

  $result = [ordered]@{
    pass = $true
    generatedUtc = [DateTime]::UtcNow.ToString('o')
    method = [ordered]@{
      browser = 'Google Chrome headless via DevTools Protocol'
      cacheDisabled = $true
      searchNetworkOffline = $true
      viewport = '1920x1080@1x'
      loadTrialsPerVersion = $LoadTrials
      searchTrialsPerVersion = $SearchTrials
      warmupCyclesPerTrial = $WarmupCycles
      measuredCyclesPerTrial = $MeasuredCycles
      queries = $queries
      searchSamplesPerVersion = $SearchTrials * $MeasuredCycles * $queries.Count
      order = 'alternated by trial'
    }
    versions = $versions
    loadSummary = $loadSummary
    searchSummary = $searchSummary
    querySummary = $querySummary
    resultDifferences = $resultDifferences
    loadRuns = $loadRuns
    searchRuns = $searchRuns
  }
  $result | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $OutputDirectory 'benchmark.json') -Encoding UTF8
  $summary = [ordered]@{
    pass = $true
    method = $result.method
    versions = $versions
    loadSummary = $loadSummary
    searchSummary = $searchSummary
    querySummary = $querySummary
    resultDifferences = $resultDifferences
  }
  $summary | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $OutputDirectory 'summary.json') -Encoding UTF8
  Write-Output "PASS: benchmarked $($result.method.searchSamplesPerVersion) searches and $LoadTrials page loads per version."
}
finally {
  if ($socket) { $socket.Dispose() }
  if ($eventWriter) { $eventWriter.Dispose() }
  if ($chromeProcess -and !$chromeProcess.HasExited) { Stop-Process -Id $chromeProcess.Id -Force -ErrorAction SilentlyContinue }
}
