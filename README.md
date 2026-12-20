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
- **全地图**：Flutter 原生互动地图页，内置 760 个收集品点位、25 个分类、地图原画与 203 个图标；
  支持滚轮缩放、拖拽平移、分类过滤、搜索、详情卡片（获取提示、鱼类概率）和“已收集”标记。
  游戏运行时每秒读取玩家实时位置（复用游戏 `GameMap.GetMapPosition` 换算地图坐标），在图上显示玩家标记，
  支持居中到玩家与跟随玩家；DLC 岛屿位置会按分面布局自动平移。
  可读取游戏存档，对全部 197 个核心收集品点位逐点自动标记已收集/未收集；设施/通路类仍使用手动标记，
  详见 [docs/TODO.md](docs/TODO.md)。地图页离线也可用。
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

![全地图](docs/screenshots/map.png)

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

## 全地图数据与版权

- 地图页的静态资源从 `silksong_maps` 导入到 `gui/assets/map/`：
  - `items.json`：760 个点位、25 个分类、57 个区域标签、65 个房间
  - `map.webp`：5632×3015 地图原画；右侧把《悲恸之海》DLC 的 10 张岛屿地图拆成独立分面排列
  - `icons/`：203 个图标（含玩家位置标记 `player_hornet.png`）
- DLC 地图重叠修复：游戏地图场景里 10 个 `GameMapIsolatedSceneGroup`（加莫加、劫掠者堡垒、
  溺亡海渊、无畏号以及地下海的 6 个小岛）共用同一组场景坐标，只在玩家所在岛屿时单独显示；
  上游静态原画把它们按原始坐标叠在了一起。`tools/rebuild_map_from_game.py` 从本机游戏
  `maps_assets_all.bundle` 按游戏内“已绘制地图”的完整图重新合成 `map.webp`，把这些岛屿
  排到主地图右侧的「悲恸之海」分面区，并生成 `tools/dlc_map_layout.json` 同步移动点位、
  标签与估算房间框。
- 钟道点位修正：上游把 `BellBench`（收费解锁的长椅道具）当成钟道，导致钟道标记位置不准确，
  且缺少圣堡钟道。`tools/bellway_stations.json` 按游戏 `FastTravelScenes` 的 12 个
  `FastTravelLocations` 目的地，把 `bellway` 点位替换为对应场景中 `Bellway Toll Machine`
  （Bonetown / Bone 为 `Travel Interaction`）的实际地图坐标，导入脚本会自动应用。
- 圣脉枢管（`tube`）点位补全：上游数据未收录游戏地图中的 `Tube Pin` 标记。`tools/tube_stations.json`
  从 `maps_assets_all.bundle` 的 `Game_Map` 地图预制体读取 7 个 `TubeTravelLocations` 站点
  （摇篮圣所枢纽、圣咏殿西、圣堡工厂、圣堡钟道、高庭、圣歌盟地、忆廊）的原生地图坐标，
  并使用地图图集中的 `pin_tube_station` 图标；导入脚本自动新增 `圣脉枢管` 分类与 7 个点位。
- 跳蚤点位补全：上游漏掉了 3 个可解救的走失跳蚤（`SavedFlea_Crawl_06`、`SavedFlea_Peak_05c`、
  `SavedFlea_Slab_Cell`）。`tools/extra_map_items.json` 按对应场景对象位置补全，导入脚本自动追加。
- 点位数据与中文文案整理自开源项目
  [mrtinotano/SilksongCompletionMap](https://github.com/mrtinotano/SilksongCompletionMap)（MIT）。
  地图原画、图标及游戏名称版权归 Team Cherry 所有，本项目为非官方同人作品。
- 手动“已收集”标记、分类开关和“隐藏已收集”保存在
  `$XDG_CONFIG_HOME/silksong-trainer/map_progress.json`（未设置时使用
  `~/.config/silksong-trainer/map_progress.json`），不会修改游戏存档。
- 地图页打开时会尝试读取游戏状态，也可点击左侧「同步游戏状态」手动刷新：
  - 精确自动判断（共 197 个核心收集品点位）：跳蚤（含补全的 3 个点位）、工具、能力、地图、旋律、
    丝之心（Boss 击败标记近似）、纪念品、纹章、钥匙、苍白之油；面具碎片、灵丝轴碎片、忆境纪念盒、
    制造金属通过 `SceneData.PersistentBools` 逐拾取物判断；全部 22 个遗物点位通过
    `PlayerData.Relics` 的 `IsCollected/IsDeposited` 判断；
  - 设施与通路类（长椅、钟道、圣脉枢管、念珠、甲壳碎片、其它、需要能力的通路、上锁的门、水生虫）仍使用手动标记，
    说明见 [docs/TODO.md](docs/TODO.md)。
- 源数据更新后重新导入并构建：

  ```bash
  python3 tools/import_silksong_maps.py /path/to/silksong_maps
  ./scripts/build_gui.sh
  ```

  导入脚本会从 `silksong_maps` 的原始 `items.json`（`scripts/.cache` 或
  `web/data/items.json`）保留 `pd` / `nk` / 英文名映射元数据，并在
  `tools/dlc_map_layout.json` 存在时按 DLC 分面布局平移 DLC 点位、标签与房间框，
  同时保留已重建的 `gui/assets/map/map.webp`（不再复制上游重叠版原画）。

  如需在游戏更新或重新导入后重建分离后的地图原画（需要本机 Linux 版游戏，以及
  `UnityPy`、`TypeTreeGeneratorAPI`、`Pillow`）：

  ```bash
  python3 tools/rebuild_map_from_game.py
  ```

- 地图页在游戏未运行时仍可离线查看；自动状态读取失败时会退回手动标记。

## 快速开始（当前机器已构建）

> 以下步骤只适用于已经完成构建的机器。换新设备请直接看
> 「在新 Linux 设备上构建（迁移清单）」。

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

## 在新 Linux 设备上构建（迁移清单）

> 下面的步骤适用于从零开始的新机器。仓库里的 `gui/build/`、`backend/bin/`、
> `backend/obj/` 是上一台机器的构建产物，迁移后应重新构建，不要直接复用。

### 0. 迁移前检查

| 项目 | 要求 |
| --- | --- |
| 系统架构 | x86_64 Linux（glibc；Wayland 或 X11 均可） |
| 游戏版本 | Steam **原生 Linux 版**，不是 Proton/Windows 版 |
| 游戏目录 | 默认 `$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong`，当前用户可写 |
| 磁盘空间 | 游戏约 9.3 GB；SDK/Flutter/构建产物另需约 2–3 GB |
| 网络 | 首次安装需下载 BepInEx、.NET/Flutter SDK 和 Flutter pub 依赖 |
| 基础命令 | `bash`、`curl`、`python3`、`sha256sum`、`git`（可选） |
| 构建工具 | `clang`、`cmake`、`ninja`、`pkg-config`、GTK3 开发库 |

确认游戏是原生 Linux 版：

```bash
GAME_DIR="${GAME_DIR:-$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong}"
test -f "$GAME_DIR/Hollow Knight Silksong_Data/Managed/Assembly-CSharp.dll" \
  && echo "native Linux build"
```

如果检查失败，游戏可能是 Proton 版；本项目依赖原生 Linux 的 `Managed/` 程序集，
不能直接使用。

需要预先安装/下载的工具：

| 工具 | 版本/用途 | 获取方式 |
| --- | --- | --- |
| .NET SDK | 8.0+，编译 C# 插件 | 系统包 `dotnet-sdk` 或 dotnet-install.sh |
| Flutter | 3.50.0，构建 GUI | fvm 安装 |
| fvm | Flutter 版本管理 | 官方脚本 / AUR / `dart pub global activate fvm` |
| clang / cmake / ninja / pkg-config | Flutter Linux 构建 | 系统包 |
| GTK3 开发库 | Flutter Linux 运行/构建 | `gtk3` / `libgtk-3-dev` |
| curl / python3 / sha256sum | 下载并校验 BepInEx | 系统包 |
| BepInEx 6 be.793 | 插件加载器（脚本自动下载） | `scripts/install_bepinex.sh` |

Flutter 首次构建会联网执行 `pub get`，需要能访问 pub.dev，或者提前复制好 pub 缓存。

### 1. 安装系统依赖

Arch / Manjaro：

```bash
sudo pacman -S --needed base-devel clang cmake ninja pkgconf gtk3 curl python git
```

Debian / Ubuntu 对应包名：

```bash
sudo apt install build-essential clang cmake ninja-build pkg-config libgtk-3-dev curl python3 git
```

> `python3` 用于 BepInEx 安装脚本解压 zip；`sha256sum` 属于 coreutils。

### 2. 环境变量

| 变量 | 默认值 | 作用 |
| --- | --- | --- |
| `GAME_DIR` | `$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong` | 游戏安装目录；Steam 库在别处时必须设置 |
| `DOTNET_ROOT` | 未设置时自动尝试 `$HOME/.local_software/dotnet` | 自定义 .NET SDK 目录；系统 dotnet 不要设置 |
| `FVM_BIN` | `$HOME/.local_software/fvm/bin/fvm` | fvm 可执行文件；不在默认位置时设置 |
| `SILK_API_PORT` | `8765` | GUI 连接后端的端口 |
| `SteamAppId` | 仅 `run_game_debug.sh` 内部设置 | 直接启动游戏时绕过 Steam 检查 |

脚本都支持用环境变量覆盖默认路径。通常只需要设置游戏目录：

```bash
export GAME_DIR="$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong"
```

如果 .NET SDK 安装在自定义目录：

```bash
export DOTNET_ROOT="$HOME/.local_software/dotnet"
export PATH="$DOTNET_ROOT:$PATH"
```

如果使用系统包管理器安装的 dotnet（例如 `pacman -S dotnet-sdk`），**不要**设置
`DOTNET_ROOT`，让 `dotnet` 使用 `/usr/bin/dotnet`。

如果 fvm 不在默认位置：

```bash
export FVM_BIN="/path/to/fvm"       # 例如 ~/.local/bin/fvm
export PATH="$(dirname "$FVM_BIN"):$PATH"
```

可选：端口冲突时修改 GUI 连接端口：

```bash
export SILK_API_PORT=8766
```

后端端口在首次运行游戏后生成的 `BepInEx/config/<插件GUID>.cfg` 中修改
`[Server] Port`，并让 `SILK_API_PORT` 与之一致。

把需要的 `export` 写进 `~/.bashrc` 或 `~/.zshrc`，然后 source 对应文件。

### 3. 安装 .NET SDK 8+

任选一种：

**系统包（推荐）**

```bash
sudo pacman -S --needed dotnet-sdk
dotnet --list-sdks
```

**用户目录安装**

```bash
curl -sSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
bash /tmp/dotnet-install.sh --channel 8.0 \
  --install-dir "$HOME/.local_software/dotnet" --no-path
export DOTNET_ROOT="$HOME/.local_software/dotnet"
export PATH="$DOTNET_ROOT:$PATH"
dotnet --list-sdks
```

插件目标框架是 `netstandard2.1`，但没有 NuGet 依赖；构建时直接引用游戏目录中的
`BepInEx.Core.dll`、`BepInEx.Unity.Mono.dll`、`0Harmony.dll`、`UnityEngine*.dll`、
`Assembly-CSharp.dll`、`PlayMaker.dll`。

### 4. 安装 Flutter 3.50.0 与 fvm

项目用 `gui/.fvmrc` 固定 Flutter 3.50.0。先安装 fvm（官方安装脚本、AUR 或
`dart pub global activate fvm` 均可），确保 `fvm` 在 PATH 中，或设置 `FVM_BIN`。

```bash
cd /path/to/silksong_modify/gui
fvm install 3.50.0
fvm use 3.50.0
fvm flutter config --enable-linux-desktop
fvm flutter doctor -v
```

`flutter doctor` 的 Linux toolchain 应全部通过；缺 GTK3/clang/cmake/ninja 时回到第 1 步。

> `build_gui.sh` 的查找顺序是：`$FVM_BIN` → PATH 中的 `fvm` → PATH 中的 `flutter`。
> 如果使用系统 Flutter，请确保版本与 3.50.0 兼容。

### 5. 安装 BepInEx 6

```bash
cd /path/to/silksong_modify
./scripts/install_bepinex.sh
```

脚本会下载并校验 `BepInEx-Unity.Mono-linux-x64-6.0.0-be.793`，解压到游戏目录，
并把 `run_bepinex.sh` 的 `executable_name` 设为 `Hollow Knight Silksong`。

- 需要 `curl`、`python3`、`sha256sum`。
- 需要预下载时可保存这份固定构建：

  ```
  URL:    https://builds.bepinex.dev/projects/bepinex_be/793/BepInEx-Unity.Mono-linux-x64-6.0.0-be.793%2Bdbc82f0.zip
  SHA256: 492cee0b54ed978c3e14af62ce569d2488b48312e8089c7962ed37d400856560
  ```

- 离线机器可以提前下载同一个 zip，然后指定本地文件（仍会校验 SHA256）：

  ```bash
  BEPINEX_ZIP=/path/to/BepInEx-Unity.Mono-linux-x64-6.0.0-be.793+dbc82f0.zip \
    ./scripts/install_bepinex.sh
  ```

- 如果游戏目录已有 BepInEx 5，脚本会拒绝覆盖；先删除旧的 `BepInEx/`，或设置
  `FORCE=1` 强制替换。
- 不要使用 BepInEx 5：原生 Linux + Unity 6 会报
  `Your mono runtime and class libraries are out of sync`。
- BepInEx 6 是 Bleeding Edge；游戏更新后如果插件不加载，可能需要换新的 BE 构建，
  并同步修改脚本里的 URL 和 SHA256。

### 6. 构建插件

```bash
./scripts/build_backend.sh
```

脚本会读取 `GAME_DIR`，自动使用 `DOTNET_ROOT` 或 `$HOME/.local_software/dotnet`，
执行：

```bash
dotnet build backend/SilksongTrainer/SilksongTrainer.csproj -c Release -p:GameDir="$GAME_DIR"
```

并把 `SilksongTrainer.dll` 复制到：

```bash
$GAME_DIR/BepInEx/plugins/SilksongTrainer/SilksongTrainer.dll
```

### 7. 构建并运行 GUI

```bash
./scripts/build_gui.sh
./scripts/run_gui.sh
```

构建产物在：

```bash
gui/build/linux/x64/release/bundle/silksong_trainer
```

GUI 通过 HTTP 连接 `127.0.0.1:8765`，或使用 `SILK_API_PORT` 指定的端口。
地图资源（约 2.9 MB）已放在 `gui/assets/map/`，会随 Flutter assets 自动打包，无需额外依赖。

### 8. Steam 设置与首次运行

1. 确认游戏使用原生 Linux 版，而不是 Proton。
2. Steam → 库 → 右键 *Hollow Knight: Silksong* → 属性 → 启动选项：

   ```
   ./run_bepinex.sh %command%
   ```

3. 从 Steam 启动游戏。
4. 检查插件是否加载：

   ```bash
   grep "Silksong Trainer ready" "$GAME_DIR/BepInEx/LogOutput.log"
   ```

5. 启动 GUI，左下角出现「后端已连接」；进入存档后即可使用。

### 9. 迁移项目文件时的注意事项

- 复制/克隆仓库后，确认脚本可执行：

  ```bash
  chmod +x scripts/*.sh
  ```

- **不要复用** `gui/build/`、`gui/.dart_tool/`、`backend/bin/`、`backend/obj/`；
  这些是上一台机器的产物，重新构建即可。
- `gui/.fvmrc` 会固定 Flutter 版本；新机器执行 `fvm install 3.50.0`。
- `GAME_DIR` 只影响构建和安装，不会把游戏文件复制进仓库。

### 10. 开发时直接启动游戏

```bash
./scripts/run_game_debug.sh -screen-fullscreen 0 -screen-width 1280 -screen-height 800
```

脚本会设置 `SteamAppId=1030300`，绕过游戏「必须从 Steam 启动」的检查。
正常游玩仍建议从 Steam 启动。

### 11. 常见问题

| 现象 | 处理 |
| --- | --- |
| `dotnet: command not found` | 安装 .NET SDK；若用自定义目录，设置 `DOTNET_ROOT` 和 `PATH`；不要把 `DOTNET_ROOT` 指向不存在的目录 |
| `fvm: command not found` | 安装 fvm 并加入 PATH，或设置 `FVM_BIN`；也可以直接用系统 `flutter` |
| `No pubspec.yaml file found` | 使用 `scripts/build_gui.sh`，或先 `cd gui` |
| `BepInEx 6 not found` | 先运行 `scripts/install_bepinex.sh` |
| 日志出现 `mono runtime and class libraries are out of sync` | 误用了 BepInEx 5；换成 BepInEx 6 |
| GUI 显示「后端未连接」 | 确认 Steam 启动项、游戏已启动、端口没有被占用；检查 `BepInEx/LogOutput.log` |
| 游戏更新后插件不加载 | 重新 `./scripts/build_backend.sh`；必要时更新 BepInEx 6 BE 构建 |
| `Permission denied` | `chmod +x scripts/*.sh`，并确保当前用户对游戏目录有写权限 |
| Flutter 报 GTK/clang/cmake 缺失 | 安装第 1 步的系统依赖，再 `fvm flutter doctor -v` |

### 12. 迁移验证清单

- [ ] `dotnet --list-sdks` 能看到 8+ SDK
- [ ] `fvm flutter doctor -v` 的 Linux toolchain 全部通过
- [ ] `$GAME_DIR/Hollow Knight Silksong_Data/Managed/Assembly-CSharp.dll` 存在
- [ ] `./scripts/install_bepinex.sh` 成功
- [ ] `./scripts/build_backend.sh` 成功
- [ ] `./scripts/build_gui.sh` 成功
- [ ] Steam 启动项已设置 `./run_bepinex.sh %command%`
- [ ] `BepInEx/LogOutput.log` 出现 `Silksong Trainer ready`
- [ ] GUI 左下角显示「后端已连接」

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
| `GET /api/pd?fields=HasAbyssMap,hasSuperJump` | 读取指定 `PlayerData` 字段 |
| `GET /api/persistent?keys=Peak_04c\|Heart Piece,...` | 读取指定场景 `SceneData.PersistentBools` 持久化布尔值 |
| `GET /api/relics` | 逐个遗物的 `IsCollected / IsDeposited` 状态 |
| `GET /api/crests` | 纹章名称、显示名与解锁状态 |
| `GET /api/player` | 玩家实时位置与地图坐标（`scene / room / group / mapX / mapY / available`） |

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
  PlayerPosition.cs        玩家实时位置与游戏内地图坐标换算
  Snapshot.cs              状态 JSON
  HttpApi.cs               TcpListener 上的最小 HTTP 服务
  HudRefresh.cs            面具 / 线轴 HUD 刷新
  Tools.cs                 工具列表与 ExtraToolEquips 强制生效
  Collectibles.cs          跳蚤地图标记、收集品清单与当前场景坐标
  Patches.cs               HarmonyX 补丁
gui/                       Flutter Linux 桌面端
  lib/main.dart            导航与业务页面
  lib/api.dart             HTTP 客户端
  lib/theme.dart           深色主题
  lib/widgets.dart         卡片、滑条、开关等组件
  lib/map/                 原生全地图页
    map_page.dart          筛选面板、搜索、详情卡、进度、玩家位置轮询
    map_canvas.dart        缩放拖拽、CustomPainter 绘制与玩家标记
    map_data.dart          760 个点位的数据模型与 DLC 坐标平移
    map_status.dart        游戏状态与地图点位的精确对应
    map_store.dart         已收集标记本地持久化
  assets/map/              地图资源（items.json / map.webp / icons）
tools/import_silksong_maps.py  从 silksong_maps 导入地图数据与资源
tools/rebuild_map_from_game.py 从本机游戏重绘地图原画并分离 DLC 岛屿分面
tools/dlc_map_layout.json       DLC 岛屿分面布局与坐标平移（由上面的脚本生成）
tools/bellway_stations.json     12 个钟道站点的正确位置与所在区域（替换上游 BellBench 误标）
tools/tube_stations.json        7 个圣脉枢管站点的位置、区域与解锁字段（补全上游缺失）
tools/extra_map_items.json      上游遗漏的 3 个走失跳蚤点位
scripts/                   安装、构建、运行、卸载脚本
docs/research.md           机制研究与现有修改器分析
docs/TODO.md               未实现功能与待验证项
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
- 全地图玩家位置每秒读取一次；场景切换/加载期间隐藏标记，没有地图精灵的少数估算房间会退回房间中心位置。
- 全地图页对全部 197 个核心收集品点位自动读取游戏状态；设施/通路类点位仍使用本地手动标记，
  丝之心使用 Boss 击败标记近似，详见 [docs/TODO.md](docs/TODO.md)。地图点位是静态数据快照，游戏更新后需要重新运行
  `tools/import_silksong_maps.py` 导入；要同步新的地图原画，再运行
  `tools/rebuild_map_from_game.py` 重建 DLC 岛屿分面。
- 「饰品」与「收集品」页不再后台轮询：进入页面或点击右上角刷新时才读取。
  菜单与场景加载期间，插件会直接拒绝主线程命令并取消已超时的请求，避免加载完成后
  一次性执行积压任务造成卡顿。
- 游戏速度通过 `Time.timeScale` 实现，暂停时不会覆盖 0。
- 游戏内作弊状态可能影响成就判定，介意请在存档前关闭作弊。
- 未实现穿墙、传送、存档状态、工具弹药无限、地图/成就解锁。
