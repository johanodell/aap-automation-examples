# Visual effects for best performance in the default profile (new users) and every
# existing profile - loaded ones in HKEY_USERS, the others by loading NTUSER.DAT.
[CmdletBinding(SupportsShouldProcess)]
param()
$settings = @(
  # "Adjust for best performance", but keep smooth fonts (FontSmoothing)
  @{ Key = 'Control Panel\Desktop'; Name = 'UserPreferencesMask'; Type = 'Binary'
     Value = [byte[]](0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00) }
  @{ Key = 'Control Panel\Desktop'; Name = 'FontSmoothing'; Type = 'String'; Value = '2' }
  @{ Key = 'Control Panel\Desktop\WindowMetrics'; Name = 'MinAnimate'; Type = 'String'; Value = '0' }
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects'; Name = 'VisualFXSetting'; Type = 'DWord'; Value = 3 }
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarAnimations'; Type = 'DWord'; Value = 0 }
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ListviewAlphaSelect'; Type = 'DWord'; Value = 0 }
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ListviewShadow'; Type = 'DWord'; Value = 0 }
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Name = 'EnableTransparency'; Type = 'DWord'; Value = 0 }
  @{ Key = 'Software\Microsoft\Windows\DWM'; Name = 'EnableAeroPeek'; Type = 'DWord'; Value = 0 }
)
$Ansible.Changed = $false
$updated = @()

function Set-UserValues([string]$Root, [string]$Label) {
  foreach ($s in $settings) {
    $path = "Registry::$Root\$($s.Key)"
    $current = (Get-ItemProperty -Path $path -Name $s.Name -ErrorAction SilentlyContinue).($s.Name)
    $same = if ($s.Type -eq 'Binary') { ($current -join ',') -eq ($s.Value -join ',') } else { "$current" -eq "$($s.Value)" }
    if (-not $same) {
      if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
      New-ItemProperty -Path $path -Name $s.Name -PropertyType $s.Type -Value $s.Value -Force | Out-Null
      $script:Ansible.Changed = $true
      if ($script:updated -notcontains $Label) { $script:updated += $Label }
    }
  }
}

$hives = @([PSCustomObject]@{ Label = 'Default'; Sid = $null; File = 'C:\Users\Default\NTUSER.DAT' })
Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special } | ForEach-Object {
  $hives += [PSCustomObject]@{ Label = Split-Path $_.LocalPath -Leaf; Sid = $_.SID
                               File = Join-Path $_.LocalPath 'NTUSER.DAT' }
}
foreach ($h in $hives) {
  if ($h.Sid -and (Test-Path "Registry::HKEY_USERS\$($h.Sid)")) {
    Set-UserValues "HKEY_USERS\$($h.Sid)" $h.Label          # signed in
  } elseif (Test-Path $h.File) {
    reg.exe load 'HKU\AnsibleTmp' $h.File | Out-Null
    try { Set-UserValues 'HKEY_USERS\AnsibleTmp' $h.Label }
    finally { [gc]::Collect(); [gc]::WaitForPendingFinalizers(); reg.exe unload 'HKU\AnsibleTmp' | Out-Null }
  }
}
$updated
