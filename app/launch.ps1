# Subtitle Prompter launcher.
# Serves the app on http://localhost:<port>/ (only reachable from this PC) and opens it in its own
# Chrome/Edge app window. A real http origin is needed because browsers block the microphone /
# speech recognition for pages opened straight from a file.
# The server stops by itself ~90 s after the app window is closed (the page sends a heartbeat).
param([int]$Port = 8765)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$url  = "http://localhost:$Port/"

function Find-Browser {
  $candidates = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
    "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe"
  )
  foreach ($exe in 'msedge.exe', 'chrome.exe') {
    foreach ($hive in 'HKCU', 'HKLM') {
      $k = "${hive}:\Software\Microsoft\Windows\CurrentVersion\App Paths\$exe"
      try { $v = (Get-ItemProperty $k -ErrorAction Stop).'(default)'; if ($v) { $candidates += $v } } catch {}
    }
  }
  foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { return $c } }
  return $null
}

function Test-Server {
  try { (Invoke-WebRequest "${url}ping" -UseBasicParsing -TimeoutSec 1).Content -eq 'subtitle-prompter' } catch { $false }
}

function Open-App {
  $browser = Find-Browser
  if ($browser) { Start-Process $browser -ArgumentList "--app=$url", '--window-size=1280,800' }
  else { Start-Process $url }   # fall back to the default browser
}

# Already running (another window open)? Just open a new window.
if (Test-Server) { Open-App; return }

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($url)
$listener.Start()

$mime = @{
  '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript; charset=utf-8'; '.css' = 'text/css; charset=utf-8'
  '.png' = 'image/png'; '.ico' = 'image/x-icon'; '.svg' = 'image/svg+xml'
  '.webmanifest' = 'application/manifest+json'; '.json' = 'application/json'
  '.srt' = 'text/plain; charset=utf-8'; '.vtt' = 'text/vtt; charset=utf-8'; '.txt' = 'text/plain; charset=utf-8'
}

Open-App
$last = Get-Date
try {
  while ($listener.IsListening) {
    $task = $listener.GetContextAsync()
    while (-not $task.AsyncWaitHandle.WaitOne(1000)) {
      if (((Get-Date) - $last).TotalSeconds -gt 90) { return }
    }
    $ctx = $task.Result; $last = Get-Date
    $res = $ctx.Response
    try {
      $rel = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath).TrimStart('/')
      if ($rel -eq 'ping') {
        $bytes = [Text.Encoding]::UTF8.GetBytes('subtitle-prompter'); $res.ContentType = 'text/plain'
      } else {
        if (-not $rel) { $rel = 'index.html' }
        $full = [IO.Path]::GetFullPath((Join-Path $root $rel))
        if (-not $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path $full -PathType Leaf) -or $full -like "$root\app\*") {
          $res.StatusCode = 404; $bytes = [Text.Encoding]::UTF8.GetBytes('not found')
        } else {
          $bytes = [IO.File]::ReadAllBytes($full)
          $ext = [IO.Path]::GetExtension($full).ToLower()
          $res.ContentType = if ($mime.ContainsKey($ext)) { $mime[$ext] } else { 'application/octet-stream' }
          $res.Headers['Cache-Control'] = 'no-cache'
        }
      }
      $res.ContentLength64 = $bytes.Length
      $res.OutputStream.Write($bytes, 0, $bytes.Length)
    } catch {} finally { try { $res.Close() } catch {} }
  }
} finally { $listener.Stop(); $listener.Close() }
