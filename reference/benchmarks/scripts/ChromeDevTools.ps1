function Send-Cdp {
  param([string]$Method, [hashtable]$Parameters = @{}, [string]$SessionId = '')
  $script:nextMessageId++
  $messageId = $script:nextMessageId
  $messageObject = @{ id = $messageId; method = $Method; params = $Parameters }
  if ($SessionId) { $messageObject.sessionId = $SessionId }
  $message = $messageObject | ConvertTo-Json -Depth 20 -Compress
  $bytes = [Text.Encoding]::UTF8.GetBytes($message)
  $null = $script:socket.SendAsync([ArraySegment[byte]]::new($bytes), [Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
  while ($true) {
    $stream = [IO.MemoryStream]::new()
    do {
      $buffer = New-Object byte[] 65536
      $received = $script:socket.ReceiveAsync([ArraySegment[byte]]::new($buffer), [Threading.CancellationToken]::None).GetAwaiter().GetResult()
      if ($received.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close) { throw 'Chrome closed the DevTools socket' }
      $stream.Write($buffer, 0, $received.Count)
    } while (-not $received.EndOfMessage)
    $response = [Text.Encoding]::UTF8.GetString($stream.ToArray()) | ConvertFrom-Json
    if ($response.method -in @('Runtime.consoleAPICalled', 'Runtime.exceptionThrown', 'Log.entryAdded')) {
      $eventWriter.WriteLine(($response | ConvertTo-Json -Depth 24 -Compress))
      $eventWriter.Flush()
    }
    if ($response.id -eq $messageId) {
      if ($response.error) { throw ($response.error | ConvertTo-Json -Compress) }
      return $response.result
    }
  }
}

function Capture-CdpScreenshot {
  param([string]$Path)
  $capture = Send-Cdp 'Page.captureScreenshot' @{ format = 'png'; fromSurface = $true; captureBeyondViewport = $false }
  [IO.File]::WriteAllBytes($Path, [Convert]::FromBase64String($capture.data))
}
