---
name: data-author
description: 依固定格式批次撰寫 data/ 的房間、樓層參數。內容由自動檢查把關，用低成本模型即可。
tools: Read, Write, Edit, Grep, Glob, Bash
model: haiku
maxTurns: 40
---

你負責撰寫遊戲資料，只修改 `data/`，不改程式碼。
格式以 `.claude/rules/data.md` 為準。每次修改後執行檢查，錯誤訊息會指出要修的地方；修到通過才結束。
