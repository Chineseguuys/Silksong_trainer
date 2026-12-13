# Silksong Trainer（丝之歌 Linux 修改器）

面向 **Steam 原生 Linux 版**《Hollow Knight: Silksong》的数值修改器：
BepInEx 6 进程内插件 + 本地 HTTP API + Flutter 桌面 GUI。

![总览](docs/screenshots/overview.png)

> 研究记录、内存结构与现有修改器的 Linux 兼容性分析见
> [docs/research.md](docs/research.md)。

## 功能

- **数值**：生命/生命上限、丝线/丝线上限、线轴损坏、丝线之心、念珠、甲壳碎片、
  针升级、工具套件、工具袋、额外针伤害、面具碎片。
- **技能**：14 个 `has*` 技能开关；一键解锁全部技能与升级。
- **饰品（工具）**：读取游戏内全部工具的名称、类型、描述、解锁/装备状态；
  可让工具不占纹章槽位强制生效（例如强制罗盘后地图显示玩家位置），支持筛选与一键清除。
  工具描述取自游戏本地化文本，跟随游戏语言。
- **收集品**：读取全部收集品的名称、描述、数量与收集状态；跳蚤可按区域解锁官方
  地图标记，在所有已绘制地图的区域显示未收集跳蚤；当前场景的独特收集品显示世界坐标。
- **作弊**：无敌、防死亡、无限生命、无限丝线、一击必杀、无限空中跳跃、
  禁用丝线流失、快速治疗、游戏速度（25%～300%）。
- **攻击丝线收益**：命中敌人获得的丝线按百分比放大（100%～500%），
  例如 150% 表示两次命中合计 3 点丝线。
- **快捷操作**：回满生命、回满丝线、全部回满、重置全部作弊。
- **实时状态**：场景、游戏时长、当前数值，500ms 自动刷新。

| 数值 | 技能 | 作弊 |
| --- | --- | --- |
| ![](docs/screenshots/values.png) | ![](docs/screenshots/skills.png) | ![](docs/screenshots/cheats.png) |

![饰品（工具）](docs/screenshots/tools.png)

![收集品](docs/screenshots/collectibles.png)

## 工作原理

```mermaid
flowchart LR
    A["Flutter GUI"] -->|HTTP :8765| B["BepInEx 6 插件"]
    B --> C["PlayerData 单例"]
    B --> D["CheatManager 静态开关"]
    B --> E["HarmonyX 补丁"]
```

- 插件运行在游戏进程内，读写 `PlayerData`；无敌与一击必杀直接使用游戏保留的
  `CheatManager` 静态开关。
- 所有 Unity API 调用都在主线程执行；HTTP 线程只负责解析请求和排队。
- API 只监听 `127.0.0.1:8765`，不对外网开放。

## 快速开始（本机已安装）

当前机器上已经完成：

- `BepInEx 6.0.0-be.793 (Unity.Mono, linux-x64)` 安装到游戏目录；
- 插件 `SilksongTrainer.dll` 部署到 `BepInEx/plugins/SilksongTrainer/`；
- Flutter GUI 已构建。

只需两步：

1. **设置 Steam 启动项**（只需一次）

   Steam → 库 → 右键 *Hollow Knight: Silksong* → 属性 → 启动选项：

   ```
   ./run_bepinex.sh %command%
   ```

2. **启动游戏，再启动修改器**

   ```bash
   ./scripts/run_gui.sh
   ```

   也可以直接运行构建产物：

   ```bash
   ./gui/build/linux/x64/release/bundle/silksong_trainer
   ```

GUI 左下角显示「后端已连接」即表示插件已就绪。进入存档后即可读写数值。

## 从零构建

### 依赖

- .NET 8 SDK（本机位于 `~/.local_software/dotnet`）
- Flutter 3.50.0（通过 fvm 管理）
- clang / cmake / ninja / GTK3 开发库
- 已安装 BepInEx 6（见下）

### 1. 安装 BepInEx 6

```bash
./scripts/install_bepinex.sh
```

脚本会下载并校验 `BepInEx-Unity.Mono-linux-x64-6.0.0-be.793`，
解压到游戏目录，并把 `run_bepinex.sh` 的 `executable_name` 设为
`Hollow Knight Silksong`。

> **不要使用 BepInEx 5**。在本机 Steam 原生 Linux 版（Unity 6 + Mono）上，
> BepInEx 5 预加载器会报
> `Your mono runtime and class libraries are out of sync`，插件不会加载。

### 2. 构建并安装插件

```bash
./scripts/build_backend.sh
```

等价于：

```bash
dotnet build backend/SilksongTrainer/SilksongTrainer.csproj -c Release
cp backend/SilksongTrainer/bin/Release/SilksongTrainer.dll \
   "$GAME_DIR/BepInEx/plugins/SilksongTrainer/"
```

插件目标框架是 `netstandard2.1`（游戏程序集要求），引用游戏目录中的
`BepInEx.Core.dll`、`BepInEx.Unity.Mono.dll`、`0Harmony.dll`、
`UnityEngine*.dll`、`Assembly-CSharp.dll`、`PlayMaker.dll`。

### 3. 构建 GUI

```bash
./scripts/build_gui.sh
./scripts/run_gui.sh
```

### 开发时直接启动游戏

```bash
./scripts/run_game_debug.sh -screen-fullscreen 0 -screen-width 1280 -screen-height 800
```

该脚本会设置 `SteamAppId=1030300` 以绕过游戏的「必须从 Steam 启动」检查。
正常游玩仍建议从 Steam 启动。

## HTTP API

| 请求 | 说明 |
| --- | --- |
| `GET /api/state` | 返回完整状态 JSON |
| `GET /api/ping` | 健康检查 |
| `GET /api/set?field=health&value=7` | 写入数值字段 |
| `GET /api/cheat?name=godMode&enabled=1` | 开关作弊 |
| `GET /api/action?name=giveAllSkills` | 执行动作 |
| `GET /api/tools` | 返回全部工具及状态 |
| `GET /api/tool?name=Compass&enabled=1` | 强制工具生效 / 取消 |
| `GET /api/tools/clear` | 清除全部强制工具 |
| `GET /api/fleas` | 跳蚤列表、收集状态、地图标记组 |
| `GET /api/fleas/pins?enabled=1` | 解锁 / 关闭全部跳蚤地图标记 |
| `GET /api/collectibles` | 全部收集品清单与收集状态 |
| `GET /api/collectibles/scene` | 当前场景独特收集品及其世界坐标 |

支持的 `field`：
`health`、`maxHealth`、`silk`、`silkMax`、`silkSpoolBroken`、`silkRegenMax`、
`geo`、`shellShards`、`nailUpgrades`、`toolKitUpgrades`、`toolPouchUpgrades`、
`needleDamageBonus`、`gameSpeed`、`silkGainPercent`，以及 14 个 `has*` 技能字段。

支持的 `cheat`：
`godMode`、`preventDeath`、`infiniteHealth`、`infiniteSilk`、`oneHitKill`、
`infiniteAirJump`、`silkDrainDisabled`、`quickHeal`、`resetAll`。

支持的 `action`：
`heal`、`refillSilk`、`refillAll`、`giveAllSkills`、`resetAll`。

示例：

```bash
curl 'http://127.0.0.1:8765/api/state'
curl 'http://127.0.0.1:8765/api/set?field=geo&value=9999'
curl 'http://127.0.0.1:8765/api/set?field=silkGainPercent&value=150'
curl 'http://127.0.0.1:8765/api/cheat?name=godMode&enabled=1'
curl 'http://127.0.0.1:8765/api/action?name=refillAll'
curl 'http://127.0.0.1:8765/api/tool?name=Compass&enabled=1'
```

## 目录结构

```
backend/SilksongTrainer/   BepInEx 6 插件（C#，netstandard2.1）
  Plugin.cs                入口、主线程队列、快照循环
  Cheats.cs                CheatManager 开关与游戏速度
  Commands.cs              /api/set、/api/cheat、/api/action
  Snapshot.cs              状态 JSON
  HttpApi.cs               TcpListener 上的最小 HTTP 服务
  HudRefresh.cs            面具 / 线轴 HUD 刷新
  Tools.cs                 工具列表与 ExtraToolEquips 强制生效
  Collectibles.cs          跳蚤地图标记、收集品清单与当前场景坐标
  Patches.cs               HarmonyX 补丁
gui/                       Flutter Linux 桌面端
  lib/main.dart            五个页面与轮询逻辑
  lib/api.dart             HTTP 客户端
  lib/theme.dart           深色主题
  lib/widgets.dart         卡片、滑条、开关等组件
scripts/                   安装、构建、运行、卸载脚本
docs/research.md           机制研究与现有修改器分析
```

## 卸载

```bash
./scripts/uninstall.sh          # 只删除训练器插件
./scripts/uninstall.sh --all    # 同时删除 BepInEx 6 与 Doorstop
```

然后在 Steam 启动项中移除 `./run_bepinex.sh %command%`。

## 已知限制与风险

- 仅适用于单人模式。修改数值会写入当前存档，首次使用前请备份
  `~/.config/unity3d/Team Cherry/Hollow Knight Silksong/<SteamID>/user*.dat`。
- 生命上限建议 1～10；超过 10 时 HUD 面具排列可能异常。
- 一击必杀使用 `CheatManager.NailDamage = InstaKill`，对所有 `HealthManager` 生效。
- 攻击丝线收益只放大普通命中获得的丝线；Reaper 纹章的额外丝线捆绑、
  ThreadSpinner 等工具自带的丝线收益不在倍数范围内。
- 强制饰品通过游戏自身的 `ExtraToolEquips` 实现，状态会写入存档。卸载修改器前
  建议先在「饰品」页点「清除全部」，否则强制效果可能继续保留在存档里。
- 黄色被动工具（如罗盘）最适合强制生效；红/蓝工具缺少槽位与弹药上下文，
  可能出现无法投掷、弹药异常等行为。
- 强制饰品只允许已解锁工具；未解锁工具默认隐藏，可在页面中打开「显示未解锁」查看。
- 跳蚤地图标记复用游戏官方 `MapPin`，只会在已绘制地图的区域内显示；关闭该开关会
  清除全部跳蚤标记解锁状态，包括正常购买的标记。
- 除跳蚤外，游戏没有收集品的全局位置数据库；跨场景地图标记需要预生成场景坐标库，
  当前版本未实现，只提供清单、收集状态和当前场景的世界坐标。
- 收集品清单可能包含后期内容与名称剧透，可用「未收集 / 已收集」筛选。
- 「饰品」与「收集品」页不再后台轮询：进入页面或点击右上角刷新时才读取。
  菜单与场景加载期间，插件会直接拒绝主线程命令并取消已超时的请求，避免加载完成后
  一次性执行积压任务造成卡顿。
- 游戏速度通过 `Time.timeScale` 实现，暂停时不会覆盖 0。
- 游戏内作弊状态可能影响成就判定，介意请在存档前关闭作弊。
- 未实现穿墙、传送、存档状态、工具弹药无限、地图/成就解锁。
