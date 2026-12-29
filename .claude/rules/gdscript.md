---
paths:
  - "**/*.gd"
---

# GDScript 規範

- 變數、參數、回傳值都標註型別；Tab 縮排；檔名 snake_case，`class_name` 用 PascalCase。
- 單一腳本以 300 行為上限，超過就依職責拆分。
- 純邏輯（生成、資料、狀態）繼承 `RefCounted`，不依賴場景樹，才能 headless 測試。
- 跨系統溝通用 signal；避免新增 autoload，必要時先說明理由。
- 註解只寫「為什麼」，不重述程式碼。
- 測試放 `tests/test_*.gd`：`extends RefCounted`，方法名 `test_*`，回傳 `String`（空字串＝通過，否則為失敗原因）。
- 修 bug 時先加一個會失敗的測試。
