---
name: next
description: 執行 roadmap 的任務。使用者說「執行 M1-B」「繼續」「下一步」時使用。
argument-hint: "[任務編號，可省略]"
---

任務：$ARGUMENTS

1. 沒有指定任務時，讀 `docs/STATUS.md` 並用 `git log --oneline -20` 找出下一個依賴已滿足的任務。
2. 用 grep 只取 `docs/roadmap.md` 中該任務那一列，以及 `docs/interfaces.md` 的「共通」與相關列。設計細節需要時才讀 `docs/design.md`、`docs/maps.md`。
3. 只改「範圍」內的檔案與自己的測試。依賴的模組還沒合併時用替身，不要自己實作它。
4. 補上測試，執行檢查直到通過。有畫面的任務，在自己的範圍內放一個 `demo.tscn`，供單獨查看。
5. 執行 `git diff --name-only origin/main`，確認沒有超出範圍的檔案。
6. 只有標示 ★ 的任務：使用 `reviewer` subagent 檢核，只告訴它任務編號。退回就修正後再檢核一次；第二次仍退回就停下來回報。
7. 推送分支並建立 PR，標題 `M1-B: 簡述`。內文 5 行內：檢核結果、做了什麼、要親自確認什麼。
8. 整合任務（-X）另外更新 `docs/STATUS.md`，並把 roadmap 中已完成階段的表格縮成一行。
