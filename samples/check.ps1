# Installs, starts and removes each file of one build, as a person would.
$ErrorActionPreference = "Continue"
$bad = 0
function Say($s) { Write-Host "RESULT $s" }
$arts = (gh api "repos/$env:GITHUB_REPOSITORY/actions/runs/$env:RUN/artifacts" | ConvertFrom-Json).artifacts
New-Item -ItemType Directory got | Out-Null
foreach ($a in $arts) {
  if ($a.name -like "pc-report*") { continue }
  curl.exe -sSL -H "Authorization: Bearer $env:GH_TOKEN" -o "got/$($a.name)" "https://api.github.com/repos/$env:GITHUB_REPOSITORY/actions/artifacts/$($a.id)/zip"
}
Get-ChildItem got | ForEach-Object { Say "file $($_.Name) $($_.Length)" }

function Try-Open($exe, $label) {
  $before = (Get-Process).Id
  $p = Start-Process -FilePath $exe -PassThru -WorkingDirectory (Split-Path $exe)
  $titles = @()
  for ($i = 0; $i -lt 25 -and -not $titles; $i++) {
    Start-Sleep 1
    $new = Get-Process | Where-Object { $_.Id -notin $before }
    $titles = @($new | Where-Object { $_.MainWindowTitle } | ForEach-Object { "$($_.ProcessName)='$($_.MainWindowTitle)'" })
    if ($p.HasExited -and $i -gt 12) { break }
  }
  if ($titles) { Say "ok $label window $($titles -join ', ')" }
  elseif ($p.HasExited -and $p.ExitCode -eq 0) { Say "ok $label ended with 0" }
  elseif (-not $p.HasExited) { Say "ok? $label still running, no window title: $($p.ProcessName) path $($p.Path); new: $((Get-Process | Where-Object { $_.Id -notin $before } | ForEach-Object ProcessName) -join ', ')" }
  else { Say "FAIL $label exit $($p.ExitCode)"; $script:bad++ }
  Get-Process | Where-Object { $_.Id -notin $before -and $_.Path -and ($_.Path -like "*T-*" -or $_.Path -like "*T *" -or $_.Path -like "*Mes*" -or $_.Id -eq $p.Id) } | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep 2
}
$menus = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs", "$env:USERPROFILE\Desktop", "$env:PUBLIC\Desktop"
function Links { Get-ChildItem $menus -Recurse -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object FullName }
$keys = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
function Programs { Get-ItemProperty $keys -ErrorAction SilentlyContinue }

function Try-Install($file, $label, $how) {
  $l0 = @(Links); $p0 = @(Programs | ForEach-Object PSPath)
  $code = & $how $file
  Start-Sleep 3
  $links = @(Links | Where-Object { $_ -notin $l0 }); $prog = @(Programs | Where-Object { $_.PSPath -notin $p0 })
  Say "$label exit $code, entries: $(($prog | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" }) -join '; '), links: $(($links | ForEach-Object { Split-Path $_ -Leaf }) -join '; ')"
  if ($code -ne 0 -or -not $prog -or -not $links) { Say "FAIL $label did not install"; $script:bad++; return }
  Try-Open $links[0] "$label opened from Start menu"
  $e = $prog[0]
  if ($file -like "*.msi") { $x = (Start-Process msiexec -ArgumentList "/x", "`"$file`"", "/qn" -Wait -PassThru).ExitCode }
  else {
    $u = if ($e.QuietUninstallString) { $e.QuietUninstallString } else { "$($e.UninstallString) /VERYSILENT /S" }
    $m = [regex]::Match($u, '^"([^"]+)"\s*(.*)$')
    Say "$label uninstaller: $u"
    $x = (Start-Process $m.Groups[1].Value -ArgumentList $m.Groups[2].Value -Wait -PassThru).ExitCode
  }
  Start-Sleep 8
  $left = @(Programs | Where-Object { $_.PSPath -notin $p0 }).Count + @(Links | Where-Object { $_ -notin $l0 }).Count
  if ($x -eq 0 -and $left -eq 0) { Say "ok $label removed" } else { Say "FAIL $label remove exit $x left $left"; $script:bad++ }
}
$setup = { param($f)
  $inno = [bool](Select-String -Path $f -Pattern "Inno Setup" -Encoding ascii -Quiet)
  $a = if ($inno) { "/VERYSILENT", "/SUPPRESSMSGBOXES", "/CURRENTUSER" } else { , "/S" }
  (Start-Process $f -ArgumentList $a -Wait -PassThru).ExitCode }
$msi = { param($f) (Start-Process msiexec -ArgumentList "/i", "`"$f`"", "/qn", "/l*v", "msi.log" -Wait -PassThru).ExitCode }

foreach ($f in Get-ChildItem got) {
  if ($f.Name -like "*-Portable.exe") { Try-Open $f.FullName "portable" }
  elseif ($f.Name -like "*-Setup.exe") { Try-Install $f.FullName "installer" $setup }
  elseif ($f.Name -like "*.msi") { Try-Install $f.FullName "msi" $msi }
  elseif ($f.Name -like "*-Folder.zip") {
    Expand-Archive $f.FullName open
    $top = @(Get-ChildItem open); $exe = Get-ChildItem open\*\*.exe | Where-Object Name -notin "createdump.exe", "elevate.exe" | Sort-Object Length -Descending | Select-Object -First 1
    Say "folder holds $($top.Count) at top, exe: $($exe.Name)"
    if ($exe) { Try-Open $exe.FullName "folder" } else { Get-ChildItem open\* -Recurse -Name | ForEach-Object { Say "  $_" } }
  }
}
Say "problems: $bad"
exit $bad
