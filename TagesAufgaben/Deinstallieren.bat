@echo off
powershell.exe -NoProfile -Command "foreach($f in 'Desktop','Startup','Programs'){ Remove-Item (Join-Path ([Environment]::GetFolderPath($f)) 'TagesAufgaben.lnk') -ErrorAction SilentlyContinue }"
echo Verknuepfungen entfernt. Deine Aufgaben bleiben in %APPDATA%\TagesAufgaben gespeichert.
pause
