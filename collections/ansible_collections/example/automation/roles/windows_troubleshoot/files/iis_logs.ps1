# 5xx answers in the IIS logs and the HTTP.sys error log. Read-only.
[CmdletBinding()]
param([int]$Hours)
$ErrorActionPreference = 'Stop'
$Ansible.Changed = $false
Import-Module WebAdministration
$since = (Get-Date).ToUniversalTime().AddHours(-$Hours)
# W3C logs (times in UTC). IIS writes with a delay of up to a minute.
# Answers HTTP.sys gives itself - e.g. 503 when the application pool is
# stopped - never reach the IIS log, only HTTPERR.
function Read-W3C([string]$Dir, [string]$Filter) {
  $out = [ordered]@{ requests = 0; errors = 0; last = ''; top = @{} }
  if (-not (Test-Path -LiteralPath $Dir)) { return $out }
  foreach ($file in Get-ChildItem -LiteralPath $Dir -Filter $Filter | Where-Object LastWriteTimeUtc -ge $since) {
    $reader = New-Object IO.StreamReader([IO.File]::Open($file.FullName, 'Open', 'Read', 'ReadWrite'))
    try {
      $f = @{}
      while ($null -ne ($line = $reader.ReadLine())) {
        if ($line.StartsWith('#Fields:')) {
          $names = $line.Substring(8).Trim().Split(' '); $f = @{}
          for ($i = 0; $i -lt $names.Count; $i++) { $f[$names[$i]] = $i }
          continue
        }
        if ($line.StartsWith('#') -or -not $f.ContainsKey('date')) { continue }
        $c = $line.Split(' ')
        $t = [datetime]::ParseExact("$($c[$f['date']]) $($c[$f['time']])", 'yyyy-MM-dd HH:mm:ss', $null)
        if ($t -lt $since) { continue }
        $out.requests++
        $status = $c[$f['sc-status']]
        if ($status -match '^5\d\d$') {
          $out.errors++
          $out.last = $t.ToString('yyyy-MM-dd HH:mm') + ' UTC'
          $what = if ($f.ContainsKey('s-reason')) { $c[$f['s-reason']] } else { $c[$f['cs-uri-stem']] }
          $key = "$status $what"
          $out.top[$key] = 1 + [int]$out.top[$key]
        }
      }
    } finally { $reader.Dispose() }
  }
  $out.top = @($out.top.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 3 | ForEach-Object { "$($_.Key) ($($_.Value)x)" })
  $out
}
$sites = @(Get-Website | ForEach-Object {
  $dir = Join-Path ([Environment]::ExpandEnvironmentVariables($_.logFile.directory)) "W3SVC$($_.id)"
  $log = Read-W3C $dir '*.log'
  [ordered]@{ name = $_.name; requests = $log.requests; errors = $log.errors; last = $log.last; top = $log.top } })
$httperr = Read-W3C "$env:SystemRoot\System32\LogFiles\HTTPERR" 'httperr*.log'
[ordered]@{ sites = $sites; httperr = $httperr }
