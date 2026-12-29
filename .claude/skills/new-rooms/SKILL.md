---
name: new-rooms
description: 批次新增房間模板或新樓層到 data/。使用者要求設計、增加房間或樓層時使用。
context: fork
agent: data-author
background: false
argument-hint: "[樓層 id] [數量] [主題]"
---

需求：$ARGUMENTS

1. 讀 `data/registry.json` 與該樓層的 level 檔（格式規範會自動載入）。既有房間只用 grep 取出 `id` 避免重複。
2. 一次最多 10 個。每個房間必須在「空間體驗」上不同（比例、視線、動線、節奏），不可只換名稱或顏色。
3. 組合建議：約 60% 普通過渡空間、30% 有記憶點、10% `landmark`。異樣感來自「日常的東西放錯位置」，不靠血腥或怪物。
4. 優先使用既有 `layout` 加不同 `params`；不夠時在回報中提出，不要自行新增。
5. 每筆一行，直接寫入 `data/rooms/<level>.json`，執行檢查直到通過。
6. 新樓層：先在 `docs/maps.md` 加一列與連結，再建立 level 與 rooms（含 `filler`、`passage`）兩個檔案，並讓至少一個既有世界通往它。

回報只列 `id` 與一句空間特色，不要貼 JSON。
