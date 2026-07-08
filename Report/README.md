# Louisa Wi-Fi 一鍵連線

零依賴的 Windows Wi-Fi 快速連線工具。雙擊桌面捷徑 → 跳出視窗 → 雙擊門市即連線。
不需安裝任何東西、不下載模型、不開 Web Server。只用 Windows 內建的 .NET WinForms + `netsh`。

## 目錄結構

```text
C:\Jim_Data\code\config\wifi\
├─ LouisaWifi.ps1     ← 主程式(視窗介面)
├─ networks.csv       ← 唯一資料來源(店名,SSID,密碼,加密)
└─ Report\
   └─ README.md       ← 本說明
```

桌面只有一個捷徑 `Louisa Wi-Fi.lnk`,直接呼叫:

```text
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "...\LouisaWifi.ps1"
```

不經過 .bat、不閃黑色終端機視窗。只有這一份程式,不會有第二個連線入口。

## 介面與操作

```text
┌──────── Louisa Wi-Fi 一鍵連線 ────────┐
│ 雙擊門市即連線(或選取後按「連線」):  │
│ ┌──────────────────────────────────┐  │
│ │ 台北車站店   (LouisaCoffee)      │  │  ← 雙擊這行就直接連
│ │ 光華店       (LouisaCoffee)      │  │
│ │ 木柵直營店   (LouisaCoffee)      │  │
│ └──────────────────────────────────┘  │
│  [ 連線 ]  [ 編輯清單 ]  [ 重新整理 ] │
└────────────────────────────────────────┘
```

- **連線**:雙擊門市,或選取後按「連線」。
- **編輯清單**:直接開 `networks.csv`,新增 / 改店名 / 改密碼 / 刪除都在這一份檔案改,存檔即可。
- **重新整理**:編輯存檔後按一下,清單立即更新。

## 使用流程

```text
① 執行     雙擊桌面「Louisa Wi-Fi」→ 跳視窗,自動讀 networks.csv 列出門市
② 連線     雙擊要連的門市 → 忘記舊 profile → 自動挑現場在廣播的候選 SSID → 帶密碼連上
③ 修正     按「編輯清單」→ 直接改 CSV(新增/改名/改密碼/刪除)→ 存檔 → 按「重新整理」
④ 下次     再執行直接讀同一份 CSV,選了就連,不用重設
```

## 候選 SSID(不寫死)

不只認 `LouisaCoffee`。連線時掃描現場正在廣播的名稱,依序比對後挑第一個連上:

```text
LouisaCoffee(主力)→ LOUISA Coffee → Louisa Coffee → louisa coffee → Louisa
```

要增減:改 `LouisaWifi.ps1` 最上方的 `$CandidateSSIDs`。

## 資料儲存

`networks.csv`,UTF-8,欄位 `店名,SSID,密碼,加密`。純文字、逗號分隔,腳本 / Excel / 記事本都能讀寫。
密碼為明碼,放本機即可,勿上傳雲端或公開 repo。

## 後續維護

- 換密碼 / 加店:用視窗「編輯清單」,或直接改 CSV。
- 搬機器:複製整個 `wifi\` 資料夾,重建一次桌面捷徑指向 `LouisaWifi.ps1` 即可。
- 加密支援 `WPA2PSK`(AES)、`WPAPSK`(TKIP)、`open`(無密碼)。
- `.ps1` 存成 UTF-8 with BOM,Windows PowerShell 5.1 才能正確讀中文。
```
