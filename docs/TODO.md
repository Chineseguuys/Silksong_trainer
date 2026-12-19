# Todo List

## 收集品状态读取

地图页目前对所有核心收集品点位（197 / 197）读取游戏状态；上游地图数据缺失的 3 个走失跳蚤点位已补全。
各分类的数据来源：

| 分类 | 点位数 | 游戏侧数据来源 | 备注 |
| --- | ---: | --- | --- |
| 面具碎片 `mask` | 14 | `SceneData.PersistentBools` | 每个 `Heart Piece` 拾取物的 `PersistentBoolItem`，键 `(场景名, 对象名)` |
| 丝轴碎片 `spool` | 13 | `SceneData.PersistentBools` | 与游戏 `PlayerDataFixer.FixSilkSpools` 使用同一组键；商店/任务碎片只计入总进度 |
| 走失的跳蚤 `flea` | 28 | `PlayerData.SavedFlea_*`、`uncagedGiantFlea` | 含 3 个上游遗漏点位（`SavedFlea_Crawl_06`、`SavedFlea_Peak_05c`、`SavedFlea_Slab_Cell`）与巨蚤 |
| 工具 `tool` | 34 | `ToolItem.IsUnlocked` | 按英文内部名匹配（`Cogfly`→`Cogwork Flier`、`Pimpillo`→`Pimpilo`）；仅覆盖上游 34 个地图位置 |
| 纹章 `crest` | 8 | `ToolCrest.IsUnlocked` | 按图标资源名精确匹配（猎手升级点对应 `Hunter_v3`） |
| 能力 `ability` | 14 | `PlayerData.has*` | 直接读取各能力开关 |
| 旋律 `melody` | 6 | `PlayerData` 对应字段 | `UnlockedFastTravelTeleport`、`HasMelody*`、`hasNeedolinMemoryPowerup`、`HasBoundCrestUpgrader` |
| 丝之心 `silkheart` | 3 | Boss 击败字段（近似） | 游戏只保存总数 `silkRegenMax`；击败 Boss 后未触碰丝之心可能显示已收集 |
| 忆境纪念盒 `locket` | 18 | `SceneData.PersistentBools` | 每个拾取物独立持久化布尔，不是共用物品库存 |
| 遗物 `relic` | 22 | `PlayerData.Relics`（`CollectableRelic.SavedData`） | `IsCollected` 或 `IsDeposited`；已存入展板后库存归零不影响判断 |
| 纪念品 `memento` | 9 | `pd` / `PersistentBools` / `Collectables` + `MementosDeposited` | 存入展板后库存清零仍显示已收集 |
| 地图 `map` | 12 | `PlayerData.Has*Map` | 直接读取 |
| 工艺金属 `craftmetal` | 6 | `SceneData.PersistentBools` | 每个拾取物独立持久化布尔 |
| 苍白之油 `paleoil` | 1 | `SceneData.PersistentBools` | 使用后库存为 0 不影响判断 |
| 钥匙 `key` | 9 | `pd` / `PersistentBools` / `HasSlabKeyA/B/C` | `Simple Key` 等共用物品不再按库存判断；已消耗的钥匙仍保持已收集 |

说明：

- 拾取物的 `PersistentBoolItem` 在游戏保存持久化对象时写入 `SceneData.PersistentBools`（存档、切场景等时机）；
  如果刚拾取但游戏尚未保存持久化数据，地图可能短暂显示为未收集，稍后同步即可。
- 工具分类的地图点位只对应上游整理出的 34 个世界获取位置；游戏内还有商店、任务等途径解锁的其余工具，
  这些没有地图点位（「收集品」页的清单仍会列出）。

### 2. 额外设施 / 通路 / 垂钓点位（使用手动标记）

这些分类不是传统意义上的“收集品”，或游戏没有可靠的未收集状态：

- 长椅 `bench`：107
- 钟道 `bellway`：12
- 圣脉枢管 `tube`：7（圣脉枢管站位置来自游戏 `Game_Map` 中的 `Tube Pin`；游戏另有 `PlayerData.Unlocked*Tube` 解锁标记，目前与其它设施类一样使用手动标记）
- 沙克拉 `mapper`：18
- 念珠 `rosary`：46
- 甲壳碎片 `shards`：16
- 其他 `misc`：71
- 需要能力的通路 `gate`：101
- 上锁的门 `lock`：20
- 水生虫 `fish`：165

### 3. 后续功能（不在本次范围）

- 在分类行显示类别进度（例如 `2 / 14`）
- 大地图上显示主角（大黄蜂）实时位置（需要结合 `rooms.json` 与主角场景坐标）
- 自动状态目前在地图页打开时读取一次，并提供“同步游戏状态”按钮手动刷新；尚未做后台持续轮询或实时同步
