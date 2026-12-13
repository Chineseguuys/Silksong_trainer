# 丝之歌数值机制与 Linux 修改方案研究

测试对象：Steam 原生 Linux 版《Hollow Knight: Silksong》，游戏目录
`~/.local/share/Steam/steamapps/common/Hollow Knight Silksong/`，
Unity `6000.0.61f1`，`Mono` 运行时（`Hollow Knight Silksong_Data/Managed/`），
**不是 IL2CPP**，版本号 `1.1.33339`。

---

## 1. 数值在哪里

游戏把玩家进度集中在一个 `PlayerData` 单例里（`Assembly-CSharp.dll`，`PlayerData.instance`）。
修改器只要读写这个对象即可，绝大多数字段会直接作用于当前存档。

### 1.1 核心数值字段（已在本机程序集确认）

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `health` | int | 当前面具（生命） |
| `maxHealth` / `maxHealthBase` | int | 生命上限；`AddToMaxHealth` 会同时增加两者 |
| `healthBlue` | int | 蓝血（额外生命） |
| `silk` | int | 当前丝线 |
| `silkMax` | int | 丝线上限（正常 9～18） |
| `silkRegenMax` | int | 丝线之心等级（自动回复） |
| `IsSilkSpoolBroken` | bool | 线轴损坏时，当前丝线上限被强制为 9 |
| `geo` | int | 念珠（Rosaries） |
| `ShellShards` | int | 甲壳碎片 |
| `nailUpgrades` | int | 针升级等级（0～4） |
| `ToolKitUpgrades` | int | 工具套件等级 |
| `ToolPouchUpgrades` | int | 工具袋等级 |
| `heartPieces` | int | 面具碎片 |
| `silkSpoolParts` | int | 线轴碎片 |
| `isInvincible` | bool | 玩家无敌标记 |
| `infiniteAirJump` | bool | 空中无限跳跃 |
| `playTime` | float | 游戏时长（秒） |

派生属性：

- `nailDamage`：按 `nailUpgrades` 查表返回针伤害。
- `CurrentMaxHealth`：Boss 束缚等情况下会被压低。
- `CurrentSilkMaxBasic`：`IsSilkSpoolBroken` 为真时返回 9，否则返回 `silkMax`。
- `CurrentSilkMax`：在 `CurrentSilkMaxBasic` 上叠加线轴延长工具。

### 1.2 技能字段

全部是 `PlayerData` 上的 `bool`：

`hasDash`、`hasBrolly`、`hasWalljump`、`hasDoubleJump`、`hasHarpoonDash`、
`hasSuperJump`、`hasChargeSlash`、`hasNeedolin`、`hasNeedleThrow`、
`hasThreadSphere`、`hasParry`、`hasSilkCharge`、`hasSilkBomb`、`hasSilkBossNeedle`。

### 1.3 工具（饰品）系统与“不占槽位生效”

- 所有工具都是 `ToolItem`（`ToolItemBasic` 等子类），按 `ToolItemType` 分为
  `Red`（攻击）、`Blue`（工具）、`Yellow`（被动）、`Skill`。
- `ToolItemManager.GetAllTools()` 可以枚举全部工具（本机存档中为 70 个）。
- 工具是否生效统一走 `ToolItem.IsEquipped` →
  `ToolItemManager.IsToolEquipped(tool, Active)`。
- `IsToolEquipped` 会先检查 `PlayerData.ExtraToolEquips` 里的“额外槽位”，
  再检查当前纹章的普通槽位。因此只要往 `ExtraToolEquips` 写入工具名，
  就能在不占用纹章槽位的情况下让它被视为已装备。
- 游戏内置了公开接口：
  `ToolItemManager.SetExtraEquippedTool(slotId, toolName)`。
  它会写入 `PlayerData.ExtraToolEquips`、清空工具缓存并排队发送
  `TOOL EQUIPS CHANGED` 事件；传空字符串即可取消。
- 罗盘的地图定位逻辑正是 `GameMap.PositionCompassAndCorpseNoUpdate()` 中的
  `compassTool.IsEquipped`，所以强制罗盘后会显示玩家位置。
- 工具名称与描述分别是 `ToolItem.DisplayName` / `ToolItem.Description`
  （`LocalisedString`），`ToString()` 会返回当前语言的文本。

修改器使用 `Trainer_` 前缀的独立槽位（如 `Trainer_Compass`），不会与游戏
自带的临时工具槽冲突。`ExtraToolEquips` 会随 `PlayerData` 写入存档，因此
「清除全部」是必要的收尾操作。

### 1.4 收集品与跳蚤地图标记

- 收集品资产由 `CollectableItemManager` 的 `masterList` 管理，
  `Instance.GetAllCollectables()` 可枚举全部 `CollectableItem`。
- 收集状态保存在 `PlayerData.Collectables`（`CollectableItemsData`）：
  每个条目有 `Amount` / `IsSeenMask` / `AmountWhileHidden`。
  `CollectableItem.CollectedAmount`、`IsUnique`、`IsAtMax()` 可用于判断是否收集。
- 名称与描述分别是 `GetDisplayName(ReadSource)` / `GetDescription(ReadSource)`，
  内部是 `LocalisedString`。
- 位置：普通收集品的位置只存在于场景中的 `CollectableItemPickup` / 变换组件里，
  游戏没有全局的“物品 → 坐标”数据库。因此修改器只能：
  - 提供全部收集品的清单与收集状态；
  - 枚举当前场景的独特收集品并给出世界坐标；
  - 无法直接为所有未收集品生成跨场景地图标记。
- 跳蚤是例外：`PlayerData` 有 29 个 `SavedFlea_*` 布尔字段记录每只跳蚤是否已收集；
  `GameMap` 内按 6 个区域（`CaravanTroupeHunter.PinGroups`）预置了
  “Flea Tracker Markers”，每个标记对象的名字就是对应的 `SavedFlea_*` 字段。
  `EnableUnlockedAreas()` 会根据 `hasPinFlea*` 组开关启用该区域，
  `MapPin.IsActive = !SavedFlea_*`，因此未收集跳蚤会显示官方地图标记。
- 修改器把 6 个 `hasPinFlea*` 设为 true 并调用 `GameManager.UpdateGameMap()`
  即可复用这套官方 UI；关闭时会把它们设回 false。

### 1.5 HUD 刷新

直接改字段不会自动刷新所有 HUD：

- 生命：需要触发 `Health` 对象上的 `health_display` FSM，调用 `SetState("Check Max HP")`。
- 丝线：调用 `GameCameras.instance.silkSpool.DrawSpool()`。
- 货币：调用 `CurrencyCounter.RefreshStartCount(CurrencyType.Money/Shard)`。

本项目在 `HudRefresh.cs` 中实现了前两项。

---

## 2. 游戏自带的作弊开关（关键发现）

零售版里保留了 `CheatManager` 类。它的调试菜单被关闭（`IsCheatsEnabled => false`），
但**静态开关仍然被正常游戏逻辑读取**，所以可以直接使用：

| 静态属性 | 取值 | 作用 |
| --- | --- | --- |
| `CheatManager.Invincibility` | `Off` / `TestInvincible` / `FullInvincible` / `PreventDeath` | `FullInvincible` 在 `HeroController.TakeDamage` 与 `CanTakeDamage` 中被判断；`PreventDeath` 会让致命伤害后保留 1 点生命 |
| `CheatManager.NailDamage` | `Normal` / `InstaKill` / `NoDamage` | `HealthManager.TakeDamage` 中直接把伤害改为 `int.MaxValue`，即一击必杀 |
| `CheatManager.IsSilkDrainDisabled` | bool | 关闭环境丝线流失 |
| `CheatManager.isQuickHealEnabled` | bool | 快速治疗 |
| `CheatManager.CanChangeEquipsAnywhere` | bool | 任意地点换装备 |

这让我们无需 Harmony 就能实现无敌与一击必杀，稳定性明显更好。
`HudRefresh`、无限丝线（`HeroController.TakeSilk` 前缀）与额外针伤害
（`PlayerData.nailDamage` getter 后缀）仍使用 HarmonyX 补丁。

---

## 3. 现有修改器与 Linux 可用性

| 项目 | 类型 | 主要功能 | Linux 原生版可用性 |
| --- | --- | --- | --- |
| [hk-speedrunning/Silksong.DebugMod](https://github.com/hk-speedrunning/Silksong.DebugMod) | BepInEx 5 插件，游戏内 F2 控制台 | 无敌、无限丝线、加面具/线轴、技能、存档状态、信息面板 | **目前不可用**：BepInEx 5 的 Linux 预加载器在 Unity 6 原生版上报 “mono runtime and class libraries are out of sync”，游戏内插件不会加载 |
| [mattdavida/SilkSongMod](https://github.com/mattdavida/SilkSongMod) | BepInEx 5 / MelonLoader 插件，游戏内 GUI | 生命/货币、18 个常驻黄工具、无敌、变速、全技能、地图/成就 | 同上；MelonLoader 0.7.3 虽有原生 Linux 支持，但未验证 Unity 6 + 丝之歌 |
| [lerarosalene/Cheat-Pack-4](https://github.com/lerarosalene/Cheat-Pack-4) | BepInEx 5 插件 | 无限生命、死亡掉念珠/丝线、送货不掉落 | 同上 |
| Cheat Engine 表 / 各类 exe trainer | Windows 内存修改 | 数值扫描与指针 | 原生 Linux 不能用；Proton 下需在 Wine 前缀里跑 CE，配置成本高 |
| scanmem / GameConqueror / PINCE | Linux 内存扫描 | 搜索并改写数值 | 理论可用，但 Mono 堆会移动，指针不稳定；需要每次重新找地址 |

相关链接：

- [BepInEx 官方文档：在 Steam 中运行原生 Unix 游戏](https://docs.bepinex.dev/articles/advanced/steam_interop.html)
- [GamingOnLinux：丝之歌 Linux 原生版安装 Mod 指南](https://www.gamingonlinux.com/guides/view/how-to-install-hollow-knight-silksong-mods-on-linux-steamos-and-steam-deck/)
- [BepInEx issue #1252（原生 Linux mono out of sync）](https://github.com/BepInEx/BepInEx/issues/1252)
- [BepInEx issue #1232（Thunderstore 的 Linux 文件缺失）](https://github.com/BepInEx/BepInEx/issues/1232)

### 结论

1. **BepInEx 5 不可用**（至少对本机 Steam 原生 Linux 版）。
2. **BepInEx 6 Bleeding Edge（Unity.Mono, Linux x64）可用**：
   预加载器正常启动，`netstandard2.1` 插件可以被 `BepInEx/plugins` 加载。
3. 因此本项目采用 **BepInEx 6 be.793 + 自写插件**，而不是移植现成 BepInEx 5 插件。
4. 若想继续用 DebugMod/SilkSongMod，现实路径是用 **Proton 跑 Windows 版 + Windows BepInEx 5**，
   而不是原生 Linux 版。

---

## 4. 本项目架构

```mermaid
flowchart LR
    A["Flutter GUI<br/>Linux 桌面"] -->|"HTTP / JSON<br/>127.0.0.1:8765"| B["BepInEx 6 插件<br/>SilksongTrainer.dll"]
    B --> C["PlayerData 单例"]
    B --> D["CheatManager 静态开关"]
    B --> E["HarmonyX 补丁<br/>TakeSilk / nailDamage"]
    C --> F["游戏存档 / HUD"]
```

- 插件目标框架必须是 `netstandard2.1`：游戏自己的 `Assembly-CSharp.dll` 引用
  `netstandard, Version=2.1.0.0`，用 `netstandard2.0` 编译会报 CS1705。
- HTTP 服务使用 `TcpListener` 手写最小 HTTP/1.1，避免 Unity Mono 下
  `HttpListener` 的兼容问题。
- 网络线程只入队操作，所有 `PlayerData` 访问都在 Unity 主线程的 `Update()` 中执行。
- 状态快照每 100ms 生成一次，前端 500ms 轮询。

### 4.1 主线程队列与加载卡顿

游戏在菜单和部分场景加载阶段会暂停 Unity 的常规 Update 循环。早期版本的 HTTP
命令通过主线程队列执行，超时后动作仍留在队列里；如果前端在菜单/加载期间持续请求
饰品和收集品，加载完成后会一次性执行全部积压动作，造成明显卡顿。

修复方式：

- 超时的 `QueuedAction` 会被标记为取消，主线程恢复后直接跳过。
- `RunOnMainThread` 先检查 Update 是否在最近 1 秒内运行过；不在则立即返回失败，
  不排队。
- 饰品/收集品页面取消后台轮询，只在进入页面或手动刷新时请求。
- 收集品名称/描述/独特属性做静态缓存，只重新读取收集数量。
- 场景收集品在 `GameManager.IsInSceneTransition` 或 `HeroController` 不存在时
  直接返回空，避免在场景构建中途执行 `FindObjectsByType`。

实测：菜单与加载期间接口响应从 800ms 超时降到毫秒级，加载完成后不再出现积压执行。

---

## 5. 已验证的功能

在真实游戏（隔离存档副本）中逐项验证：

- 读取：场景名、生命/上限、丝线/上限、念珠、甲壳碎片、针等级/伤害、工具升级、14 个技能、游玩时长。
- 写入：生命、生命上限（HUD 面具数量从 5 刷新到 7）、丝线、丝线上限（12）、线轴损坏开关、
  念珠、甲壳碎片、针升级、工具套件/工具袋、丝线之心、额外针伤害。
- 动作：回满生命、回满丝线、全部回满、一键解锁全部技能与升级、重置全部作弊。
- 作弊：无敌、防死亡、无限生命、无限丝线、一击必杀、无限空中跳跃、
  禁用丝线流失、快速治疗、游戏速度、额外针伤害。
- 收集品：读取全部 `CollectableItem` 的名称、描述、数量、独特/堆叠与收集状态；
  跳蚤按 `SavedFlea_*` 反射枚举并显示收集情况；解锁 `hasPinFlea*` 后复用官方地图标记；
  当前场景独特收集品可读取世界坐标。
- 工具（饰品）：读取 70 个工具的名称、类型、描述（`ToolItem.Description` 本地化文本）、
  解锁/装备/强制/生效状态；
  强制罗盘后 `Compass.IsEquipped` 与 `active` 均变为 true，取消后恢复 false；
  GUI 中的开关和「清除全部」均已在真实游戏中验证。
- 攻击丝线收益：命中敌人获得丝线的路径是
  `HealthManager` → `HeroController.SilkGain(HitInstance)`，每次固定 +1。
  对该方法做 Harmony 后缀补丁，按百分比追加丝线，并用小数进位保证
  `150%` 在多次命中后平均为 1.5。实测 150% 四次命中依次为 1、3、4、6，
  200% 为每次 2，500% 为每次 5。只影响命中敌人，不影响拾取、长椅回复等来源。
- GUI：五个页面均正常渲染；在 GUI 中点击「回满生命」后，游戏内生命由 2 恢复到 7。

---

## 6. 已知限制

- 生命上限超过 10 时，HUD 面具的排列可能不美观；建议 1～10。
- `IsSilkSpoolBroken` 为真时当前丝线上限固定为 9；修改器在把 `silkMax` 设到 9 以上时
  会自动解除损坏状态，也可以手动切换。
- 一击必杀通过 `CheatManager.NailDamage` 实现，影响所有 `HealthManager` 受到的伤害，
  不只是玩家针击。
- 游戏速度基于 `Time.timeScale`，暂停时不会覆盖 0；部分动画/物理表现可能不自然。
- 攻击丝线收益只覆盖 `HeroController.SilkGain(HitInstance)` 这条普通命中路径；
  Reaper 纹章的额外捆绑、ThreadSpinner 工具等其他丝线来源不受影响。
- 强制工具写入 `ExtraToolEquips` 并随存档保存；卸载修改器前应先在「饰品」页
  清除，否则效果可能保留在存档中。
- 红/蓝工具依赖槽位和弹药上下文，强制生效可能出现投掷/弹药异常；黄色被动工具最安全。
- 强制工具只允许已解锁项；未解锁/隐藏工具默认不在列表中显示。
- 收集品没有全局位置数据库：除跳蚤外，跨场景地图标记需要预生成场景坐标库，
  当前只提供清单、状态和当前场景世界坐标。
- 跳蚤标记只会在已绘制地图的区域显示；关闭开关会清除全部区域标记解锁状态。
- 未实现：穿墙、传送、存档状态、工具弹药无限、地图/成就解锁。
- 修改会写入存档；请先备份 `~/.config/unity3d/Team Cherry/Hollow Knight Silksong/<SteamID>/user*.dat`。
