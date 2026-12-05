# ============================================================
#  TagesAufgaben - kleine Aufgaben-App fuer die Windows-Taskleiste
#  Laeuft unten rechts im Infobereich (neben der Uhr).
#  Das Symbol zeigt, wie viele Aufgaben noch offen sind.
# ============================================================

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()

Add-Type -Namespace TA -Name Native -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wp, string lp);
'@

# ---- Nur einmal starten ------------------------------------------------
$createdNew = $false
$script:mutex = New-Object System.Threading.Mutex($true, 'Local\TagesAufgaben_EinzelInstanz', [ref]$createdNew)
if (-not $createdNew) {
    [System.Windows.Forms.MessageBox]::Show(
        "TagesAufgaben läuft bereits.`nKlicke unten rechts in der Taskleiste auf das runde Symbol.",
        'TagesAufgaben') | Out-Null
    return
}

$de = [System.Globalization.CultureInfo]::GetCultureInfo('de-DE')

# ---- Daten ---------------------------------------------------------------
$dataDir      = Join-Path $env:APPDATA 'TagesAufgaben'
$dataFile     = Join-Path $dataDir 'aufgaben.json'
$settingsFile = Join-Path $dataDir 'einstellungen.json'
if (-not (Test-Path $dataDir)) { New-Item -ItemType Directory -Path $dataDir | Out-Null }
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Load-Tasks {
    $list = New-Object System.Collections.ArrayList
    if (Test-Path $dataFile) {
        try {
            $raw = [System.IO.File]::ReadAllText($dataFile, $utf8)
            if ($raw.Trim()) {
                $parsed = ConvertFrom-Json -InputObject $raw
                foreach ($t in $parsed) {
                    [void]$list.Add([pscustomobject]@{
                        Text       = [string]$t.Text
                        Erstellt   = [string]$t.Erstellt
                        Erledigt   = [bool]$t.Erledigt
                        ErledigtAm = $(if ($t.ErledigtAm) { [string]$t.ErledigtAm } else { $null })
                    })
                }
            }
        } catch {
            Copy-Item $dataFile "$dataFile.defekt" -Force
        }
    }
    return ,$list
}

function Save-Tasks {
    $json = ConvertTo-Json -InputObject @($script:tasks.ToArray()) -Depth 4
    $tmp = "$dataFile.tmp"
    [System.IO.File]::WriteAllText($tmp, $json, $utf8)
    Move-Item -Path $tmp -Destination $dataFile -Force
}

function Load-Settings {
    $s = [pscustomobject]@{ ImmerVorne = $true }
    if (Test-Path $settingsFile) {
        try {
            $r = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($settingsFile, $utf8))
            if ($null -ne $r.ImmerVorne) { $s.ImmerVorne = [bool]$r.ImmerVorne }
        } catch { }
    }
    return $s
}

function Save-Settings {
    [System.IO.File]::WriteAllText($settingsFile, (ConvertTo-Json -InputObject $script:settings), $utf8)
}

function Today { (Get-Date).ToString('yyyy-MM-dd') }

$script:tasks    = Load-Tasks
$script:settings = Load-Settings
$script:visible  = New-Object System.Collections.ArrayList
$script:loading  = $false
$script:exiting  = $false
$script:lastDay  = Today
$script:hintShown = $false
$script:iconHandle = [IntPtr]::Zero
$script:icon = $null

# ---- Symbol mit Zahl -----------------------------------------------------
function Update-Icons([int]$open) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    if ($open -eq 0) { $col = [System.Drawing.Color]::FromArgb(46, 160, 67) }
    else             { $col = [System.Drawing.Color]::FromArgb(0, 120, 212) }
    $brush = New-Object System.Drawing.SolidBrush $col
    $g.FillEllipse($brush, 0, 0, 31, 31)
    if ($open -eq 0)     { $txt = [string][char]0x2713 }
    elseif ($open -gt 99) { $txt = '99' }
    else                  { $txt = [string]$open }
    if ($txt.Length -gt 1) { $size = 17 } else { $size = 22 }
    $font = New-Object System.Drawing.Font('Segoe UI', $size, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString($txt, $font, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF(0, 1, 32, 32)), $sf)
    $g.Dispose(); $font.Dispose(); $brush.Dispose()

    $h = $bmp.GetHicon()
    $bmp.Dispose()
    $newIcon = [System.Drawing.Icon]::FromHandle($h)

    $oldH = $script:iconHandle; $oldIcon = $script:icon
    $script:tray.Icon = $newIcon
    $script:form.Icon = $newIcon
    $script:icon = $newIcon; $script:iconHandle = $h
    if ($oldIcon) { $oldIcon.Dispose() }
    if ($oldH -ne [IntPtr]::Zero) { [void][TA.Native]::DestroyIcon($oldH) }

    if ($open -eq 0) { $tip = 'TagesAufgaben – alles erledigt!' }
    elseif ($open -eq 1) { $tip = 'TagesAufgaben – 1 Aufgabe offen' }
    else { $tip = "TagesAufgaben – $open Aufgaben offen" }
    $script:tray.Text = $tip
}

# ---- Liste neu aufbauen -------------------------------------------------
function Refresh-List {
    $today = Today
    $script:loading = $true
    $lb = $script:list
    $lb.BeginUpdate()
    $lb.Items.Clear()
    $script:visible.Clear()

    $open = @($script:tasks | Where-Object { -not $_.Erledigt })
    $done = @($script:tasks | Where-Object { $_.Erledigt -and ([string]$_.ErledigtAm).StartsWith($today) })

    foreach ($t in $open) {
        $label = $t.Text
        if ($t.Erstellt -and $t.Erstellt -ne $today) {
            try {
                $d = [datetime]::ParseExact($t.Erstellt, 'yyyy-MM-dd', $null)
                $label += "   (seit " + $d.ToString('dd.MM.', $de) + ")"
            } catch { }
        }
        [void]$lb.Items.Add($label, $false)
        [void]$script:visible.Add($t)
    }
    foreach ($t in $done) {
        $time = ''
        if (([string]$t.ErledigtAm).Length -ge 16) { $time = ([string]$t.ErledigtAm).Substring(11, 5) }
        [void]$lb.Items.Add("$($t.Text)   " + [char]0x2713 + " $time", $true)
        [void]$script:visible.Add($t)
    }
    $lb.EndUpdate()
    $script:loading = $false

    $script:header.Text = (Get-Date).ToString('dddd, d. MMMM', $de)
    $nOpen = $open.Count; $nDone = $done.Count
    if ($nOpen -eq 0 -and $nDone -gt 0) {
        $script:status.Text = "Alles erledigt! ($nDone heute geschafft)"
    } else {
        $script:status.Text = "$nOpen offen  ·  $nDone heute erledigt"
    }
    Update-Icons $nOpen
}

function Queue-Refresh { $script:refreshTimer.Stop(); $script:refreshTimer.Start() }

# ---- Aktionen ------------------------------------------------------------
function Add-Task {
    $text = $script:input.Text.Trim()
    if (-not $text) { return }
    [void]$script:tasks.Add([pscustomobject]@{
        Text = $text; Erstellt = (Today); Erledigt = $false; ErledigtAm = $null
    })
    Save-Tasks
    $script:input.Clear()
    Refresh-List
    $script:input.Focus() | Out-Null
}

function Get-SelectedTask {
    $i = $script:list.SelectedIndex
    if ($i -lt 0 -or $i -ge $script:visible.Count) { return $null }
    return $script:visible[$i]
}

function Remove-SelectedTask {
    $t = Get-SelectedTask
    if (-not $t) { return }
    # nach Referenz entfernen (PSCustomObject.Equals ist hier unzuverlaessig)
    for ($i = 0; $i -lt $script:tasks.Count; $i++) {
        if ([object]::ReferenceEquals($script:tasks[$i], $t)) { $script:tasks.RemoveAt($i); break }
    }
    Save-Tasks
    Refresh-List
}

function Edit-SelectedTask {
    $t = Get-SelectedTask
    if (-not $t) { return }
    $new = [Microsoft.VisualBasic.Interaction]::InputBox('Aufgabe ändern:', 'TagesAufgaben', $t.Text)
    if ($new -and $new.Trim()) {
        $t.Text = $new.Trim()
        Save-Tasks
        Refresh-List
    }
}

function Show-History {
    $lines = New-Object System.Collections.Generic.List[string]
    $groups = $script:tasks |
        Where-Object { $_.Erledigt -and $_.ErledigtAm } |
        Group-Object { ([string]$_.ErledigtAm).Substring(0, 10) } |
        Sort-Object Name -Descending
    foreach ($grp in $groups) {
        $d = [datetime]::ParseExact($grp.Name, 'yyyy-MM-dd', $null)
        $lines.Add($d.ToString('dddd, d. MMMM yyyy', $de) + "   ($($grp.Count) erledigt)")
        foreach ($t in ($grp.Group | Sort-Object ErledigtAm)) {
            $time = ''
            if (([string]$t.ErledigtAm).Length -ge 16) { $time = ([string]$t.ErledigtAm).Substring(11, 5) }
            $lines.Add("    " + [char]0x2713 + " $time   $($t.Text)")
        }
        $lines.Add('')
    }
    if ($lines.Count -eq 0) { $lines.Add('Noch nichts erledigt.') }

    $hf = New-Object System.Windows.Forms.Form
    $hf.Text = 'Verlauf – erledigte Aufgaben'
    $hf.Size = New-Object System.Drawing.Size(460, 520)
    $hf.StartPosition = 'CenterScreen'
    $hf.TopMost = $script:form.TopMost
    $hf.Icon = $script:form.Icon
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.ScrollBars = 'Vertical'
    $tb.Dock = 'Fill'; $tb.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $tb.BackColor = [System.Drawing.Color]::White
    $tb.Text = [string]::Join("`r`n", $lines)
    $hf.Controls.Add($tb)
    $hf.Add_Shown({ $tb.SelectionLength = 0 })
    [void]$hf.ShowDialog($script:form)
    $hf.Dispose()
}

function Show-Window {
    $f = $script:form
    $f.Show()
    if ($f.WindowState -eq 'Minimized') { $f.WindowState = 'Normal' }
    $f.Activate()
    $script:input.Focus() | Out-Null
}

function Toggle-Window {
    $f = $script:form
    if ($f.Visible -and $f.WindowState -ne 'Minimized' -and $f.ContainsFocus) { $f.Hide() }
    else { Show-Window }
}

function Set-TopMost([bool]$on) {
    $script:form.TopMost = $on
    $script:chkTop.Checked = $on
    $script:menuTop.Checked = $on
    $script:settings.ImmerVorne = $on
    Save-Settings
}

function Exit-App {
    $script:exiting = $true
    $script:tray.Visible = $false
    $script:form.Close()
}

# ---- Fenster -------------------------------------------------------------
$font = New-Object System.Drawing.Font('Segoe UI', 10)

$form = New-Object System.Windows.Forms.Form
$script:form = $form
$form.Text = 'TagesAufgaben'
$form.Size = New-Object System.Drawing.Size(360, 480)
$form.MinimumSize = New-Object System.Drawing.Size(280, 300)
$form.StartPosition = 'Manual'
$form.Font = $font
$form.BackColor = [System.Drawing.Color]::White
$form.KeyPreview = $true
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$form.Location = New-Object System.Drawing.Point(($wa.Right - $form.Width - 12), ($wa.Bottom - $form.Height - 12))

# Liste (Fill) zuerst hinzufuegen, dann Ober-/Unterteile
$list = New-Object System.Windows.Forms.CheckedListBox
$script:list = $list
$list.Dock = 'Fill'
$list.CheckOnClick = $true
$list.BorderStyle = 'None'
$list.IntegralHeight = $false
$list.Font = New-Object System.Drawing.Font('Segoe UI', 11)
$form.Controls.Add($list)

$bottom = New-Object System.Windows.Forms.Panel
$bottom.Dock = 'Bottom'; $bottom.Height = 70
$bottom.Padding = New-Object System.Windows.Forms.Padding(8, 2, 8, 4)
$bottom.BackColor = [System.Drawing.Color]::FromArgb(245, 245, 245)
$form.Controls.Add($bottom)

$flow = New-Object System.Windows.Forms.FlowLayoutPanel
$flow.Dock = 'Fill'; $flow.WrapContents = $false
$bottom.Controls.Add($flow)

$status = New-Object System.Windows.Forms.Label
$script:status = $status
$status.Dock = 'Top'; $status.Height = 26
$status.TextAlign = 'MiddleLeft'
$status.ForeColor = [System.Drawing.Color]::FromArgb(90, 90, 90)
$bottom.Controls.Add($status)

$btnDel = New-Object System.Windows.Forms.Button
$btnDel.Text = 'Löschen'; $btnDel.AutoSize = $true
$btnDel.Add_Click({ Remove-SelectedTask })
$flow.Controls.Add($btnDel)

$btnHist = New-Object System.Windows.Forms.Button
$btnHist.Text = 'Verlauf'; $btnHist.AutoSize = $true
$btnHist.Add_Click({ Show-History })
$flow.Controls.Add($btnHist)

$chkTop = New-Object System.Windows.Forms.CheckBox
$script:chkTop = $chkTop
$chkTop.Text = 'Immer vorne'; $chkTop.AutoSize = $true
$chkTop.Margin = New-Object System.Windows.Forms.Padding(8, 7, 0, 0)
$flow.Controls.Add($chkTop)

$inputPanel = New-Object System.Windows.Forms.Panel
$inputPanel.Dock = 'Top'; $inputPanel.Height = 40
$inputPanel.Padding = New-Object System.Windows.Forms.Padding(8, 6, 8, 6)
$form.Controls.Add($inputPanel)

$input = New-Object System.Windows.Forms.TextBox
$script:input = $input
$input.Dock = 'Fill'
$input.Font = New-Object System.Drawing.Font('Segoe UI', 11)
$inputPanel.Controls.Add($input)

$btnAdd = New-Object System.Windows.Forms.Button
$btnAdd.Text = '+ Neu'; $btnAdd.Dock = 'Right'; $btnAdd.Width = 70
$btnAdd.Add_Click({ Add-Task })
$inputPanel.Controls.Add($btnAdd)
$form.AcceptButton = $btnAdd

$header = New-Object System.Windows.Forms.Label
$script:header = $header
$header.Dock = 'Top'; $header.Height = 44
$header.Padding = New-Object System.Windows.Forms.Padding(10, 0, 0, 0)
$header.TextAlign = 'MiddleLeft'
$header.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 14)
$header.ForeColor = [System.Drawing.Color]::White
$header.BackColor = [System.Drawing.Color]::FromArgb(0, 120, 212)
$form.Controls.Add($header)

# Rechtsklick-Menue der Liste
$listMenu = New-Object System.Windows.Forms.ContextMenuStrip
[void]$listMenu.Items.Add('Bearbeiten', $null, { Edit-SelectedTask })
[void]$listMenu.Items.Add('Löschen', $null, { Remove-SelectedTask })
$list.ContextMenuStrip = $listMenu
$list.Add_MouseDown({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Right) {
        $i = $script:list.IndexFromPoint($e.Location)
        if ($i -ge 0) { $script:list.SelectedIndex = $i }
    }
})
$listMenu.Add_Opening({ param($s, $e) if ($script:list.SelectedIndex -lt 0) { $e.Cancel = $true } })

# Abhaken
$list.Add_ItemCheck({
    param($s, $e)
    if ($script:loading) { return }
    if ($e.Index -lt 0 -or $e.Index -ge $script:visible.Count) { return }
    $t = $script:visible[$e.Index]
    if ($e.NewValue -eq [System.Windows.Forms.CheckState]::Checked) {
        $t.Erledigt = $true
        $t.ErledigtAm = (Get-Date).ToString('yyyy-MM-dd HH:mm')
    } else {
        $t.Erledigt = $false
        $t.ErledigtAm = $null
    }
    Save-Tasks
    Queue-Refresh   # Liste darf hier nicht direkt veraendert werden
})

# Tasten
$form.Add_KeyDown({
    param($s, $e)
    if ($e.KeyCode -eq 'Escape') { $script:form.Hide(); $e.Handled = $true }
    elseif ($e.KeyCode -eq 'Delete' -and $script:list.Focused) { Remove-SelectedTask; $e.Handled = $true }
    elseif ($e.KeyCode -eq 'F2' -and $script:list.Focused) { Edit-SelectedTask; $e.Handled = $true }
})

# ---- Infobereich (Tray) -------------------------------------------------
$tray = New-Object System.Windows.Forms.NotifyIcon
$script:tray = $tray
$trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
[void]$trayMenu.Items.Add('Öffnen', $null, { Show-Window })
$menuTop = New-Object System.Windows.Forms.ToolStripMenuItem('Immer vorne')
$script:menuTop = $menuTop
$menuTop.Add_Click({ Set-TopMost (-not $script:form.TopMost) })
[void]$trayMenu.Items.Add($menuTop)
[void]$trayMenu.Items.Add('Verlauf', $null, { Show-History })
[void]$trayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$trayMenu.Items.Add('Beenden', $null, { Exit-App })
$tray.ContextMenuStrip = $trayMenu
$tray.Add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Toggle-Window }
})

$chkTop.Add_CheckedChanged({ if ($script:form.TopMost -ne $script:chkTop.Checked) { Set-TopMost $script:chkTop.Checked } })

# ---- Timer ---------------------------------------------------------------
$refreshTimer = New-Object System.Windows.Forms.Timer
$script:refreshTimer = $refreshTimer
$refreshTimer.Interval = 20
$refreshTimer.Add_Tick({ $script:refreshTimer.Stop(); Refresh-List })

# Neuer Tag -> Liste aktualisieren (gestern Erledigtes verschwindet, Offenes bleibt)
$dayTimer = New-Object System.Windows.Forms.Timer
$dayTimer.Interval = 30000
$dayTimer.Add_Tick({
    $d = Today
    if ($d -ne $script:lastDay) {
        $script:lastDay = $d
        Refresh-List
        Show-Window
    }
})
$dayTimer.Start()

# ---- Fenster schliessen = nur verstecken ---------------------------------
$form.Add_FormClosing({
    param($s, $e)
    if (-not $script:exiting -and $e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) {
        $e.Cancel = $true
        $script:form.Hide()
        if (-not $script:hintShown) {
            $script:hintShown = $true
            $script:tray.ShowBalloonTip(3000, 'TagesAufgaben läuft weiter',
                'Klicke unten rechts auf das Symbol, um die Liste wieder zu öffnen. Beenden per Rechtsklick.',
                [System.Windows.Forms.ToolTipIcon]::Info)
        }
    }
})

$form.Add_Shown({
    # Platzhaltertext im Eingabefeld
    [void][TA.Native]::SendMessage($script:input.Handle, 0x1501, [IntPtr]1, 'Neue Aufgabe eingeben + Enter')
    $script:input.Focus() | Out-Null
})

# ---- Start ---------------------------------------------------------------
$form.TopMost = [bool]$script:settings.ImmerVorne
$chkTop.Checked = $form.TopMost
$menuTop.Checked = $form.TopMost
Refresh-List
$tray.Visible = $true

try {
    [System.Windows.Forms.Application]::Run($form)
} finally {
    $tray.Visible = $false
    $tray.Dispose()
    if ($script:iconHandle -ne [IntPtr]::Zero) { [void][TA.Native]::DestroyIcon($script:iconHandle) }
    $script:mutex.ReleaseMutex()
}
