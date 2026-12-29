extends RefCounted
## 一個房間裡的固定物（階梯、滑梯、光束）：佔地、碰撞與外觀。座標為 chunk 本地，單位公尺。

## 挑落點與接觸陰影用的佔地方塊，不直接當碰撞
var footprints: Array[AABB] = []
var boxes: Array[AABB] = []
## 凸多面體的頂點（斜坡）
var hulls: Array[PackedVector3Array] = []
