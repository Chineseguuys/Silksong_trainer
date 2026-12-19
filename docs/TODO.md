# Todo List

## 收集品自动未收集判断（暂缓）

地图页目前只对**能精确逐点判断**的收集品读取游戏状态（约 138 / 194 个核心点位）。
以下内容暂未实现，后续再考虑。

### 1. 只能按类别统计、无法逐点判断的核心收集品（56 个点位）

游戏存档只记录总数/等级，不记录地图上的具体位置；中间状态下无法知道哪些点位未收集。

| 分类 | 点位数 | 游戏侧可用数据 | 备注 |
| --- | ---: | --- | --- |
| 丝轴碎片 `spool` | 13 | `silkMax`、`silkSpoolParts` | 只有总进度 |
| 忆境纪念盒 `locket` | 18 | `CollectableItem`：`Crest Socket Unlocker` 数量 | 18 个点位共用同一物品，只能看总数 |
| 工艺金属 `craftmetal` | 6 | `CollectableItem`：`Tool Metal` 数量 | 6 个点位共用同一物品，只能看总数 |
| 遗物 `relic` 非精确点位 | 19 | `/api/collectibles` 中 7 种遗物的数量 | 见下方说明 |

已实现精确判断的面具碎片（14 个点位）：

- 每个 `Heart Piece` 拾取物都带 `PersistentBoolItem`，收集后会把 FSM 变量 `Activated` 写入场景持久化数据
  `SceneData.PersistentBools`，键为 `(场景名, 对象名)`（如 `Peak_04c` / `Heart Piece`）。
- 插件通过 `/api/persistent` 读取这些布尔值，地图页按上游 `key` 字段逐点判断；
  `heartPieces` / `maxHealthBase` 仍只表示总进度（已收集碎片数 = `(maxHealthBase - 5) * 4 + heartPieces`）。

已实现精确判断的遗物点位（3 个）：

- `UI/INV_NAME_R_ANCIENT_EGG`（1 个点位，`R Ancient Egg`）
- `UI/INV_NAME_R_PSALM_CYL_MELODY`（1 个点位，`R Librarian Melody Cylinder`）
- `collectedBayKelpPsalmCylinder`（1 个点位，带 `pd` 字段）

暂未实现的遗物类型（19 个点位，只能知道每类收集了几个）：

- `R Seal Chit`：4 个点位
- `R Psalm Cylinder`：5 个点位（其中 1 个已由 `pd` 精确判断，剩 4 个）
- `R Bone Record`：5 个点位
- `R Weaver Record`：3 个点位
- `R Weaver Totem`：3 个点位

后续可考虑：

- 在分类行显示类别进度（例如 `2 / 14`）
- 当已收集数为 0 或等于该类别总数时，对整类做“全部未收集 / 全部已收集”的粗略推断
- 其余中间状态继续使用地图页现有的手动“已收集”标记

### 2. 额外设施 / 通路 / 垂钓点位（未纳入自动收集判断）

这些分类不是传统意义上的“收集品”，或游戏没有可靠的未收集状态：

- 长椅 `bench`：107
- 钟道 `bellway`：12
- 沙克拉 `mapper`：18
- 念珠 `rosary`：46
- 甲壳碎片 `shards`：16
- 其他 `misc`：71
- 需要能力的通路 `gate`：101
- 上锁的门 `lock`：20
- 水生虫 `fish`：165

### 3. 数据/映射层的已知待验证项

- 游戏有 3 个跳蚤字段没有出现在地图数据中：`SavedFlea_Crawl_06`、`SavedFlea_Peak_05c`、`SavedFlea_Slab_Cell`。
  地图 25 个跳蚤点位（含巨蚤 `uncagedGiantFlea`）已全部由 `pd` 精确判断。
- 钥匙 `HasSlabKeyA/B/C` 是否会在使用后被消耗，需要进游戏实测；如果会消耗，地图可能把已使用的钥匙显示为未收集。
- `bellshrine_coral` 的 `Simple Key` 目前按 `CollectableItem` 内部名 `Simple Key` 匹配，需要实测确认对应关系。
- 纹章 `Tools/CREST_HUNTER_NAME`（猎手纹章升级）在多版本纹章中的精确匹配需要进游戏对照 `/api/crests` 结果确认。
- 自动状态目前在地图页打开时读取一次，并提供“同步游戏状态”按钮手动刷新；尚未做后台持续轮询或实时同步。

### 4. 后续功能（不在本次范围）

- 大地图上显示主角（大黄蜂）实时位置（需要结合 `rooms.json` 与主角场景坐标）
- 地图页与游戏内收集状态自动实时刷新
- 聚合类收集品的进度显示与粗略推断
