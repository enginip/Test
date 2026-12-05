# Legt Verknuepfungen an: Desktop + Autostart (startet automatisch mit Windows)
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
Get-ChildItem $dir | Unblock-File -ErrorAction SilentlyContinue
$vbs = Join-Path $dir 'Start.vbs'
$shell = New-Object -ComObject WScript.Shell
$targets = @(
    (Join-Path ([Environment]::GetFolderPath('Desktop')) 'TagesAufgaben.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Startup')) 'TagesAufgaben.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Programs')) 'TagesAufgaben.lnk')
)
foreach ($p in $targets) {
    $lnk = $shell.CreateShortcut($p)
    $lnk.TargetPath = "$env:WINDIR\System32\wscript.exe"
    $lnk.Arguments = "`"$vbs`""
    $lnk.WorkingDirectory = $dir
    $lnk.IconLocation = "$env:WINDIR\System32\imageres.dll,102"
    $lnk.Description = 'TagesAufgaben - meine Aufgaben fuer heute'
    $lnk.Save()
}
Write-Host ''
Write-Host 'Fertig! TagesAufgaben ist eingerichtet:' -ForegroundColor Green
Write-Host ' - Verknuepfung auf dem Desktop'
Write-Host ' - startet ab jetzt automatisch mit Windows'
Write-Host ' - im Startmenue unter "TagesAufgaben"'
Write-Host ''
Start-Process "$env:WINDIR\System32\wscript.exe" -ArgumentList "`"$vbs`""
