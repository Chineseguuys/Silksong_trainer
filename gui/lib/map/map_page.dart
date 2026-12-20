import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../api.dart';
import '../theme.dart';
import 'map_canvas.dart';
import 'map_data.dart';
import 'map_status.dart';
import 'map_store.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key, required this.api});

  final TrainerApi api;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  static const _panelWidth = 252.0;
  static const _playerPollInterval = Duration(seconds: 1);

  MapData? _data;
  ui.Image? _mapImage;
  ui.Image? _playerIcon;
  Map<String, ui.Image> _icons = {};
  Set<String> _enabledCats = {};
  Set<String> _done = {};
  bool _hideDone = false;
  String _query = '';
  String? _selectedId;
  bool _panelOpen = true;
  bool _loading = true;
  String? _error;
  bool _mapImageFailed = false;

  // Live player position on the map.
  Timer? _playerTimer;
  bool _playerPolling = false;
  Offset? _playerPosition;
  bool _followPlayer = false;

  // Exact per-location status read from the game (see map_status.dart).
  Map<String, bool> _autoStatus = {};
  bool _gameStatusLoaded = false;
  bool _gameStatusInGame = false;
  bool _refreshingStatus = false;
  String? _gameStatusError;

  final Set<String> _collapsedGroups = {};
  final TextEditingController _searchController = TextEditingController();
  final MapCanvasKey _canvasKey = GlobalKey<MapCanvasState>();

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _playerTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final data = await MapData.load();
      final progress = await MapStore.load();
      if (!mounted) return;

      final enabled = progress.enabledCats != null
          ? progress.enabledCats!
              .where(data.categoryById.containsKey)
              .toSet()
          : data.coreCategoryIds.toSet();
      final done = progress.done
          .where(data.itemById.containsKey)
          .toSet();

      final onGroups = data.categories
          .where((c) => c.defaultOn)
          .map((c) => c.group)
          .toSet();
      final offGroups = data.categories
          .where((c) => !c.defaultOn && !onGroups.contains(c.group))
          .map((c) => c.group)
          .toSet();

      setState(() {
        _data = data;
        _enabledCats = enabled;
        _done = done;
        _hideDone = progress.hideDone;
        _collapsedGroups.addAll(offGroups);
        _loading = false;
      });

      unawaited(_loadImages(data));
      unawaited(_refreshGameStatus(data));
      _startPlayerPolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<ui.Image?> _decodeAsset(String path) async {
    try {
      final data = await rootBundle.load(path);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadImages(MapData data) async {
    final mapImage = await _decodeAsset('assets/map/map.webp');
    final playerIcon = await _decodeAsset('assets/map/icons/player_hornet.png');
    if (!mounted) return;
    setState(() {
      _mapImage = mapImage;
      _playerIcon = playerIcon;
      _mapImageFailed = mapImage == null;
    });

    final paths = data.iconPaths.toList();
    final loaded = <String, ui.Image>{};
    const batchSize = 16;
    for (var i = 0; i < paths.length; i += batchSize) {
      final chunk = paths.sublist(i, math.min(i + batchSize, paths.length));
      final results = await Future.wait(chunk.map((path) async {
        final image = await _decodeAsset(path);
        return MapEntry(path, image);
      }));
      if (!mounted) return;
      setState(() {
        for (final entry in results) {
          if (entry.value != null) loaded[entry.key] = entry.value!;
        }
        _icons = Map<String, ui.Image>.from(loaded);
      });
    }
  }

  Future<void> _refreshGameStatus([MapData? data]) async {
    final mapData = data ?? _data;
    if (mapData == null || _refreshingStatus) return;
    setState(() => _refreshingStatus = true);

    try {
      final pdFields = <String>{
        for (final item in mapData.items)
          if (item.pd != null && item.pd!.isNotEmpty) item.pd!,
        'HasSlabKeyA',
        'HasSlabKeyB',
        'HasSlabKeyC',
      }.toList();

      const persistentCats = {
        'mask',
        'spool',
        'locket',
        'craftmetal',
        'key',
        'paleoil',
        'memento',
      };
      final persistentKeys = <String>{
        for (final item in mapData.items)
          if (persistentCats.contains(item.cat) &&
              item.saveKey != null &&
              item.saveKey!.length >= 2)
            '${item.saveKey![0]}|${item.saveKey![1]}',
      }.toList();

      final results = await Future.wait([
        widget.api.pd(pdFields),
        widget.api.tools(),
        widget.api.collectibles(),
        widget.api.crests(),
        widget.api.persistentBools(persistentKeys),
        widget.api.relics(),
      ]);

      final status = MapGameStatus.fromApi(
        pdResponse: results[0],
        toolsResponse: results[1],
        collectiblesResponse: results[2],
        crestsResponse: results[3],
        persistentResponse: results[4],
        relicsResponse: results[5],
      );

      final resolved = <String, bool>{};
      if (status.inGame) {
        final coreCats = {
          for (final c in mapData.categories)
            if (c.defaultOn) c.id,
        };
        for (final item in mapData.items) {
          if (!coreCats.contains(item.cat)) continue;
          final value = status.resolve(item);
          if (value != null) {
            resolved[item.id] = value;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _autoStatus = resolved;
        _gameStatusLoaded = true;
        _gameStatusInGame = status.inGame;
        _refreshingStatus = false;
        _gameStatusError = status.inGame ? null : '未进入游戏存档';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _autoStatus = {};
        _gameStatusLoaded = false;
        _gameStatusInGame = false;
        _refreshingStatus = false;
        _gameStatusError = '未连接游戏，使用手动标记';
      });
    }
  }

  void _startPlayerPolling() {
    _playerTimer?.cancel();
    unawaited(_pollPlayer());
    _playerTimer = Timer.periodic(
      _playerPollInterval,
      (_) => unawaited(_pollPlayer()),
    );
  }

  Future<void> _pollPlayer() async {
    final data = _data;
    if (!mounted || data == null || _playerPolling) return;
    _playerPolling = true;
    try {
      final res = await widget.api.player();
      if (!mounted) return;
      Offset? next;
      if (res['available'] == true && res['mapValid'] == true) {
        final rawX = res.doubleOf('mapX');
        final rawY = res.doubleOf('mapY');
        final group = res.stringOf('group');
        final room = res.stringOf('room');
        final mapped = data.mapGameToCanvas(
          rawX,
          rawY,
          group: group,
          room: room,
        );
        // Hide positions outside the project map instead of drawing off-map.
        if (data.mapRect.inflate(2.0).contains(mapped)) {
          next = mapped;
        }
      }
      if (!mounted) return;
      setState(() => _playerPosition = next);
      if (_followPlayer && next != null) {
        _canvasKey.currentState?.panTo(next);
      }
    } catch (_) {
      if (!mounted) return;
      if (_playerPosition != null) {
        setState(() => _playerPosition = null);
      }
    } finally {
      _playerPolling = false;
    }
  }

  void _centerOnPlayer() {
    final pos = _playerPosition;
    if (pos == null) return;
    _canvasKey.currentState?.centerOn(pos);
  }

  void _toggleFollowPlayer() {
    if (_followPlayer) {
      setState(() => _followPlayer = false);
      return;
    }
    final pos = _playerPosition;
    if (pos == null) return;
    setState(() => _followPlayer = true);
    _canvasKey.currentState?.centerOn(pos);
  }

  bool _isCollected(MapItem item) {
    final auto = _autoStatus[item.id];
    if (auto != null) return auto;
    return _done.contains(item.id);
  }

  Set<String> _effectiveDone(MapData data) {
    final result = <String>{};
    for (final item in data.items) {
      if (_isCollected(item)) {
        result.add(item.id);
      }
    }
    return result;
  }

  void _saveProgress() {
    unawaited(MapStore.save(
      done: _done,
      enabledCats: _enabledCats,
      hideDone: _hideDone,
    ));
  }

  void _toggleCategory(String id) {
    setState(() {
      if (_enabledCats.contains(id)) {
        _enabledCats.remove(id);
      } else {
        _enabledCats.add(id);
      }
    });
    _saveProgress();
  }

  void _setEnabled(Set<String> cats) {
    setState(() => _enabledCats = cats);
    _saveProgress();
  }

  void _toggleDone(String id) {
    // Exact game status is authoritative; only manual/aggregate items can be
    // toggled by hand.
    if (_autoStatus.containsKey(id)) return;
    setState(() {
      if (_done.contains(id)) {
        _done.remove(id);
      } else {
        _done.add(id);
      }
    });
    _saveProgress();
  }

  void _setHideDone(bool value) {
    setState(() => _hideDone = value);
    _saveProgress();
  }

  Future<void> _clearDone() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: SilkColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: SilkColors.border),
        ),
        title: const Text('清空手动标记'),
        content: const Text('只会清除地图页保存的手动标记，不会影响游戏存档或游戏内自动状态。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _done = {});
    _saveProgress();
  }

  int _shownCount(MapData data) {
    final q = _query.trim().toLowerCase();
    var count = 0;
    for (final item in data.items) {
      if (!_enabledCats.contains(item.cat)) continue;
      if (_hideDone && _isCollected(item)) continue;
      if (q.isNotEmpty && !item.haystack.contains(q)) continue;
      count++;
    }
    return count;
  }

  List<_MapGroup> _groups(MapData data) {
    final groups = <_MapGroup>[];
    for (final category in data.categories) {
      _MapGroup? group;
      for (final g in groups) {
        if (g.id == category.group) {
          group = g;
          break;
        }
      }
      if (group == null) {
        group = _MapGroup(
          id: category.group,
          name: category.groupName,
          defaultOn: category.defaultOn,
        );
        groups.add(group);
      }
      group.categories.add(category);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ColoredBox(
        color: Color(0xFF0B0D12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null || _data == null) {
      return ColoredBox(
        color: const Color(0xFF0B0D12),
        child: Center(
          child: Text(
            '地图数据加载失败：${_error ?? '未知错误'}',
            style: const TextStyle(color: SilkColors.crimson),
          ),
        ),
      );
    }

    final data = _data!;
    final selected = _selectedId != null ? data.itemById[_selectedId] : null;
    final effectiveDone = _effectiveDone(data);

    return ColoredBox(
      color: const Color(0xFF0B0D12),
      child: Row(
        children: [
          if (_panelOpen) _buildPanel(data, effectiveDone),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  children: [
                    Positioned.fill(
                      child: MapCanvas(
                        key: _canvasKey,
                        data: data,
                        mapImage: _mapImage,
                        icons: _icons,
                        enabledCats: _enabledCats,
                        done: effectiveDone,
                        hideDone: _hideDone,
                        query: _query,
                        selectedId: _selectedId,
                        onSelect: (id) => setState(() => _selectedId = id),
                        onToggleDone: _toggleDone,
                        onBackgroundTap: () => setState(() => _selectedId = null),
                        playerPosition: _playerPosition,
                        playerIcon: _playerIcon,
                        onUserPan: () {
                          if (_followPlayer) {
                            setState(() => _followPlayer = false);
                          }
                        },
                      ),
                    ),
                    if (_mapImage == null && !_mapImageFailed)
                      const Positioned.fill(
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    if (_mapImageFailed)
                      const Positioned(
                        top: 16,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Text(
                            '地图图片加载失败',
                            style: TextStyle(color: SilkColors.crimson),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 12,
                      left: 12,
                      child: _overlayButton(
                        icon: _panelOpen
                            ? Icons.menu_open_rounded
                            : Icons.menu_rounded,
                        tooltip: '展开 / 收起筛选面板',
                        onTap: () => setState(() => _panelOpen = !_panelOpen),
                      ),
                    ),
                    Positioned(
                      right: 14,
                      bottom: 20,
                      child: Column(
                        children: [
                          _overlayButton(
                            icon: Icons.my_location_rounded,
                            tooltip: _playerPosition == null
                                ? '玩家位置不可用'
                                : '居中到玩家位置',
                            onTap: _playerPosition == null
                                ? null
                                : _centerOnPlayer,
                          ),
                          const SizedBox(height: 6),
                          _overlayButton(
                            icon: Icons.gps_fixed_rounded,
                            tooltip: _followPlayer
                                ? '跟随玩家（已开启，点击关闭）'
                                : '跟随玩家',
                            active: _followPlayer,
                            onTap: (_followPlayer || _playerPosition != null)
                                ? _toggleFollowPlayer
                                : null,
                          ),
                          const SizedBox(height: 10),
                          _overlayButton(
                            icon: Icons.add_rounded,
                            tooltip: '放大',
                            onTap: () =>
                                _canvasKey.currentState?.zoomBy(1 / 1.35),
                          ),
                          const SizedBox(height: 6),
                          _overlayButton(
                            icon: Icons.remove_rounded,
                            tooltip: '缩小',
                            onTap: () =>
                                _canvasKey.currentState?.zoomBy(1.35),
                          ),
                          const SizedBox(height: 6),
                          _overlayButton(
                            icon: Icons.center_focus_strong_rounded,
                            tooltip: '重置视图',
                            onTap: () =>
                                _canvasKey.currentState?.resetView(),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 16,
                      child: Center(child: _hintPill()),
                    ),
                    if (selected != null)
                      Positioned(
                        top: 12,
                        right: 12,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: 330,
                            maxHeight: constraints.maxHeight - 24,
                          ),
                          child: _buildInfoCard(selected),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanel(MapData data, Set<String> effectiveDone) {
    final groups = _groups(data);
    final allCategories = data.allCategoryIds.toSet();
    final coreCategories = data.coreCategoryIds.toSet();
    final doneByCat = <String, int>{};
    for (final item in data.items) {
      if (effectiveDone.contains(item.id)) {
        doneByCat[item.cat] = (doneByCat[item.cat] ?? 0) + 1;
      }
    }

    final isCorePreset = _setEquals(_enabledCats, coreCategories);
    final isAllPreset = _setEquals(_enabledCats, allCategories);
    final isNonePreset = _enabledCats.isEmpty;

    return Container(
      width: _panelWidth,
      decoration: const BoxDecoration(
        color: Color(0xFF10141D),
        border: Border(right: BorderSide(color: SilkColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '丝之歌收集品地图',
                  style: TextStyle(
                    color: Color(0xFFF1DCAE),
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '全地图 · ${data.items.length} 个点位 · ${data.categories.length} 类',
                  style: const TextStyle(
                    color: SilkColors.textDim,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: SilkColors.border),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _searchField(),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '显示 ${_shownCount(data)} / ${data.items.length}',
                        style: const TextStyle(
                          color: SilkColors.textDim,
                          fontSize: 11.5,
                        ),
                      ),
                      Text(
                        '已收集 ${effectiveDone.length}',
                        style: const TextStyle(
                          color: SilkColors.textDim,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _quickButton(
                          '仅收集品',
                          active: isCorePreset,
                          onTap: () => _setEnabled(coreCategories),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _quickButton(
                          '全选',
                          active: isAllPreset,
                          onTap: () => _setEnabled(allCategories),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _quickButton(
                          '清空',
                          active: isNonePreset,
                          onTap: () => _setEnabled({}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _refreshingStatus
                        ? null
                        : () => _refreshGameStatus(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      side: const BorderSide(color: SilkColors.border),
                      foregroundColor: SilkColors.text,
                    ),
                    icon: _refreshingStatus
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 16),
                    label: Text(
                      _autoStatus.isEmpty
                          ? '同步游戏状态'
                          : '同步游戏状态（自动 ${_autoStatus.length} 项）',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  if (_gameStatusLoaded && _gameStatusInGame)
                    const Padding(
                      padding: EdgeInsets.only(top: 5),
                      child: Text(
                        '精确点位已按游戏存档自动标记；聚合类仍使用手动标记。',
                        style: TextStyle(
                          color: SilkColors.textDim,
                          fontSize: 10.5,
                          height: 1.35,
                        ),
                      ),
                    )
                  else if (_gameStatusError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        _gameStatusError!,
                        style: const TextStyle(
                          color: SilkColors.textDim,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  for (final group in groups) _buildGroup(group, doneByCat),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: Checkbox(
                          value: _hideDone,
                          onChanged: (v) => _setHideDone(v ?? false),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        '隐藏已收集',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _done.isEmpty ? null : _clearDone,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 30),
                        foregroundColor: SilkColors.textDim,
                      ),
                      child: const Text(
                        '清空手动标记',
                        style: TextStyle(
                          fontSize: 11.5,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: const BoxDecoration(
              color: Color(0xFF0D1118),
              border: Border(top: BorderSide(color: SilkColors.border)),
            ),
            child: const Text(
              '数据与图标整理自 SilksongCompletionMap（MIT）· 地图原画、图标及游戏名称版权归 Team Cherry 所有 · 非官方同人作品',
              style: TextStyle(
                color: Color(0xFF7D8698),
                fontSize: 9.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _setEquals(Set<String> a, Set<String> b) {
    if (a.length != b.length) return false;
    for (final v in a) {
      if (!b.contains(v)) return false;
    }
    return true;
  }

  Widget _searchField() {
    return TextField(
      controller: _searchController,
      onChanged: (value) => setState(() => _query = value),
      style: const TextStyle(fontSize: 12.5),
      decoration: InputDecoration(
        isDense: true,
        hintText: '搜索物品、区域或分类…',
        hintStyle: const TextStyle(color: SilkColors.textDim, fontSize: 12),
        prefixIcon: const Icon(Icons.search_rounded, size: 17),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded, size: 16),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
              ),
        filled: true,
        fillColor: const Color(0xFF0D1119),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: SilkColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: SilkColors.gold),
        ),
      ),
    );
  }

  Widget _quickButton(
    String label, {
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFF33301F)
              : const Color(0xFF1A2030),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? SilkColors.gold : SilkColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFFF1DCAE) : SilkColors.text,
            fontSize: 11.5,
          ),
        ),
      ),
    );
  }

  Widget _buildGroup(_MapGroup group, Map<String, int> doneByCat) {
    final collapsed = _collapsedGroups.contains(group.id);
    final total = group.categories.fold<int>(0, (sum, c) => sum + c.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () {
            setState(() {
              if (collapsed) {
                _collapsedGroups.remove(group.id);
              } else {
                _collapsedGroups.add(group.id);
              }
            });
          },
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
            child: Row(
              children: [
                Icon(
                  collapsed
                      ? Icons.chevron_right_rounded
                      : Icons.expand_more_rounded,
                  size: 16,
                  color: SilkColors.textDim,
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(
                    group.name,
                    style: const TextStyle(
                      color: Color(0xFFF1DCAE),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '共 $total 项',
                  style: const TextStyle(
                    color: SilkColors.textDim,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!collapsed)
          for (final category in group.categories)
            _buildCategoryRow(
              category,
              doneByCat[category.id] ?? 0,
            ),
      ],
    );
  }

  Widget _buildCategoryRow(MapCategory category, int doneCount) {
    final enabled = _enabledCats.contains(category.id);
    final ratio = category.count > 0 ? doneCount / category.count : 0.0;
    return InkWell(
      onTap: () => _toggleCategory(category.id),
      borderRadius: BorderRadius.circular(7),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: Checkbox(
                    value: enabled,
                    onChanged: (_) => _toggleCategory(category.id),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(width: 4),
                Opacity(
                  opacity: enabled ? 1 : 0.35,
                  child: category.icon != null
                      ? Image.asset(
                          category.icon!,
                          width: 22,
                          height: 22,
                          errorBuilder: (_, _, _) => const SizedBox(
                            width: 22,
                            height: 22,
                          ),
                        )
                      : const SizedBox(width: 22, height: 22),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: enabled ? SilkColors.text : SilkColors.textDim,
                      fontSize: 12,
                    ),
                  ),
                ),
                Text(
                  '$doneCount/${category.count}',
                  style: TextStyle(
                    color: category.count > 0 && doneCount == category.count
                        ? SilkColors.green
                        : SilkColors.textDim,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 30, right: 2, top: 2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 2,
                  backgroundColor: const Color(0xFF222A3B),
                  valueColor: const AlwaysStoppedAnimation(SilkColors.gold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _overlayButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
    bool active = false,
  }) {
    final enabled = onTap != null;
    final foreground = active
        ? const Color(0xFF0B0D12)
        : enabled
        ? SilkColors.text
        : SilkColors.textDim.withValues(alpha: 0.35);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? SilkColors.gold : const Color(0xE012161F),
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: active ? SilkColors.gold : SilkColors.border,
              ),
            ),
            child: Icon(icon, size: 20, color: foreground),
          ),
        ),
      ),
    );
  }

  Widget _hintPill() {
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xB80C0F16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0x0FFFFFFF)),
        ),
        child: const Text(
          '滚轮缩放 · 拖拽平移 · 点击图标查看详情 · 双击标记已收集',
          style: TextStyle(color: SilkColors.textDim, fontSize: 11),
        ),
      ),
    );
  }

  static const _lureNames = <int, String>{
    1: '熔岩饵',
    2: '蓝血饵',
  };

  Widget _buildInfoCard(MapItem item) {
    final auto = _autoStatus[item.id];
    final isDone = auto ?? _done.contains(item.id);
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xF511151E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SilkColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x8C000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (item.icon != null)
                  Image.asset(
                    item.icon!,
                    width: 40,
                    height: 40,
                    errorBuilder: (_, _, _) =>
                        const SizedBox(width: 40, height: 40),
                  ),
                if (item.icon != null) const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.name,
                    style: const TextStyle(
                      color: Color(0xFFF1DCAE),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${item.catName} · ${item.area}',
              style: const TextStyle(
                color: SilkColors.textDim,
                fontSize: 11.5,
              ),
            ),
            if (item.fish.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                '可钓获的水生虫',
                style: TextStyle(
                  color: SilkColors.gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              for (final fish in item.fish) _fishRow(fish),
            ],
            if (item.tips.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                '获取方法 / 提示',
                style: TextStyle(
                  color: SilkColors.gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              for (final tip in item.tips)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '• ',
                        style: TextStyle(color: SilkColors.textDim),
                      ),
                      Expanded(
                        child: Text(
                          tip,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            if (item.fish.isEmpty && item.tips.isEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                '暂无额外说明，请在地图上查看位置。',
                style: TextStyle(
                  color: SilkColors.textDim,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: auto != null
                      ? Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: auto
                                ? const Color(0xFF223326)
                                : const Color(0xFF1A2030),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: auto
                                  ? const Color(0xFF4F8A63)
                                  : SilkColors.border,
                            ),
                          ),
                          child: Text(
                            auto
                                ? '✓ 游戏内已收集（自动）'
                                : '游戏内未收集（自动）',
                            style: TextStyle(
                              fontSize: 12,
                              color: auto
                                  ? SilkColors.green
                                  : SilkColors.textDim,
                            ),
                          ),
                        )
                      : OutlinedButton(
                          onPressed: () => _toggleDone(item.id),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            foregroundColor: isDone
                                ? SilkColors.green
                                : SilkColors.text,
                            backgroundColor: isDone
                                ? const Color(0xFF223326)
                                : null,
                            side: BorderSide(
                              color: isDone
                                  ? const Color(0xFF4F8A63)
                                  : SilkColors.border,
                            ),
                          ),
                          child: Text(
                            isDone ? '✓ 已收集（点击取消）' : '标记为已收集',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                ),
                const SizedBox(width: 6),
                _infoButton(
                  '居中',
                  onTap: () {
                    final data = _data;
                    if (data == null) return;
                    if (_followPlayer) {
                      setState(() => _followPlayer = false);
                    }
                    _canvasKey.currentState?.focusOn(item);
                  },
                ),
                const SizedBox(width: 6),
                _infoButton(
                  '关闭',
                  onTap: () => setState(() => _selectedId = null),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _fishRow(MapFish fish) {
    final lure = fish.lure != null ? _lureNames[fish.lure] : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          if (fish.icon != null)
            Image.asset(
              fish.icon!,
              width: 22,
              height: 22,
              errorBuilder: (_, _, _) => const SizedBox(width: 22, height: 22),
            ),
          if (fish.icon != null) const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(fish.name, style: const TextStyle(fontSize: 12)),
                if (lure != null)
                  Text(
                    '需要$lure',
                    style: const TextStyle(
                      color: SilkColors.textDim,
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
          ),
          if (fish.pct != null)
            Text(
              '${fish.pct!.toStringAsFixed(fish.pct == fish.pct!.roundToDouble() ? 0 : 1)}%',
              style: const TextStyle(
                color: Color(0xFFF1DCAE),
                fontSize: 11.5,
                fontFeatures: [ui.FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoButton(String label, {required VoidCallback onTap}) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(0, 38),
        side: const BorderSide(color: SilkColors.border),
        foregroundColor: SilkColors.text,
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
}

class _MapGroup {
  _MapGroup({
    required this.id,
    required this.name,
    required this.defaultOn,
  });

  final String id;
  final String name;
  final bool defaultOn;
  final List<MapCategory> categories = [];
}
