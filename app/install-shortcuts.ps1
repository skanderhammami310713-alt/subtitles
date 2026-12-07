# Creates "Subtitle Prompter" shortcuts on the Desktop and in the Start menu.
# Run again any time (e.g. after moving the folder). Delete the two .lnk files to uninstall.
$here = $PSScriptRoot
$root = (Resolve-Path (Join-Path $here '..')).Path
$sh = New-Object -ComObject WScript.Shell
foreach ($dir in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
  $lnk = $sh.CreateShortcut((Join-Path $dir 'Subtitle Prompter.lnk'))
  $lnk.TargetPath = "$env:WINDIR\System32\wscript.exe"
  $lnk.Arguments = '"' + (Join-Path $here 'Subtitle Prompter.vbs') + '"'
  $lnk.WorkingDirectory = $root
  $lnk.IconLocation = (Join-Path $root 'icon.ico') + ',0'
  $lnk.Description = 'Subtitle / lyrics teleprompter'
  $lnk.Save()
  "Created $($lnk.FullName)"
}
