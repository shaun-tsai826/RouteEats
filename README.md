# RouteEats

從 Google 地圖收藏清單找出「順路」或「附近」可以吃的店。原生 macOS App（SwiftUI + MapKit），Intel 與 Apple Silicon 皆可執行，需要 macOS 14 以上。

**下載與安裝**：到 [Releases](https://github.com/shaun-tsai826/RouteEats/releases/latest) 下載 universal zip。完整步驟（含 M4 Mac mini、資料搬移、自行建置）見 [docs/M4-GUIDE.md](docs/M4-GUIDE.md)。

## 功能
- **地圖與匯入**：每張 Google 地圖（Takeout 的每個 CSV）分開匯入，可標成「推薦」或「避雷」。避雷地圖裡的店在所有規劃中都會被排除。
- **別人的分享清單**：貼上 Google 地圖分享清單連結（含 maps.app.goo.gl 短網址），整張設為推薦或避雷；清單自帶座標，不必補座標。可選擇只匯入看得出是餐飲的店，之後按「重新整理」同步清單作者的更新。
- **補座標**：Takeout 網址不含座標，App 會在背景開啟 Google 地圖頁面取座標（每家約 10 秒）；找不到時可改用 Apple 地圖搜尋（標為待確認）。
- **路線推薦**：起點到終點的路線兩側有哪些收藏店，可以計算繞路時間、挑最多 3 家順路停靠並開 Google 地圖導航。
- **探索聚落**：把附近收藏的店分成步行可達的聚落，挑 1–4 家排出最短順序。
- **每週探險**：每週推薦一個聚落，可以接受、換一個或這週不去，去完回報評分。
- **歇業檢查**：背景自動掃描 Google 頁面，列出疑似歇業的店讓你勾選確認；也可逐店查看。
- **外觀**：白天、夜間或跟隨系統。
- **備份**：匯出／還原完整 JSON；清空與還原前會自動備份。

## 建置
```bash
swift test                 # 核心邏輯測試
./scripts/build-app.sh     # 產生 dist/RouteEats.app（x86_64 + arm64）
```

資料存在 `~/Library/Application Support/RouteEats/data.json`。

## 匯出 Google 地圖清單
到 takeout.google.com →「取消全選」→ 只勾「已儲存」→ 下載。解壓後的 `Takeout/已儲存/` 裡每個 CSV 就是一張地圖，可以整個資料夾一起匯入。
