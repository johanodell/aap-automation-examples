# Domain controller, DNS, time offset, domain trust and extra dependencies, tested
# from the server. Read-only.
[CmdletBinding()]
param([string]$Domain, [object[]]$Extra)
$ErrorActionPreference = 'Stop'
$Ansible.Changed = $false
function Test-Tcp([string]$Name, [int]$Port) {
  $c = New-Object System.Net.Sockets.TcpClient
  try { if ($c.ConnectAsync($Name, $Port).Wait(2000) -and $c.Connected) { 'open' } else { 'no answer within 2 s' } }
  catch { $_.Exception.GetBaseException().Message }
  finally { $c.Dispose() }
}
$r = [ordered]@{ dc = ''; checks = @(); dns = @(); time_offset_s = $null; secure_channel = '' }
$targets = @()
if ($Domain) {
  # the DC this server uses (netlogon - no credentials leave the server)
  $dc = (cmd /c "nltest /dsgetdc:$Domain 2>nul" | Select-String 'DC: \\\\(\S+)').Matches | Select-Object -First 1
  if ($dc) {
    $r.dc = $dc.Groups[1].Value
    $targets += [ordered]@{ what = 'Domain controller (LDAP)'; name = $r.dc; port = 389 }
    $targets += [ordered]@{ what = 'Domain controller (Kerberos)'; name = $r.dc; port = 88 }
    $chart = cmd /c "w32tm /stripchart /computer:$($r.dc) /samples:1 /dataonly 2>nul"
    $offset = ($chart | Select-String '([+-]\d+\.\d+)s').Matches | Select-Object -First 1
    if ($offset) { $r.time_offset_s = [math]::Round([double]$offset.Groups[1].Value, 2) }
  }
  $sc = cmd /c "nltest /sc_query:$Domain 2>nul" | Out-String
  $r.secure_channel = if ($sc -match 'NERR_Success') { 'ok' } else {
    (($sc -split "`r?`n") | Where-Object { $_ -match 'Status|ERROR' } | Select-Object -First 1).Trim()
  }
}
foreach ($ip in (Get-DnsClientServerAddress -AddressFamily IPv4 | ForEach-Object ServerAddresses | Sort-Object -Unique)) {
  $targets += [ordered]@{ what = 'DNS server'; name = $ip; port = 53 }
}
foreach ($d in $Extra) { $targets += [ordered]@{ what = "$($d.what)"; name = "$($d.name)"; port = [int]$d.port } }
$r.checks = @($targets | ForEach-Object { $_.result = Test-Tcp $_.name $_.port; $_ })
foreach ($n in @($Domain, "$env:COMPUTERNAME.$Domain") | Where-Object { $_ -and $_ -ne ".$Domain" }) {
  try { Resolve-DnsName $n -DnsOnly -QuickTimeout -ErrorAction Stop | Out-Null; $res = 'ok' } catch { $res = $_.Exception.Message }
  $r.dns += [ordered]@{ name = $n; result = $res }
}
$r
