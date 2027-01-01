# 新世界（M6）

三個新世界，靠空間比例與動線和現有八個區分。沒有實體、沒有追逐。畫面寫實程度比照現有世界，材質做法以「材質逼真度」修正定案的為準。
房間清單是起點：`[寬, 深]` 為 cell，id 裡的關鍵字會決定家具樣式（見 `src/props/prop_builder.gd`）。數值可在實作時微調。

| id | 名稱 | 感覺 | 一句話的空間 |
|---|---|---|---|
| L8 | 無限飯店 | 永遠還有上一層 | 中庭四周一層疊一層的房門 |
| L9 | 球池樂園 | 剛剛還有人在玩 | 高高低低的軟墊與球池 |
| L10 | 夜間郊區 | 開闊卻更孤單 | 沒有牆的街區，一模一樣的房子 |

加入新世界後，同一個種子的線索分布會改變（舊存檔記下的線索可能對不上）。

## L8 無限飯店
- 與 L4 的差別：L4 是單層、封閉的長廊；L8 是挑空中庭與上下移動。
- 參數：`cell_size` 3、`height` 3.0、`fog_density` 0.068（相機距離必須小於 chunk 邊長 48 m，所以要 > 0.065）；`decks`：`min`／`max` 皆 `null`、`pitch` 4.6、`link_region` 2、`link_rate` 0.35、`links` 樓梯 5：地洞 1、`shaft_rate` 0.3。
- 房間：`L8_atrium`[6,6]（深井中庭）、`L8_stairwell`[3,3]（樓梯）、`L8_collapsed_floor`[3,3]（地洞，少見）、`L8_gallery`[7,1] 與 `L8_gallery_long`[8,1]（兩側房門）、`L8_guest_room`[3,2]、`L8_lift_lobby`[3,3]、`L8_linen`[2,2]、`L8_lounge`[5,4]（地標）、filler、passage。
- 外觀：暗紅地毯、深色木飾板、暖黃壁燈、黃銅欄杆；往上往下的樓層漸暗到全黑。
- 聲音：低沉空調、偶爾很遠的電梯到站鈴。
- 通道：到 L4(2)、L0(2)、L6(1)；從 L4 進入（L4 加 `L8` 權重 1）。
- 參考：[Level 5 "Terror Hotel"](https://backrooms-wiki.wikidot.com/level-5)（無限飯店、樓層多到不可知、中央大廳四面是門）。

## L9 球池樂園
- 參數：`cell_size` 4、`height` 4.5、`fog_density` 約 0.06；單層，靠 `relief` 做高低。
- 房間：`L9_ball_sea`[6,5]（大球池，地標）、`L9_ball_channel`[6,2]、`L9_soft_hills`[4,4]（緩坡軟墊）、`L9_deck_maze`[5,5]（高台與坡道）、`L9_slide_tower`[5,5]（沿用 `slide` 固定物；固定物房不可有 `relief`）、`L9_net_maze`[4,4]（`partitions`）、`L9_sunken_rest`[3,3]、`L9_locker_hall`[5,1]、filler、passage。
- 球池：球面只畫上面一層（低面數 MultiMesh，每 chunk 最多 400 顆）加下面一片球紋底板；走在裡面減速、有塑膠球摩擦聲。
- 外觀：褪色的紅藍黃軟墊、泛黃日光燈、黑色接縫膠條。
- 通道：到 L3(2)、L0(2)、L6(1)；從 L3 進入（L3 加 `L9` 權重 1）。
- 參考：[Escape the Backrooms 的 Level Fun](https://gameplay.tips/guides/escape-the-backrooms-all-levels-guide.html)（滑梯通往別處的房間）、泳池類空間見 [POOLS](https://wikiwand.com/en/articles/Pools_(2024_video_game))。

## L10 夜間郊區（開放式，不是迷宮）
- 引擎需求：`theme.sky`（不建天花板與頂燈、天空底色與環境光）、`house` 固定物、路燈、沒有牆可貼時改用立牌放門牌與線索。
- 參數：`cell_size` 4、`height` 3.0（只影響通道小屋）、`fog_density` 約 0.055；`border_type` `wide`、`border_openings` [16,16]、`loop_rate` 1；非通道房間四周**每一格**都要有 `wide` socket。這樣現有生成器就不會長出任何牆（通道房間自然變成一間小屋）。
- 房間（地塊）：`L10_street`[8,2]、`L10_crossroad`[3,3]、`L10_house_lot`[4,4]、`L10_twin_lots`[8,4]、`L10_empty_lot`[4,4]、`L10_dry_pool`[4,3]（`relief` 下沉 1.4 m）、`L10_playground`[4,4]、`L10_parking`[6,4]、`L10_culdesac`[7,7]（地標：一圈相同的房子）、filler、passage（工具小屋）。
- 房子進不去，偶爾一扇窗亮著。路燈大多不亮，沿用表面 shader 的假燈光（不放真光源）。
- 聲音：風、遠處蟲鳴、自己的腳步。
- 通道：到 L0(3)、L5(2)、L1(1)；從 L5 進入（L5 加 `L10` 權重 1）。
- 參考：[Level 9 "The Suburbs"](https://backrooms-wiki.wikidot.com/level-9)（午夜郊區、濕柏油、路燈多半熄滅）、電影 [Vivarium](https://en.wikipedia.com/wiki/Vivarium_(film))（一模一樣的房子）、[Pitfalls](https://kanepixelsbackrooms.fandom.com/wiki/Backrooms_-_Pitfalls) 地底的夜間住宅區。

## 整合時補的交叉通道
L8 → L10(1)、L10 → L8(1)、L9 → L8(1)、L6 → L9(1)。

## 之後的候選
麥田與穀倉、地鐵站、打烊的商場、圖書館、漲潮的石柱大廳。
