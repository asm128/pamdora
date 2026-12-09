param(
  [Parameter(Mandatory = $true)]
  [string]$OutputDirectory,
  [int]$Port = 9412,
  [ValidateSet('current', 'reference')]
  [string]$Version = 'current'
)

$ErrorActionPreference = "Stop"
$chromeProcess = $null
$socket = $null
$nextMessageId = 0
$eventWriter = $null
$sharedPath = Join-Path $PSScriptRoot 'ChromeDevTools.ps1'
. $sharedPath
$pageUrl = if ($Version -eq 'current') { 'file:///D:/enterprise/factor_nine_focus/index.html' } else { 'file:///D:/enterprise/factor_nine_focus/reference/index.html' }
$expectedEngine = if ($Version -eq 'current') { 'llc_index' } else { '' }
$expectedTerms = if ($Version -eq 'current') { 24212 } else { 20903 }
$expectedTiming = if ($Version -eq 'current') { 'LLC index.+zero requests' } else { 'PowerShell reference.+zero requests' }

function Read-CatalogState {
  (Send-Cdp 'Runtime.evaluate' @{expression = @'
(()=>{const w=document.querySelector('[data-window-id="catalog"]'),r=w.getBoundingClientRect(),d=document.querySelector('.sgui-workspace').getBoundingClientRect(),c=globalThis.mercadoLibreCatalog;return {ready:c?.rows.length||0,indexEngine:c?.index_engine||'',terms:c?.names.length||0,active:w.classList.contains('is-active'),window:{x:r.x,y:r.y,width:r.width,height:r.height},workspace:{x:d.x,y:d.y,width:d.width,height:d.height},body:{width:document.documentElement.scrollWidth,height:document.documentElement.scrollHeight,viewportWidth:innerWidth,viewportHeight:innerHeight,scrollX,scrollY},query:document.getElementById('catalog-search').value,count:document.getElementById('catalog-result-count').textContent,note:document.getElementById('catalog-result-note').textContent,time:document.getElementById('catalog-search-time').textContent,visibleRows:document.querySelectorAll('#catalog-results .catalog-row').length,selected:document.getElementById('catalog-detail-name').textContent,selectedId:document.getElementById('catalog-detail-id').textContent,resources:performance.getEntriesByType('resource').map(entry=>entry.name),source:location.href};})()
'@; returnByValue = $true}).result.value
}

function Click-Selector([string]$Selector) {
  $selectorJson = $Selector | ConvertTo-Json -Compress
  $point = (Send-Cdp 'Runtime.evaluate' @{expression = "(()=>{const r=document.querySelector($selectorJson).getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};})()"; returnByValue = $true}).result.value
  Send-Cdp 'Input.dispatchMouseEvent' @{type = 'mousePressed'; x = $point.x; y = $point.y; button = 'left'; clickCount = 1} | Out-Null
  Send-Cdp 'Input.dispatchMouseEvent' @{type = 'mouseReleased'; x = $point.x; y = $point.y; button = 'left'; clickCount = 1} | Out-Null
  Start-Sleep -Milliseconds 150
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
  Send-Cdp 'Emulation.setDeviceMetricsOverride' @{width = 1920; height = 1080; deviceScaleFactor = 1; mobile = $false} | Out-Null
  Send-Cdp 'Page.navigate' @{url = $pageUrl} | Out-Null
  do {
    Start-Sleep -Milliseconds 200
    $ready = (Send-Cdp 'Runtime.evaluate' @{expression = 'globalThis.mercadoLibreCatalog?.rows.length||0'; returnByValue = $true}).result.value
  } while ($ready -ne 12375 -and [DateTime]::UtcNow -lt $deadline)
  if ($ready -ne 12375) { throw "Catalog initialized with $ready rows instead of 12375." }
  Start-Sleep -Milliseconds 300

  $initial = Read-CatalogState
  if ($initial.indexEngine -ne $expectedEngine -or $initial.terms -ne $expectedTerms) { throw "The loaded $Version catalog did not expose the expected index provenance and term count." }
  if (!$initial.active -or $initial.visibleRows -ne 250 -or $initial.selectedId -notmatch '^MLA') { throw 'Initial local catalog viewport did not render or select a category.' }
  if ($initial.body.width -gt $initial.body.viewportWidth -or $initial.body.height -gt $initial.body.viewportHeight -or $initial.body.scrollX -ne 0 -or $initial.body.scrollY -ne 0) { throw 'Page-level scrolling or overflow was detected.' }
  Capture-CdpScreenshot (Join-Path $OutputDirectory 'catalog-initial.png')

  Send-Cdp 'Network.setBlockedURLs' @{urls = @('file://*', 'http://*', 'https://*')} | Out-Null
  Send-Cdp 'Network.emulateNetworkConditions' @{offline = $true; latency = 0; downloadThroughput = 0; uploadThroughput = 0} | Out-Null
  Click-Selector '#catalog-search'
  Send-Cdp 'Input.insertText' @{text = 'computadoras'} | Out-Null
  Start-Sleep -Milliseconds 300
  $searched = Read-CatalogState
  if ($searched.query -ne 'computadoras' -or $searched.visibleRows -lt 1 -or $searched.selectedId -notmatch '^MLA' -or $searched.time -notmatch $expectedTiming) { throw "Offline category search did not produce the expected $Version local results." }
  if ($searched.resources.Count -ne $initial.resources.Count) { throw 'Search loaded an additional resource.' }
  Capture-CdpScreenshot (Join-Path $OutputDirectory 'catalog-offline-search.png')

  if ($searched.visibleRows -gt 1) {
    Click-Selector '#catalog-results .catalog-row:nth-child(2)'
  }
  $selected = Read-CatalogState
  if ($searched.visibleRows -gt 1 -and $selected.selectedId -eq $searched.selectedId) { throw 'Selecting another result did not update the detail pane.' }
  Capture-CdpScreenshot (Join-Path $OutputDirectory 'catalog-selected-detail.png')

  Click-Selector '[data-window-id="catalog"] [data-window-command="maximize"]'
  $maximized = Read-CatalogState
  if ($maximized.window.width -lt $maximized.workspace.width - 2 -or $maximized.window.height -lt $maximized.workspace.height - 2) { throw 'Catalog maximize did not fill the Factor Nine workspace.' }
  Capture-CdpScreenshot (Join-Path $OutputDirectory 'catalog-maximized.png')

  $result = [ordered]@{
    pass = $true
    initial = $initial
    searched = $searched
    selected = $selected
    maximized = $maximized
    offlineDuringSearch = $true
    runtimeResourceDelta = $searched.resources.Count - $initial.resources.Count
  }
  $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $OutputDirectory 'result.json') -Encoding UTF8
  Write-Output "PASS: $Version rendered and searched 12,375 local MLA categories offline with no runtime resource request."
}
finally {
  if ($socket) { $socket.Dispose() }
  if ($eventWriter) { $eventWriter.Dispose() }
  if ($chromeProcess -and !$chromeProcess.HasExited) { Stop-Process -Id $chromeProcess.Id -Force -ErrorAction SilentlyContinue }
}
