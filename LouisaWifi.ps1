<#
  Louisa Wi-Fi 一鍵連線(原生視窗 / 零依賴)
  主視窗:選門市 -> 按「連線」(唯一連線入口)
  編輯:  按「編輯清單」開表格視窗,直接在格子裡新增/改名/改密碼/刪除 -> 儲存
  依賴:Windows 內建 .NET WinForms + netsh。免安裝、免服務、免下載。
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# ---- 單一實例:只認「真的開著視窗」的本程式,避免殭屍進程卡住(改用視窗判斷,不用 Mutex)----
$WinTitle = 'Louisa Wi-Fi 一鍵連線'
$existing = @(Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.Id -ne $PID -and $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -eq $WinTitle })
if ($existing.Count -gt 0) {
    $sig = '[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int n);'
    $w = Add-Type -MemberDefinition $sig -Name Win -Namespace Native -PassThru
    [void]$w::ShowWindow($existing[0].MainWindowHandle, 9)   # SW_RESTORE
    [void]$w::SetForegroundWindow($existing[0].MainWindowHandle)
    return
}

# ---- 路徑(專案自包:script 與 networks.csv 同資料夾)----
$csv = Join-Path $PSScriptRoot 'networks.csv'
if (-not (Test-Path $csv)) {
    "店名,SSID,密碼,加密`r`n門市範例,LouisaCoffee,請填密碼,WPA2PSK" | Out-File -FilePath $csv -Encoding utf8
}

# ---- 候選 SSID:不寫死只認 LouisaCoffee,主力預設第一個 ----
$CandidateSSIDs = @('LouisaCoffee', 'LOUISA Coffee', 'Louisa Coffee', 'louisa coffee', 'Louisa')

function Get-NearbySSIDs {
    $out = netsh wlan show networks 2>$null
    $names = foreach ($line in $out) { if ($line -match 'SSID\s+\d+\s*:\s*(.+?)\s*$') { $matches[1] } }
    @($names | Where-Object { $_ } | Sort-Object -Unique)
}

function Resolve-SSID($net) {
    $nearby = Get-NearbySSIDs
    if ($net.SSID -and ($nearby -contains $net.SSID)) { return $net.SSID }
    foreach ($c in $CandidateSSIDs) { if ($nearby -contains $c) { return $c } }
    if ($net.SSID) { return $net.SSID }
    return $CandidateSSIDs[0]
}

function Load-Networks {
    if (-not (Test-Path $csv)) { return @() }
    @(Import-Csv -Path $csv -Encoding UTF8 | Where-Object { $_.店名 -and $_.SSID })
}

function Connect-Network($net) {
    $ssid = Resolve-SSID $net
    $pass = $net.密碼
    $auth = if ($net.加密) { $net.加密 } else { 'WPA2PSK' }

    netsh wlan delete profile name="$ssid" 2>$null | Out-Null
    if ($auth -eq 'open' -or [string]::IsNullOrWhiteSpace($pass)) {
        $sec = "<security><authEncryption><authentication>open</authentication><encryption>none</encryption><useOneX>false</useOneX></authEncryption></security>"
    } else {
        $enc = if ($auth -eq 'WPAPSK') { 'TKIP' } else { 'AES' }
        $sec = "<security><authEncryption><authentication>$auth</authentication><encryption>$enc</encryption><useOneX>false</useOneX></authEncryption><sharedKey><keyType>passPhrase</keyType><protected>false</protected><keyMaterial>$pass</keyMaterial></sharedKey></security>"
    }
    $xml = "<?xml version=""1.0""?><WLANProfile xmlns=""http://www.microsoft.com/networking/WLAN/profile/v1""><name>$ssid</name><SSIDConfig><SSID><name>$ssid</name></SSID></SSIDConfig><connectionType>ESS</connectionType><connectionMode>manual</connectionMode><MSM>$sec</MSM></WLANProfile>"
    $tmp = Join-Path $env:TEMP ("louisa_" + [guid]::NewGuid().ToString('N') + ".xml")
    $xml | Out-File -FilePath $tmp -Encoding utf8
    netsh wlan add profile filename="$tmp" user=current | Out-Null
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    netsh wlan connect name="$ssid" | Out-Null
    return $ssid
}

# ---- 編輯視窗:表格直接改,存回 CSV ----
function Show-Editor {
    $rows = @(Import-Csv -Path $csv -Encoding UTF8)

    $f = New-Object System.Windows.Forms.Form
    $f.Text = "編輯門市清單"; $f.Size = New-Object System.Drawing.Size(580, 430)
    $f.StartPosition = "CenterParent"; $f.FormBorderStyle = "FixedDialog"
    $f.MaximizeBox = $false; $f.MinimizeBox = $false

    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = "直接在格子裡改。最後一列空白列可新增;點列頭選整列按 Delete 可刪除。"
    $hint.Location = '12,10'; $hint.Size = '545,20'; $f.Controls.Add($hint)

    $grid = New-Object System.Windows.Forms.DataGridView
    $grid.Location = '12,35'; $grid.Size = '545,300'
    $grid.AllowUserToAddRows = $true; $grid.AllowUserToDeleteRows = $true
    $grid.RowHeadersWidth = 28; $grid.AutoSizeColumnsMode = 'Fill'
    $grid.EditMode = 'EditOnEnter'                              # 點一下就能選/打
    $grid.Add_DataError({ param($s, $e) $e.ThrowException = $false })  # 容錯,不跳紅框
    # 新列預設值:SSID = 主力候選、加密 = WPA2PSK(省去每次手選)
    $grid.Add_DefaultValuesNeeded({ param($s, $e)
        $e.Row.Cells['SSID'].Value = $CandidateSSIDs[0]
        $e.Row.Cells['加密'].Value = 'WPA2PSK'
    })

    # 店名、密碼:文字欄;SSID、加密:下拉選單(避免大小寫打錯)
    $cName = New-Object System.Windows.Forms.DataGridViewTextBoxColumn; $cName.Name = '店名'; $cName.HeaderText = '店名'
    $cSsid = New-Object System.Windows.Forms.DataGridViewComboBoxColumn; $cSsid.Name = 'SSID'; $cSsid.HeaderText = 'SSID'; $cSsid.FlatStyle = 'Flat'
    foreach ($s in $CandidateSSIDs) { [void]$cSsid.Items.Add($s) }
    $cPass = New-Object System.Windows.Forms.DataGridViewTextBoxColumn; $cPass.Name = '密碼'; $cPass.HeaderText = '密碼'
    $cAuth = New-Object System.Windows.Forms.DataGridViewComboBoxColumn; $cAuth.Name = '加密'; $cAuth.HeaderText = '加密'; $cAuth.FlatStyle = 'Flat'
    foreach ($a in @('WPA2PSK', 'WPAPSK', 'open')) { [void]$cAuth.Items.Add($a) }
    [void]$grid.Columns.Add($cName); [void]$grid.Columns.Add($cSsid)
    [void]$grid.Columns.Add($cPass); [void]$grid.Columns.Add($cAuth)

    foreach ($r in $rows) {
        $ssid = $r.SSID
        if ($ssid -and -not $cSsid.Items.Contains($ssid)) { [void]$cSsid.Items.Add($ssid) }   # 保留既有非候選值
        $auth = if ($r.加密) { $r.加密 } else { 'WPA2PSK' }
        if (-not $cAuth.Items.Contains($auth)) { [void]$cAuth.Items.Add($auth) }
        [void]$grid.Rows.Add($r.店名, $ssid, $r.密碼, $auth)
    }
    $f.Controls.Add($grid)

    $save = New-Object System.Windows.Forms.Button
    $save.Text = "儲存"; $save.Location = '330,350'; $save.Size = '105,32'
    $save.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = "取消"; $cancel.Location = '450,350'; $cancel.Size = '105,32'
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $f.Controls.AddRange(@($save, $cancel)); $f.AcceptButton = $save; $f.CancelButton = $cancel

    if ($f.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $false }

    $out = foreach ($row in $grid.Rows) {
        if ($row.IsNewRow) { continue }
        $name = [string]$row.Cells[0].Value
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        [pscustomobject]@{
            店名 = $name.Trim()
            SSID = ([string]$row.Cells[1].Value).Trim()
            密碼 = [string]$row.Cells[2].Value
            加密 = if ($row.Cells[3].Value) { ([string]$row.Cells[3].Value).Trim() } else { 'WPA2PSK' }
        }
    }
    $out | Select-Object 店名, SSID, 密碼, 加密 | Export-Csv -Path $csv -Encoding UTF8 -NoTypeInformation
    return $true
}

# ---- 主視窗 ----
$script:nets = Load-Networks

$form = New-Object System.Windows.Forms.Form
$form.Text = "Louisa Wi-Fi 一鍵連線"; $form.Size = New-Object System.Drawing.Size(420, 340)
$form.StartPosition = "CenterScreen"; $form.FormBorderStyle = "FixedSingle"; $form.MaximizeBox = $false
# 啟動時確保視窗跳到最上層並搶到焦點(避免只在工作列閃、沒浮出畫面)
$form.Add_Shown({
    $form.WindowState = 'Normal'
    $form.Activate()
    $form.BringToFront()
    $form.TopMost = $true
    $form.TopMost = $false   # 瞬間置頂後取消,保證浮出又不會一直卡最上層
    $form.Focus()
})

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "選擇門市,按「連線」:"; $lbl.Location = '15,15'; $lbl.Size = '385,20'; $form.Controls.Add($lbl)

$list = New-Object System.Windows.Forms.ListBox
$list.Location = '15,40'; $list.Size = '375,180'; $list.Font = New-Object System.Drawing.Font("Consolas", 11)
$form.Controls.Add($list)

$status = New-Object System.Windows.Forms.Label
$status.Location = '15,278'; $status.Size = '385,30'; $status.ForeColor = 'Green'; $form.Controls.Add($status)

function Refresh-List {
    $script:nets = Load-Networks
    $list.Items.Clear()
    foreach ($n in $script:nets) { [void]$list.Items.Add(("{0}   ({1})" -f $n.店名, $n.SSID)) }
    if ($list.Items.Count -gt 0) { $list.SelectedIndex = 0 }
}
Refresh-List

$btnConn = New-Object System.Windows.Forms.Button
$btnConn.Text = "連線"; $btnConn.Location = '15,233'; $btnConn.Size = '180,38'
$btnConn.Font = New-Object System.Drawing.Font("Microsoft JhengHei", 11, [System.Drawing.FontStyle]::Bold)
$btnConn.Add_Click({
    if ($list.SelectedIndex -lt 0) { return }
    $n = $script:nets[$list.SelectedIndex]
    $status.ForeColor = 'Blue'; $status.Text = "連線中:$($n.店名) ..."; $form.Refresh()
    try {
        $ssid = Connect-Network $n
        $status.ForeColor = 'Green'; $status.Text = "已送出:$($n.店名) -> $ssid。需登入頁開 captive.apple.com"
    } catch {
        $status.ForeColor = 'Red'; $status.Text = "連線失敗:$($_.Exception.Message)"
    }
})
$form.Controls.Add($btnConn)

$btnEdit = New-Object System.Windows.Forms.Button
$btnEdit.Text = "編輯清單"; $btnEdit.Location = '210,233'; $btnEdit.Size = '180,38'
$btnEdit.Font = New-Object System.Drawing.Font("Microsoft JhengHei", 11, [System.Drawing.FontStyle]::Bold)
$btnEdit.Add_Click({
    if (Show-Editor) { Refresh-List; $status.ForeColor = 'Green'; $status.Text = "清單已更新" }
})
$form.Controls.Add($btnEdit)

[void]$form.ShowDialog()
