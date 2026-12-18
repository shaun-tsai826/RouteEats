# 在 M4 Mac mini 上安裝與使用 RouteEats

這份教學適用於 Apple Silicon（M1–M4）的 Mac，Intel Mac 的步驟也完全相同。
RouteEats 發布的是 **universal** 版本，同一個 App 檔同時包含 Apple Silicon 與 Intel 的程式碼，不需要另外下載 M 系列版本。

## 需求

| 項目 | 需求 |
| --- | --- |
| macOS | 14 Sonoma 以上 |
| 晶片 | Apple Silicon（M1–M4）或 Intel |
| 網路 | 需要（地圖、路線、匯入分享清單、補座標都會連線） |
| Xcode | 不需要（只有自己從原始碼建置才需要 Command Line Tools） |

---

## 一、下載與安裝

> GitHub repo 裡放的是原始碼，**打包好的 App 在 Releases 頁面**。

1. 打開 <https://github.com/shaun-tsai826/RouteEats/releases/latest>。
2. 在 **Assets** 下載 `RouteEats-<版本>-universal.zip`。
3. 在「下載項目」雙擊 zip 解壓縮，得到 `RouteEats.app`。
4. 把 `RouteEats.app` 拖進「應用程式」資料夾。

### 第一次開啟：解除 macOS 的隔離標記

RouteEats 是個人專案，沒有經過 Apple 公證（notarization）。從網路下載的 App 會被加上隔離標記，直接開啟時 macOS 會顯示「無法打開」或「已損毀」。用下面任一種方式解除：

**方法 A：終端機（推薦，一行搞定）**

打開「終端機」，貼上：

```bash
xattr -dr com.apple.quarantine /Applications/RouteEats.app
```

之後就能像一般 App 一樣從 Launchpad 或「應用程式」開啟。

**方法 B：系統設定**

1. 先雙擊 RouteEats 一次，看到警告後按「完成」。
2. 打開「系統設定 › 隱私權與安全性」，捲到最下方。
3. 在 RouteEats 那一列按「強制打開」（或「仍要打開」），輸入密碼確認。

> 每次下載新版本後都要重新做一次。

### 確認是原生 Apple Silicon 執行

在「應用程式」對 RouteEats 按右鍵 ›「取得資訊」，「種類」顯示「應用程式（通用）」就代表是 universal 版本，在 M4 上會以原生 Apple Silicon 執行，不經過 Rosetta。

---

## 二、把舊電腦的資料搬到 M4

地圖、店家、筆記、評分與探險紀錄都存在本機，不會自動同步。搬移方式：

1. **舊電腦**：RouteEats ›「設定」›「備份」›「匯出完整備份…」，存成 `RouteEats-完整備份.json`。
2. 用 AirDrop、隨身碟或雲端硬碟把這個 JSON 傳到 M4。
3. **M4**：RouteEats ›「設定」›「備份」›「從備份還原…」，選這個 JSON。

還原會取代 M4 上目前的所有資料；還原前 App 會先自動備份一份，路徑會顯示在畫面上。

> 「外觀」（白天／夜間／跟隨系統）是每台 Mac 各自的偏好，不會跟著備份檔走，到 M4 上再設定一次即可。

如果是全新開始，也可以直接到「我的地圖 › 地圖與匯入」重新匯入 Google Takeout 的 CSV 或分享清單連結。

---

## 三、第一次設定

1. **設定住家**：「設定 › 住家」搜尋地址 ›「設為住家」。每週探險以住家為中心推薦，規劃路線時也能一鍵帶入。
2. **外觀**：「設定 › 外觀」選「跟隨系統」「白天」或「夜間」。
3. **定位權限**：第一次按「目前位置」時 macOS 會詢問是否允許，按「允許」。之後若要更改：「系統設定 › 隱私權與安全性 › 定位服務 › RouteEats」。

---

## 四、日常操作

| 分頁 | 做什麼 |
| --- | --- |
| 順路吃 | 輸入起點、終點與交通方式（開車／機車／自行車／步行），按「找沿途的店」。中間時間軸依路線順序列出沿途的收藏店與要多繞的時間，最多加 3 家到行程，再按「用 Google 地圖導航」。 |
| 附近聚落 | 選出發點與搜尋範圍，列出步行可達的美食聚落；點一個聚落挑 1–4 家，排出順序後導航。 |
| 本週探險 | 每週從住家附近推薦一個聚落，可以接受並排日期、換一個或這週不去，去完回報評分。 |
| 我的地圖 | 「收藏清單」瀏覽與編輯所有店；「地圖與匯入」管理每張地圖是推薦或避雷、匯入 Takeout 或分享清單、補座標；「歇業檢查」可自動掃描並列出疑似歇業的店讓你確認，也能逐店查看。 |
| 設定 | 外觀、住家、聚落條件、每週探險、備份與還原。 |

**避雷清單**：標成「避雷」的地圖，裡面的店在所有規劃都會被排除；同一家店同時在推薦與避雷清單時，以避雷為準。

---

## 五、更新到新版本

1. 到 Releases 下載新版 zip 並解壓縮。
2. 先結束 RouteEats（⌘Q），把新的 `RouteEats.app` 拖進「應用程式」並選「取代」。
3. 再執行一次 `xattr -dr com.apple.quarantine /Applications/RouteEats.app`。

資料存在 App 外面（見下方），更新 App 不會影響資料。保險起見，更新前可以先「匯出完整備份」。

---

## 六、（選用）在 M4 上從原始碼自己建置

只有想改程式或自己打包時才需要。

```bash
# 1. 安裝 Command Line Tools（已安裝會提示已存在）
xcode-select --install

# 2. 下載原始碼
git clone https://github.com/shaun-tsai826/RouteEats.git
cd RouteEats

# 3. 跑測試並打包（產生 x86_64 + arm64 的 universal App）
swift test
./scripts/build-app.sh

# 4. 安裝
cp -R dist/RouteEats.app /Applications/
```

自己建置的 App 沒有隔離標記，不需要執行 `xattr`。之後更新原始碼：

```bash
cd RouteEats
git pull
./scripts/build-app.sh
cp -R dist/RouteEats.app /Applications/
```

---

## 七、資料存放位置

| 內容 | 位置 |
| --- | --- |
| 地圖、店家、筆記、探險紀錄 | `~/Library/Application Support/RouteEats/data.json` |
| 還原／清空前的自動備份 | `~/Library/Application Support/RouteEats/Backups/` |
| 外觀等偏好設定 | `defaults` 網域 `local.rstsai.RouteEats` |

「設定 › 備份 › 資料存放位置」可以直接在 Finder 打開這個資料夾。

---

## 八、常見問題

| 狀況 | 解法 |
| --- | --- |
| 「RouteEats 已損毀，無法打開」或「無法驗證開發者」 | 執行第一節的 `xattr` 指令，或用「系統設定 › 隱私權與安全性 › 強制打開」。 |
| 按「目前位置」沒反應或顯示未授權 | 「系統設定 › 隱私權與安全性 › 定位服務」開啟 RouteEats。 |
| 地圖一片空白 | 確認網路連線；或在地圖上按一次縮放按鈕讓它重新繪製。 |
| 匯入分享清單失敗 | 確認清單是公開分享的連結；在 Google 地圖清單頁按「分享」複製連結再貼上。 |
| 很多店缺座標 | 「我的地圖 › 地圖與匯入 › 補齊座標」按「開始補座標」，每家約 10 秒，可以中途停止。 |
| 想完全移除 | 刪除 `/Applications/RouteEats.app` 與 `~/Library/Application Support/RouteEats/`，再執行 `defaults delete local.rstsai.RouteEats`。 |
