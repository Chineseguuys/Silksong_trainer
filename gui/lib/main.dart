import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'api.dart';
import 'map/map_page.dart';
import 'theme.dart';
import 'widgets.dart';

void main() {
  runApp(const TrainerApp());
}

class TrainerApp extends StatelessWidget {
  const TrainerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '丝之歌修改器',
      debugShowCheckedModeBanner: false,
      theme: buildSilkTheme(),
      home: const TrainerHome(),
    );
  }
}

class TrainerHome extends StatefulWidget {
  const TrainerHome({super.key});

  @override
  State<TrainerHome> createState() => _TrainerHomeState();
}

class _TrainerHomeState extends State<TrainerHome> {
  final TrainerApi _api = TrainerApi(
    port: int.tryParse(Platform.environment['SILK_API_PORT'] ?? '') ?? 8765,
  );
  Timer? _timer;

  Map<String, dynamic> _state = const {};
  bool _online = false;
  bool _polling = false;
  String? _error;
  int _page = int.tryParse(Platform.environment['SILK_PAGE'] ?? '') ?? 0;

  List<Map<String, dynamic>> _tools = const [];
  bool _toolsLoading = false;
  bool _showLockedTools = false;
  String _toolType = '全部';
  String _toolQuery = '';
  final TextEditingController _toolSearchController = TextEditingController();

  Map<String, dynamic>? _fleaData;
  List<Map<String, dynamic>> _collectibles = const [];
  List<Map<String, dynamic>> _sceneCollectibles = const [];
  bool _collectLoading = false;
  String _collectFilter = '全部';
  String _collectQuery = '';
  final TextEditingController _collectSearchController =
      TextEditingController();

  static const _nav = <(IconData, String, String)>[
    (Icons.dashboard_outlined, '总览', '状态与快捷操作'),
    (Icons.tune_rounded, '数值', '生命 · 丝线 · 货币'),
    (Icons.diamond_outlined, '饰品', '不占槽位被动生效'),
    (Icons.collections_bookmark_outlined, '收集品', '跳蚤标记 · 收集状态'),
    (Icons.map_outlined, '地图', '全收集品互动地图'),
    (Icons.auto_awesome_outlined, '技能', '能力与升级'),
    (Icons.bolt_outlined, '作弊', '无敌 · 秒杀 · 变速'),
    (Icons.info_outline_rounded, '关于', '安装与说明'),
  ];

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _toolSearchController.dispose();
    _collectSearchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // State helpers
  // ---------------------------------------------------------------------------

  int _i(String key) => _state.intOf(key);

  Map<String, dynamic> get _cheats => _state.mapOf('cheats');
  Map<String, dynamic> get _skills => _state.mapOf('skills');
  bool get _inGame => _state.boolOf('inGame');
  bool get _playerLoaded => _state.boolOf('playerLoaded');

  Future<void> _refresh() async {
    if (_polling) return;
    _polling = true;
    try {
      final next = await _api.state();
      if (!mounted) return;
      setState(() {
        _state = next;
        _online = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _online = false;
        _error = e.toString();
      });
    } finally {
      _polling = false;
    }
  }

  Future<void> _refreshTools() async {
    if (_toolsLoading || !_online || !_inGame) return;
    _toolsLoading = true;
    try {
      final result = await _api.tools();
      final raw = result['tools'];
      final list = raw is List
          ? raw.whereType<Map<String, dynamic>>().toList(growable: false)
          : const <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() => _tools = list);
    } catch (_) {
      // The connection banner already reports backend problems.
    } finally {
      _toolsLoading = false;
    }
  }

  Future<void> _setTool(String name, bool enabled) async {
    setState(() {
      _tools = [
        for (final tool in _tools)
          if (tool.stringOf('name') == name)
            {...tool, 'forced': enabled}
          else
            tool,
      ];
    });

    try {
      final result = await _api.setTool(name, enabled);
      if (result['ok'] != true) {
        throw Exception(result['error'] ?? '操作失败');
      }
    } catch (e) {
      if (mounted) _toast(_shortError(e), error: true);
    }

    await _refreshTools();
  }

  Future<void> _refreshCollectibles() async {
    if (_collectLoading || !_online || !_inGame) return;
    _collectLoading = true;
    try {
      final results = await Future.wait([
        _api.fleas(),
        _api.collectibles(),
        _api.sceneCollectibles(),
      ]);
      if (!mounted) return;
      final rawItems = results[1]['items'];
      final rawScene = results[2]['items'];
      setState(() {
        _fleaData = results[0];
        _collectibles = rawItems is List
            ? rawItems
                .whereType<Map<String, dynamic>>()
                .toList(growable: false)
            : const <Map<String, dynamic>>[];
        _sceneCollectibles = rawScene is List
            ? rawScene
                .whereType<Map<String, dynamic>>()
                .toList(growable: false)
            : const <Map<String, dynamic>>[];
      });
    } catch (_) {
      // The connection banner reports backend problems.
    } finally {
      _collectLoading = false;
    }
  }

  Future<void> _setFleaPins(bool enabled) async {
    try {
      final result = await _api.setFleaPins(enabled);
      if (result['ok'] != true) {
        throw Exception(result['error'] ?? '操作失败');
      }
      if (mounted) {
        _toast(enabled ? '已解锁全部跳蚤地图标记' : '已关闭全部跳蚤地图标记');
      }
    } catch (e) {
      if (mounted) _toast(_shortError(e), error: true);
    }

    await _refreshCollectibles();
  }

  Future<void> _clearForcedTools() async {
    try {
      final result = await _api.clearForcedTools();
      if (result['ok'] != true) {
        throw Exception(result['error'] ?? '操作失败');
      }
      if (mounted) _toast('已清除全部强制饰品');
    } catch (e) {
      if (mounted) _toast(_shortError(e), error: true);
    }

    await _refreshTools();
  }

  String _shortError(Object e) {
    final text = e.toString().replaceFirst('Exception: ', '');
    return text.length > 120 ? '${text.substring(0, 120)}…' : text;
  }

  void _toast(String message, {bool error = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline : Icons.check_circle_outline,
              size: 18,
              color: error ? SilkColors.crimson : SilkColors.green,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        duration: Duration(seconds: error ? 4 : 2),
      ),
    );
  }

  Future<void> _setField(
    String field,
    Object value, {
    String? success,
  }) async {
    try {
      final result = await _api.setField(field, value);
      if (result['ok'] != true) {
        throw Exception(result['error'] ?? '操作失败');
      }
      if (success != null && mounted) _toast(success);
      await _refresh();
    } catch (e) {
      if (mounted) _toast(_shortError(e), error: true);
    }
  }

  Future<void> _runAction(String name, String label) async {
    try {
      final result = await _api.action(name);
      if (result['ok'] != true) {
        throw Exception(result['error'] ?? '操作失败');
      }
      if (mounted) _toast('$label 完成');
      await _refresh();
    } catch (e) {
      if (mounted) _toast(_shortError(e), error: true);
    }
  }

  Future<void> _toggleCheat(String name, bool value) async {
    final optimistic = Map<String, dynamic>.from(_cheats);
    optimistic[name] = value;
    setState(() => _state = {..._state, 'cheats': optimistic});
    try {
      final result = await _api.setCheat(name, value);
      if (result['ok'] != true) {
        throw Exception(result['error'] ?? '操作失败');
      }
    } catch (e) {
      if (mounted) _toast(_shortError(e), error: true);
      await _refresh();
    }
  }

  Future<void> _toggleSkill(String name, bool value) async {
    final optimistic = Map<String, dynamic>.from(_skills);
    optimistic[name] = value;
    setState(() => _state = {..._state, 'skills': optimistic});
    try {
      final result = await _api.setField(name, value ? 1 : 0);
      if (result['ok'] != true) {
        throw Exception(result['error'] ?? '操作失败');
      }
    } catch (e) {
      if (mounted) _toast(_shortError(e), error: true);
      await _refresh();
    }
  }

  Future<void> _confirmThen(
    String title,
    String message,
    Future<void> Function() action,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: SilkColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: SilkColors.border),
        ),
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (ok == true) await action();
  }

  String _fmtTime(num seconds) {
    final d = Duration(seconds: seconds.round());
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  // ---------------------------------------------------------------------------
  // Shell
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          _sidebar(),
          Expanded(
            child: Column(
              children: [
                _topBar(),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _page == 4
                        ? MapPage(key: const ValueKey('map-page'), api: _api)
                        : SingleChildScrollView(
                            key: ValueKey(_page),
                            padding: const EdgeInsets.fromLTRB(26, 18, 26, 32),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 1120),
                                child: _pageBody(),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sidebar() {
    return Container(
      width: 224,
      decoration: const BoxDecoration(
        color: SilkColors.sidebar,
        border: Border(right: BorderSide(color: SilkColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: SilkColors.goldDim),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        SilkColors.gold.withValues(alpha: 0.25),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: const Icon(
                    Icons.gesture_rounded,
                    color: SilkColors.gold,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SILKSONG',
                      style: TextStyle(
                        letterSpacing: 2.4,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: SilkColors.text,
                      ),
                    ),
                    Text(
                      'TRAINER',
                      style: TextStyle(
                        letterSpacing: 3.4,
                        fontSize: 10,
                        color: SilkColors.goldDim,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: SilkColors.border),
          const SizedBox(height: 10),
          for (var i = 0; i < _nav.length; i++) _navItem(i),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _connectionDot(),
                const SizedBox(height: 10),
                Text(
                  _api.baseUrl,
                  style: const TextStyle(
                    color: SilkColors.textDim,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'v0.1.0 · BepInEx 6',
                  style: TextStyle(color: SilkColors.textDim, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _navItem(int index) {
    final selected = _page == index;
    final item = _nav[index];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: InkWell(
        onTap: () {
          setState(() => _page = index);
          if (index == 2 && _inGame) _refreshTools();
          if (index == 3 && _inGame) _refreshCollectibles();
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? SilkColors.gold.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? SilkColors.gold.withValues(alpha: 0.28)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                item.$1,
                size: 19,
                color: selected ? SilkColors.gold : SilkColors.textDim,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.$2,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: selected ? SilkColors.text : SilkColors.textDim,
                      ),
                    ),
                    Text(
                      item.$3,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: selected
                            ? SilkColors.textDim
                            : SilkColors.textDim.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _connectionDot() {
    final color = _online ? SilkColors.green : SilkColors.crimson;
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.6),
                blurRadius: 6,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _online ? '后端已连接' : '后端未连接',
          style: TextStyle(
            color: color,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _topBar() {
    final scene = _state.stringOf('scene');
    final location = scene.isEmpty ? '未进入场景' : scene;
    final mode = _inGame
        ? '游戏中'
        : _playerLoaded
        ? '已载入数据'
        : '主菜单';

    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 26),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SilkColors.border)),
      ),
      child: Row(
        children: [
          const Text(
            '丝之歌 · 修改器',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 14),
          _pill(
            _online ? mode : '离线',
            _online ? SilkColors.green : SilkColors.crimson,
          ),
          const SizedBox(width: 16),
          Icon(Icons.place_outlined,
              size: 15, color: SilkColors.textDim.withValues(alpha: 0.8)),
          const SizedBox(width: 5),
          Text(
            location,
            style: const TextStyle(color: SilkColors.textDim, fontSize: 12),
          ),
          const Spacer(),
          if (_state.isNotEmpty)
            Text(
              '游戏时长 ${_fmtTime(_state.doubleOf('playTime'))}',
              style: const TextStyle(color: SilkColors.textDim, fontSize: 12),
            ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: '刷新',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded, size: 19),
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 11.5),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Pages
  // ---------------------------------------------------------------------------

  Widget _pageBody() {
    switch (_page) {
      case 0:
        return _overviewPage();
      case 1:
        return _valuesPage();
      case 2:
        return _toolsPage();
      case 3:
        return _collectiblesPage();
      case 4:
        return const SizedBox.shrink();
      case 5:
        return _skillsPage();
      case 6:
        return _cheatsPage();
      default:
        return _aboutPage();
    }
  }

  Widget _pageTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: SilkColors.textDim, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _overviewPage() {
    final health = _i('health');
    final maxHealth = _i('maxHealth');
    final silk = _i('silk');
    final silkMax = _i('silkCurrentMax');
    final geo = _i('geo');

    final activeCheats = <String>[
      if (_cheats.boolOf('godMode')) '无敌',
      if (_cheats.boolOf('preventDeath')) '防死亡',
      if (_cheats.boolOf('infiniteHealth')) '无限生命',
      if (_cheats.boolOf('infiniteSilk')) '无限丝线',
      if (_cheats.boolOf('oneHitKill')) '一击必杀',
      if (_cheats.boolOf('infiniteAirJump')) '无限跳跃',
      if ((_cheats.doubleOf('gameSpeed') - 1).abs() > 0.01)
        '${(_cheats.doubleOf('gameSpeed') * 100).round()}% 速度',
      if (_cheats.intOf('silkGainPercent', 100) != 100)
        '丝线收益 ${_cheats.intOf('silkGainPercent', 100)}%',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageTitle('总览', '实时读取游戏内数值，所有修改立即写入当前存档'),
        if (!_online)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: NoticeBanner(
              icon: Icons.link_off_rounded,
              title: '未连接游戏后端',
              message: _error == null
                  ? '请先通过 Steam 启动游戏（启动项需设置为 ./run_bepinex.sh %command%），'
                        '进入游戏后本程序会自动连接 127.0.0.1:8765。'
                  : '请确认游戏已启动，且 Steam 启动项为 ./run_bepinex.sh %command%。'
                        '最近错误：${_shortError(_error!)}',
              color: SilkColors.crimson,
            ),
          )
        else if (!_inGame)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: NoticeBanner(
              icon: Icons.hourglass_empty_rounded,
              title: '后端已连接，等待进入存档',
              message: '当前位于主菜单。选择一个存档进入游戏后，生命、丝线、念珠等数值即可读取和修改。',
            ),
          ),
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: '生命 MASKS',
                value: '$health / $maxHealth',
                caption: '当前生命 / 生命上限',
                icon: Icons.favorite_border_rounded,
                accent: SilkColors.crimson,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: StatTile(
                label: '丝线 SILK',
                value: '$silk / $silkMax',
                caption: '当前丝线 / 丝线上限',
                icon: Icons.gesture_rounded,
                accent: SilkColors.thread,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: StatTile(
                label: '念珠 ROSARIES',
                value: '$geo',
                caption: '货币 · 可在「数值」页修改',
                icon: Icons.circle_outlined,
                accent: SilkColors.gold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '快捷操作',
          subtitle: '常用的一键修改',
          icon: Icons.flash_on_outlined,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: _inGame ? () => _runAction('heal', '回满生命') : null,
                icon: const Icon(Icons.favorite_rounded, size: 17),
                label: const Text('回满生命'),
              ),
              OutlinedButton.icon(
                onPressed:
                    _inGame ? () => _runAction('refillSilk', '回满丝线') : null,
                icon: const Icon(Icons.gesture_rounded, size: 17),
                label: const Text('回满丝线'),
              ),
              OutlinedButton.icon(
                onPressed:
                    _inGame ? () => _runAction('refillAll', '全部回满') : null,
                icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                label: const Text('全部回满'),
              ),
              OutlinedButton.icon(
                onPressed: _inGame
                    ? () => _runAction('giveAllSkills', '解锁全部技能')
                    : null,
                icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                label: const Text('解锁全部技能'),
              ),
              OutlinedButton.icon(
                onPressed: () => _confirmThen(
                  '重置作弊',
                  '关闭所有作弊开关并把游戏速度恢复到 100%。',
                  () => _runAction('resetAll', '重置作弊'),
                ),
                icon: const Icon(Icons.restart_alt_rounded, size: 17),
                label: const Text('重置作弊'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '当前生效的作弊',
          subtitle: activeCheats.isEmpty ? '没有开启任何作弊' : activeCheats.join(' · '),
          icon: Icons.shield_outlined,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (activeCheats.isEmpty)
                const Text(
                  '前往「作弊」页开启无敌、一击必杀、游戏速度等功能。',
                  style: TextStyle(color: SilkColors.textDim, fontSize: 12.5),
                )
              else
                for (final name in activeCheats)
                  _pill(name, SilkColors.gold),
            ],
          ),
        ),
      ],
    );
  }

  Widget _valuesPage() {
    final health = _i('health');
    final maxHealth = _i('maxHealth');
    final silk = _i('silk');
    final silkMax = _i('silkMax');
    final silkCurrentMax = _i('silkCurrentMax');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageTitle('数值', '直接编辑 PlayerData —— 修改会写入当前存档'),
        SectionCard(
          title: '生命',
          subtitle: '生命上限会同步更新 HUD 面具数量',
          icon: Icons.favorite_outline_rounded,
          child: Column(
            children: [
              ValueSlider(
                label: '当前生命',
                value: health,
                min: 0,
                max: maxHealth < 1 ? 1 : maxHealth,
                onCommit: (v) => _setField('health', v),
              ),
              const SizedBox(height: 4),
              StepperRow(
                label: '生命上限',
                hint: '游戏正常上限为 10，修改器允许到 20',
                value: maxHealth,
                min: 1,
                max: 20,
                onChanged: (v) => _setField('maxHealth', v),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _inGame ? () => _runAction('heal', '回满生命') : null,
                  icon: const Icon(Icons.healing_rounded, size: 17),
                  label: const Text('回满生命'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '丝线',
          subtitle: '丝线上限对应线轴格数',
          icon: Icons.gesture_rounded,
          child: Column(
            children: [
              ValueSlider(
                label: '当前丝线',
                value: silk,
                min: 0,
                max: silkCurrentMax < 1 ? 1 : silkCurrentMax,
                onCommit: (v) => _setField('silk', v),
              ),
              const SizedBox(height: 4),
              StepperRow(
                label: '丝线上限',
                hint: '游戏正常上限为 18；设到 9 以上会自动解除线轴损坏',
                value: silkMax,
                min: 1,
                max: 18,
                onChanged: (v) => _setField('silkMax', v),
              ),
              StepperRow(
                label: '丝线之心',
                hint: '自动回复丝线的速度等级',
                value: _i('silkRegenMax'),
                min: 0,
                max: 10,
                onChanged: (v) => _setField('silkRegenMax', v),
              ),
              const SizedBox(height: 6),
              ToggleTile(
                title: '线轴损坏',
                subtitle: '损坏时当前丝线上限固定为 9，关闭即可使用完整上限',
                value: _state.boolOf('silkSpoolBroken'),
                onChanged: (v) => _setField('silkSpoolBroken', v ? 1 : 0),
                icon: Icons.link_off_rounded,
                danger: true,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed:
                      _inGame ? () => _runAction('refillSilk', '回满丝线') : null,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                  label: const Text('回满丝线'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '货币',
          subtitle: '念珠（Rosaries）与甲壳碎片（Shell Shards）',
          icon: Icons.paid_outlined,
          child: Column(
            children: [
              NumberSetter(
                label: '念珠',
                value: _i('geo'),
                onSet: (v) => _setField('geo', v),
              ),
              const SizedBox(height: 8),
              NumberSetter(
                label: '甲壳碎片',
                value: _i('shellShards'),
                onSet: (v) => _setField('shellShards', v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '升级',
          subtitle: '针、工具套件与工具袋',
          icon: Icons.upgrade_rounded,
          child: Column(
            children: [
              StepperRow(
                label: '针升级',
                hint: '0 为初始针，4 为最高级',
                value: _i('nailUpgrades'),
                min: 0,
                max: 4,
                onChanged: (v) => _setField('nailUpgrades', v),
              ),
              StepperRow(
                label: '工具套件',
                value: _i('toolKitUpgrades'),
                min: 0,
                max: 4,
                onChanged: (v) => _setField('toolKitUpgrades', v),
              ),
              StepperRow(
                label: '工具袋',
                value: _i('toolPouchUpgrades'),
                min: 0,
                max: 4,
                onChanged: (v) => _setField('toolPouchUpgrades', v),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '当前面板针伤害：${_i('nailDamage')}（额外加成请在「作弊」页调整）',
                  style: const TextStyle(
                    color: SilkColors.textDim,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _toolsPage() {
    final filtered = _tools.where((tool) {
      final unlocked = tool.boolOf('unlocked');
      if (!_showLockedTools && !unlocked) return false;
      if (_toolType != '全部' && tool.stringOf('type') != _toolType) return false;
      final query = _toolQuery.trim().toLowerCase();
      if (query.isEmpty) return true;
      return tool.stringOf('display').toLowerCase().contains(query) ||
          tool.stringOf('name').toLowerCase().contains(query);
    }).toList();

    final forcedCount = _tools.where((t) => t.boolOf('forced')).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageTitle('饰品', '让工具不占用纹章槽位也能生效；以罗盘为例，强制开启后地图会显示玩家位置'),
        const NoticeBanner(
          icon: Icons.diamond_outlined,
          title: '强制生效说明',
          message:
              '使用游戏内置的 ExtraToolEquips 机制，黄色被动工具（如罗盘）最安全。'
              '红/蓝工具缺少槽位与弹药上下文，可能出现异常行为。'
              '开关状态会写入存档，离开前可用「清除全部」恢复。',
        ),
        if (!_inGame)
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: NoticeBanner(
              icon: Icons.hourglass_empty_rounded,
              title: '等待进入存档',
              message: '工具列表由游戏内 ToolItemManager 提供，进入存档后即可读取与切换。',
            ),
          ),
        const SizedBox(height: 16),
        SectionCard(
          title: '筛选',
          icon: Icons.filter_list_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _toolTypeChip('全部', '全部'),
                  _toolTypeChip('Yellow', '黄色 · 被动'),
                  _toolTypeChip('Red', '红色 · 攻击'),
                  _toolTypeChip('Blue', '蓝色 · 工具'),
                  _toolTypeChip('Skill', '技能'),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 280,
                    child: TextField(
                      controller: _toolSearchController,
                      onChanged: (value) => setState(() => _toolQuery = value),
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        hintText: '搜索名称 / 内部 ID',
                        hintStyle: const TextStyle(
                          color: SilkColors.textDim,
                          fontSize: 12.5,
                        ),
                        filled: true,
                        fillColor: SilkColors.panelHigh,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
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
                    ),
                  ),
                  const SizedBox(width: 16),
                  Switch(
                    value: _showLockedTools,
                    onChanged: (value) =>
                        setState(() => _showLockedTools = value),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    '显示未解锁',
                    style: TextStyle(color: SilkColors.textDim, fontSize: 12.5),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '工具列表',
          subtitle: '${filtered.length} / ${_tools.length} 项 · 已强制 $forcedCount 项',
          icon: Icons.inventory_2_outlined,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: '刷新工具状态',
                onPressed: _inGame ? _refreshTools : null,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
              TextButton.icon(
                onPressed: forcedCount > 0
                    ? () => _confirmThen(
                          '清除全部强制饰品',
                          '移除本修改器添加的全部 ExtraToolEquips 条目，工具恢复为正常装备状态。',
                          _clearForcedTools,
                        )
                    : null,
                icon: const Icon(Icons.layers_clear_rounded, size: 17),
                label: const Text('清除全部'),
              ),
            ],
          ),
          child: _toolsLoading && _tools.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              : filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        '没有匹配的工具。进入存档后点击右上角刷新，或调整筛选条件。',
                        style: TextStyle(
                          color: SilkColors.textDim,
                          fontSize: 12.5,
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (final tool in filtered) _toolTile(tool),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _toolTypeChip(String value, String label) {
    final selected = _toolType == value;
    final color = value == '全部'
        ? SilkColors.gold
        : _toolTypeColor(value);
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _toolType = value),
      backgroundColor: SilkColors.panelHigh,
      selectedColor: color.withValues(alpha: 0.16),
      side: BorderSide(
        color: selected ? color.withValues(alpha: 0.5) : SilkColors.border,
      ),
      labelStyle: TextStyle(
        color: selected ? color : SilkColors.textDim,
        fontSize: 12,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      showCheckmark: false,
    );
  }

  Widget _toolTile(Map<String, dynamic> tool) {
    final name = tool.stringOf('name');
    final type = tool.stringOf('type');
    final color = _toolTypeColor(type);
    final equipped = tool.boolOf('equipped');
    final forced = tool.boolOf('forced');
    final active = tool.boolOf('active');
    final unlocked = tool.boolOf('unlocked');

    final status = equipped && forced
        ? '槽位已装备 + 强制'
        : equipped
            ? '槽位已装备'
            : forced
                ? '强制生效'
                : active
                    ? '生效中'
                    : unlocked
                        ? '未装备'
                        : '未解锁';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: forced ? color.withValues(alpha: 0.07) : SilkColors.panelHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: forced ? color.withValues(alpha: 0.38) : SilkColors.border,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 38,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tool.stringOf('display'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _miniChip(_toolTypeLabel(type), color),
                    _miniChip(
                      status,
                      forced || equipped ? color : SilkColors.textDim,
                    ),
                    Text(
                      name,
                      style: const TextStyle(
                        color: SilkColors.textDim,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                if (tool.stringOf('description').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Tooltip(
                    message: tool.stringOf('description'),
                    waitDuration: const Duration(milliseconds: 350),
                    child: Text(
                      tool.stringOf('description'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SilkColors.textDim,
                        fontSize: 11.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Tooltip(
            message: unlocked ? '强制生效（不占槽位）' : '工具尚未解锁',
            child: Switch(
              value: forced,
              onChanged: unlocked ? (value) => _setTool(name, value) : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 10.5),
      ),
    );
  }

  Color _toolTypeColor(String type) {
    switch (type) {
      case 'Yellow':
        return SilkColors.gold;
      case 'Red':
        return SilkColors.crimson;
      case 'Blue':
        return SilkColors.thread;
      case 'Skill':
        return SilkColors.textDim;
      default:
        return SilkColors.textDim;
    }
  }

  String _toolTypeLabel(String type) {
    switch (type) {
      case 'Yellow':
        return '黄色 · 被动';
      case 'Red':
        return '红色 · 攻击';
      case 'Blue':
        return '蓝色 · 工具';
      case 'Skill':
        return '技能';
      default:
        return type;
    }
  }

  Widget _collectiblesPage() {
    final fleaData = _fleaData ?? const <String, dynamic>{};
    final fleas = (fleaData['fleas'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList(growable: false) ??
        const <Map<String, dynamic>>[];
    final groups = (fleaData['groups'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList(growable: false) ??
        const <Map<String, dynamic>>[];
    final fleaTotal = fleaData.intOf('total', fleas.length);
    final fleaCollected = fleaData.intOf('collected');
    final pinsAll =
        groups.isNotEmpty && groups.every((group) => group.boolOf('enabled'));

    final filtered = _collectibles.where((item) {
      final collected = item.boolOf('collected');
      if (_collectFilter == '未收集' && collected) return false;
      if (_collectFilter == '已收集' && !collected) return false;
      final query = _collectQuery.trim().toLowerCase();
      if (query.isEmpty) return true;
      return item.stringOf('display').toLowerCase().contains(query) ||
          item.stringOf('name').toLowerCase().contains(query);
    }).toList();

    final sceneUncollected =
        _sceneCollectibles.where((item) => !item.boolOf('collected')).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageTitle('收集品', '跳蚤复用官方地图标记；其他收集品提供清单、描述与收集状态'),
        const NoticeBanner(
          icon: Icons.info_outline_rounded,
          title: '地图显示范围',
          message:
              '跳蚤：游戏已为每个未收集跳蚤预置官方 MapPin，可直接解锁显示。'
              '其他收集品：游戏没有全局位置数据库，跨场景地图标记需要预生成场景坐标库，暂未实现；'
              '本页提供清单、收集状态，以及当前场景独特收集品的世界坐标。',
        ),
        if (!_inGame)
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: NoticeBanner(
              icon: Icons.hourglass_empty_rounded,
              title: '等待进入存档',
              message: '收集品信息由游戏内 CollectableItemManager 与 PlayerData 提供，进入存档后读取。',
            ),
          ),
        const SizedBox(height: 16),
        SectionCard(
          title: '跳蚤地图标记',
          subtitle:
              '$fleaCollected / $fleaTotal 已收集 · ${pinsAll ? '标记已解锁' : '标记未全部解锁'}',
          icon: Icons.bug_report_outlined,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: '刷新收集品状态',
                onPressed: _inGame ? _refreshCollectibles : null,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
              Switch(
                value: pinsAll,
                onChanged: _inGame ? _setFleaPins : null,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '开启后，在所有已绘制地图的区域显示未收集跳蚤的官方标记。'
                '关闭会清除全部跳蚤标记解锁状态（包括正常购买的标记）。',
                style: TextStyle(color: SilkColors.textDim, fontSize: 12),
              ),
              const SizedBox(height: 12),
              if (fleas.isEmpty)
                const Text(
                  '进入存档后点击右上角刷新读取跳蚤列表。',
                  style: TextStyle(color: SilkColors.textDim, fontSize: 12),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final flea in fleas) _fleaChip(flea)],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '收集品清单',
          subtitle: '${filtered.length} / ${_collectibles.length} 项',
          icon: Icons.collections_bookmark_outlined,
          child: Column(
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _collectFilterChip('全部'),
                  _collectFilterChip('未收集'),
                  _collectFilterChip('已收集'),
                  SizedBox(
                    width: 260,
                    child: TextField(
                      controller: _collectSearchController,
                      onChanged: (value) =>
                          setState(() => _collectQuery = value),
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        hintText: '搜索收集品',
                        hintStyle: const TextStyle(
                          color: SilkColors.textDim,
                          fontSize: 12.5,
                        ),
                        filled: true,
                        fillColor: SilkColors.panelHigh,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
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
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_collectLoading && _collectibles.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    '没有匹配的收集品。进入存档后点击右上角刷新，或调整筛选条件。',
                    style: TextStyle(color: SilkColors.textDim, fontSize: 12.5),
                  ),
                )
              else
                Column(
                  children: [
                    for (final item in filtered) _collectibleTile(item),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '当前场景独特收集品',
          subtitle:
              '${_state.stringOf('scene')} · ${sceneUncollected.length} 项未收集',
          icon: Icons.place_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '坐标为世界坐标，不是地图坐标；用于辅助定位当前场景内的独特收集品。',
                style: TextStyle(color: SilkColors.textDim, fontSize: 12),
              ),
              const SizedBox(height: 10),
              if (_sceneCollectibles.isEmpty)
                const Text(
                  '当前场景没有可读取的独特收集品。',
                  style: TextStyle(color: SilkColors.textDim, fontSize: 12.5),
                )
              else
                for (final item in _sceneCollectibles) _sceneItemTile(item),
            ],
          ),
        ),
      ],
    );
  }

  Widget _fleaChip(Map<String, dynamic> flea) {
    final collected = flea.boolOf('collected');
    final color = collected ? SilkColors.green : SilkColors.amber;
    return Tooltip(
      message: '${flea.stringOf('field')}\n${collected ? '已收集' : '未收集'}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              collected
                  ? Icons.check_circle_outline_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 13,
              color: color,
            ),
            const SizedBox(width: 5),
            Text(
              flea.stringOf('scene'),
              style: TextStyle(
                color: collected ? color : SilkColors.text,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _collectFilterChip(String value) {
    final selected = _collectFilter == value;
    return ChoiceChip(
      label: Text(value),
      selected: selected,
      onSelected: (_) => setState(() => _collectFilter = value),
      backgroundColor: SilkColors.panelHigh,
      selectedColor: SilkColors.gold.withValues(alpha: 0.16),
      side: BorderSide(
        color: selected
            ? SilkColors.gold.withValues(alpha: 0.5)
            : SilkColors.border,
      ),
      labelStyle: TextStyle(
        color: selected ? SilkColors.gold : SilkColors.textDim,
        fontSize: 12,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      showCheckmark: false,
    );
  }

  Widget _collectibleTile(Map<String, dynamic> item) {
    final collected = item.boolOf('collected');
    final amount = item.intOf('amount');
    final unique = item.boolOf('unique');
    final color = collected ? SilkColors.green : SilkColors.gold;
    final description = item.stringOf('description');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: SilkColors.panelHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: collected
              ? SilkColors.green.withValues(alpha: 0.22)
              : SilkColors.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 4,
            height: 38,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.stringOf('display'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _miniChip(collected ? '已收集' : '未收集', color),
                    if (amount > 1) _miniChip('数量 $amount', SilkColors.thread),
                    if (unique) _miniChip('独特', SilkColors.textDim),
                    Text(
                      item.stringOf('name'),
                      style: const TextStyle(
                        color: SilkColors.textDim,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Tooltip(
                    message: description,
                    waitDuration: const Duration(milliseconds: 350),
                    child: Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SilkColors.textDim,
                        fontSize: 11.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sceneItemTile(Map<String, dynamic> item) {
    final collected = item.boolOf('collected');
    final color = collected ? SilkColors.green : SilkColors.amber;
    final x = item.doubleOf('x');
    final y = item.doubleOf('y');

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: SilkColors.panelHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: SilkColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.stringOf('display'),
                  style: const TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 2),
                Text(
                  'x ${x.toStringAsFixed(1)}  y ${y.toStringAsFixed(1)}',
                  style: const TextStyle(
                    color: SilkColors.textDim,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          _miniChip(collected ? '已收集' : '未收集', color),
        ],
      ),
    );
  }

  Widget _skillsPage() {
    const skills = <(String, String, String)>[
      ('hasDash', '疾跑 / 冲刺', 'Swift Step'),
      ('hasBrolly', '飘浮斗篷', "Drifter's Cloak"),
      ('hasWalljump', '攀墙', 'Cling Grip'),
      ('hasDoubleJump', '二段跳', 'Faydown Cloak'),
      ('hasHarpoonDash', '爪钩', 'Clawline'),
      ('hasSuperJump', '超级跳跃', 'Silk Soar'),
      ('hasChargeSlash', '蓄力斩', 'Needle Strike'),
      ('hasNeedolin', '织音', 'Needolin'),
      ('hasNeedleThrow', '投针', 'Needle Throw'),
      ('hasThreadSphere', '丝线球', 'Thread Sphere'),
      ('hasParry', '招架', 'Parry'),
      ('hasSilkCharge', '丝线蓄力', 'Silk Charge'),
      ('hasSilkBomb', '丝线炸弹', 'Silk Bomb'),
      ('hasSilkBossNeedle', '首领针', 'Boss Needle'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageTitle('技能', '解锁能力与移动技能；个别技能需要切换场景后才显示在 UI 中'),
        SectionCard(
          title: '一键解锁',
          subtitle: '解锁全部移动技能，并把针、工具套件、工具袋与丝线之心拉满',
          icon: Icons.auto_awesome_rounded,
          child: Row(
            children: [
              FilledButton.icon(
                onPressed: _inGame
                    ? () => _runAction('giveAllSkills', '解锁全部技能')
                    : null,
                icon: const Icon(Icons.lock_open_rounded, size: 18),
                label: const Text('解锁全部技能与升级'),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  '不会自动获得工具与纹章，只修改技能与升级等级。',
                  style: TextStyle(color: SilkColors.textDim, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '技能开关',
          subtitle: '直接写入 PlayerData 的 has* 字段',
          icon: Icons.toggle_on_outlined,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns = constraints.maxWidth > 760;
              final tiles = [
                for (final skill in skills)
                  ToggleTile(
                    title: skill.$2,
                    subtitle: '${skill.$3} · ${skill.$1}',
                    value: _skills.boolOf(skill.$1),
                    onChanged: (v) => _toggleSkill(skill.$1, v),
                    icon: _skills.boolOf(skill.$1)
                        ? Icons.check_circle_outline_rounded
                        : Icons.radio_button_unchecked_rounded,
                  ),
              ];
              if (!twoColumns) {
                return Column(children: tiles);
              }
              return Column(
                children: [
                  for (var i = 0; i < tiles.length; i += 2)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: tiles[i]),
                        const SizedBox(width: 10),
                        Expanded(
                          child: i + 1 < tiles.length
                              ? tiles[i + 1]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _cheatsPage() {
    final speed = _cheats.doubleOf('gameSpeed', 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageTitle('作弊', '实时生效，关闭后立即恢复游戏原始行为'),
        SectionCard(
          title: '生存',
          subtitle: '无敌使用游戏内置的 CheatManager 无敌状态',
          icon: Icons.shield_outlined,
          child: Column(
            children: [
              ToggleTile(
                title: '无敌模式',
                subtitle: '完全免疫敌人与环境伤害（FullInvincible）',
                value: _cheats.boolOf('godMode'),
                onChanged: (v) => _toggleCheat('godMode', v),
                icon: Icons.shield_rounded,
              ),
              ToggleTile(
                title: '防死亡',
                subtitle: '致命伤害时保留 1 点生命（PreventDeath）',
                value: _cheats.boolOf('preventDeath'),
                onChanged: (v) => _toggleCheat('preventDeath', v),
                icon: Icons.favorite_rounded,
              ),
              ToggleTile(
                title: '无限生命',
                subtitle: '每帧把当前生命补满（等价于持续治疗）',
                value: _cheats.boolOf('infiniteHealth'),
                onChanged: (v) => _toggleCheat('infiniteHealth', v),
                icon: Icons.healing_rounded,
              ),
              ToggleTile(
                title: '快速治疗',
                subtitle: '开启游戏内置的快速治疗调试开关',
                value: _cheats.boolOf('quickHeal'),
                onChanged: (v) => _toggleCheat('quickHeal', v),
                icon: Icons.bolt_rounded,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '攻击',
          subtitle: '一击必杀对场景内所有 Enemy HealthManager 生效',
          icon: Icons.gavel_rounded,
          child: Column(
            children: [
              ToggleTile(
                title: '一击必杀',
                subtitle: '敌人受到任意伤害时直接清空生命（NailDamage.InstaKill）',
                value: _cheats.boolOf('oneHitKill'),
                onChanged: (v) => _toggleCheat('oneHitKill', v),
                icon: Icons.flash_on_rounded,
                danger: true,
              ),
              const SizedBox(height: 8),
              ValueSlider(
                label: '额外针伤害',
                value: _cheats.intOf('needleDamageBonus'),
                min: 0,
                max: 100,
                onCommit: (v) => _setField('needleDamageBonus', v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '丝线与移动',
          icon: Icons.gesture_rounded,
          child: Column(
            children: [
              ToggleTile(
                title: '无限丝线',
                subtitle: '技能消耗丝线时把消耗量改为 0，并持续补满',
                value: _cheats.boolOf('infiniteSilk'),
                onChanged: (v) => _toggleCheat('infiniteSilk', v),
                icon: Icons.water_drop_outlined,
              ),
              ToggleTile(
                title: '无限空中跳跃',
                subtitle: '允许在空中无限跳跃（infiniteAirJump）',
                value: _cheats.boolOf('infiniteAirJump'),
                onChanged: (v) => _toggleCheat('infiniteAirJump', v),
                icon: Icons.arrow_upward_rounded,
              ),
              ToggleTile(
                title: '禁用丝线流失',
                subtitle: '关闭环境造成的丝线流失（IsSilkDrainDisabled）',
                value: _cheats.boolOf('silkDrainDisabled'),
                onChanged: (v) => _toggleCheat('silkDrainDisabled', v),
                icon: Icons.block_rounded,
              ),
              const SizedBox(height: 10),
              ValueSlider(
                label: '攻击丝线收益',
                value: _cheats.intOf('silkGainPercent', 100),
                min: 100,
                max: 500,
                suffix: '%',
                divisions: 40,
                onCommit: (v) => _setField('silkGainPercent', v),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 2, bottom: 8),
                child: Text(
                  '只放大命中敌人获得的丝线；拾取、长椅回复等其他来源不受影响。'
                  '100% 为原版，150% 表示两次命中合计获得 3 点丝线。',
                  style: TextStyle(color: SilkColors.textDim, fontSize: 11.5),
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in [100, 150, 200, 300, 500])
                    OutlinedButton(
                      onPressed: () => _setField('silkGainPercent', p),
                      child: Text('$p%'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '游戏速度',
          subtitle: '通过 Time.timeScale 调整；暂停时不会覆盖暂停状态',
          icon: Icons.speed_rounded,
          trailing: Text(
            '${(speed * 100).round()}%',
            style: const TextStyle(
              color: SilkColors.thread,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Column(
            children: [
              ValueSlider(
                label: '速度倍率',
                value: (speed * 100).round(),
                min: 25,
                max: 300,
                suffix: '%',
                onCommit: (v) => _setField('gameSpeed', v / 100),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in [50, 75, 100, 125, 150, 200])
                    OutlinedButton(
                      onPressed: () => _setField('gameSpeed', p / 100),
                      child: Text('$p%'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => _confirmThen(
              '重置全部作弊',
              '关闭所有作弊开关、清零额外针伤害，并把游戏速度恢复到 100%。',
              () => _runAction('resetAll', '重置全部作弊'),
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text('重置全部作弊'),
          ),
        ),
      ],
    );
  }

  Widget _aboutPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageTitle('关于', 'Silksong Trainer for Linux'),
        SectionCard(
          title: '工作原理',
          subtitle: '进程内插件 + 本地 HTTP API + Flutter 前端',
          icon: Icons.account_tree_outlined,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AboutLine('游戏版本', 'Hollow Knight: Silksong · Unity 6000.0.61f1 · Mono'),
              _AboutLine('后端', 'BepInEx 6 (Unity.Mono) 插件 SilksongTrainer.dll'),
              _AboutLine('数据来源', '游戏内 PlayerData 单例与内置 CheatManager 开关'),
              _AboutLine('通信', 'HTTP / JSON，仅监听 127.0.0.1:8765'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '安装位置',
          icon: Icons.folder_outlined,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AboutLine(
                '插件',
                '…/Hollow Knight Silksong/BepInEx/plugins/SilksongTrainer/SilksongTrainer.dll',
              ),
              _AboutLine(
                '启动器',
                '…/Hollow Knight Silksong/run_bepinex.sh',
              ),
              _AboutLine(
                'Steam 启动项',
                './run_bepinex.sh %command%',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '注意事项',
          icon: Icons.warning_amber_rounded,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AboutLine('单机使用', '仅用于单人模式；不要在联机或共享存档场景使用。'),
              _AboutLine('存档风险', '修改数值会写入存档。首次使用前建议备份 user*.dat。'),
              _AboutLine('成就', '游戏内作弊状态可能影响成就判定，介意请先关闭作弊再存档。'),
              _AboutLine('恢复原版', '删除 BepInEx 目录、libdoorstop.so、run_bepinex.sh 并移除 Steam 启动项即可。'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Silksong Trainer · v0.1.0 · 为 Linux 原生版构建',
          style: TextStyle(color: SilkColors.textDim, fontSize: 11.5),
        ),
      ],
    );
  }
}

class _AboutLine extends StatelessWidget {
  const _AboutLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(
                color: SilkColors.textDim,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
