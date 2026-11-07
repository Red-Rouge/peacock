import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:peacock/data/json_store.dart';
import 'package:peacock/data/person.dart';

/// 人物（队伍）存储控制器 —— 从 ll_controller_2 的 `LoveLive` 移植并改造。
///
/// 与原版的区别：
/// - 原版：`love_live_list_<名字>` 存数据 + `love_live_saved_list_names` 存名字索引，
///   两次写盘、名字即 key（不能改名、可能产生「有名字没数据」的脏引用）；
/// - 现在：一份带版本号的 JSON 文档，一次落盘，支持改名/覆盖保存/元数据；
/// - 内存优先：增删改只动内存，落盘走 300ms 防抖（拖拽/连点时不会写爆闪存）；
/// - 显式错误码（[PersonException]），不再靠字符串 Exception 区分。
class PersonController extends GetxController {
  PersonController({
    String storeKey = defaultStoreKey,
    Duration draftDebounce = const Duration(milliseconds: 300),
  }) : _store = JsonStore(key: storeKey),
       _draftDebounce = draftDebounce;

  static const String defaultStoreKey = 'lovelive_person_v1';
  static const int maxMemberCount = 16;
  static const int maxNameLength = 32;

  final JsonStore _store;
  final Duration _draftDebounce;

  /// 当前正在编辑的队伍
  final RxList<Member> members = <Member>[].obs;
  final RxInt curIndex = RxInt(0);

  /// 已保存的队伍名（按名字排序）
  final RxList<String> savedNames = <String>[].obs;

  /// 首次载入完成
  final RxBool ready = false.obs;

  /// 有未落盘的改动
  final RxBool dirty = false.obs;

  Timer? _draftTimer;

  @override
  void onInit() {
    super.onInit();
    unawaited(load());
  }

  @override
  void onClose() {
    _draftTimer?.cancel();
    unawaited(flushDraft());
    super.onClose();
  }

  // ---------------- 载入 / 落盘 ----------------

  /// 载入文档：恢复上次编辑现场 + 已保存队伍名
  Future<void> load({bool force = true}) async {
    final doc = await _store.load(force: force);
    members
      ..clear()
      ..addAll(_decodeMembers(doc['current']));
    curIndex.value = _clampIndex(_asInt(doc['curIndex']) ?? 0);
    savedNames.value = _listsOf(doc).keys.toList()..sort();
    dirty.value = false;
    ready.value = true;
  }

  Future<void> flushDraft() async {
    _draftTimer?.cancel();
    _draftTimer = null;
    if (!dirty.value) return;
    dirty.value = false;
    try {
      await _store.update((doc) {
        doc['current'] = members.map((e) => e.toJson()).toList();
        doc['curIndex'] = curIndex.value;
        return doc;
      });
    } on StoreException catch (e) {
      dirty.value = true;
      _log('草稿写入失败，等下次重试: ${e.message}');
    }
  }

  void _markDirty() {
    dirty.value = true;
    _draftTimer?.cancel();
    _draftTimer = Timer(_draftDebounce, () {
      unawaited(flushDraft());
    });
  }

  // ---------------- 成员增删改查 ----------------

  bool get isFull => members.length >= maxMemberCount;

  bool get isEmpty => members.isEmpty;

  bool get isFirst => curIndex.value <= 0;

  bool get isLast => members.isEmpty || curIndex.value >= members.length - 1;

  int get memberCount => members.length;

  Member? get curMember {
    if (members.isEmpty) return null;
    return members[_clampIndex(curIndex.value)];
  }

  String get curName => curMember?.name ?? '未选择成员';

  bool has(Member member) => members.contains(member);

  Member? indexOf(int index) {
    if (index < 0 || index >= members.length) return null;
    return members[index];
  }

  void addMember(Member member) {
    // 重复的判断放前面：满员且重复时，"已在队伍里"更有意义
    if (members.contains(member)) {
      throw PersonException(PersonError.memberExists, '成员已存在：${member.name}');
    }
    if (isFull) {
      throw PersonException(PersonError.listFull, '成员已满，最多 $maxMemberCount 人');
    }
    members.add(member);
    _markDirty();
  }

  /// 批量加入，返回实际加入的数量（满了/重复的会跳过）
  int addMembers(Iterable<Member> source) {
    var added = 0;
    for (final m in source) {
      if (isFull) break;
      if (members.contains(m)) continue;
      members.add(m);
      added++;
    }
    if (added > 0) _markDirty();
    return added;
  }

  void removeAt(int index) {
    if (index < 0 || index >= members.length) {
      throw PersonException(PersonError.memberNotFound, '索引越界：$index');
    }
    members.removeAt(index);
    curIndex.value = _clampIndex(curIndex.value);
    _markDirty();
  }

  void removeMember(Member member) {
    final index = members.indexOf(member);
    if (index < 0) {
      throw PersonException(
        PersonError.memberNotFound,
        '成员不在队伍里：${member.name}',
      );
    }
    removeAt(index);
  }

  /// 调整顺序（拖拽排序用）
  void moveMember(int from, int to) {
    if (from < 0 || from >= members.length) {
      throw PersonException(PersonError.memberNotFound, '索引越界：$from');
    }
    final target = to.clamp(0, members.length - 1);
    final member = members.removeAt(from);
    members.insert(target, member);
    _markDirty();
  }

  void clearMembers() {
    if (members.isEmpty) return;
    members.clear();
    curIndex.value = 0;
    _markDirty();
  }

  void next() {
    if (isLast) return;
    curIndex.value++;
    _markDirty();
  }

  void prev() {
    if (isFirst) return;
    curIndex.value--;
    _markDirty();
  }

  void jumpTo(int index) {
    if (members.isEmpty) return;
    curIndex.value = _clampIndex(index);
    _markDirty();
  }

  // ---------------- 队伍存取 ----------------

  bool hasList(String name) => savedNames.contains(name.trim());

  /// 保存当前队伍；[overwrite] 为 true 时覆盖同名队伍
  Future<void> saveList(String name, {bool overwrite = false}) async {
    final trimmed = _validateName(name);
    if (members.isEmpty) {
      throw PersonException(PersonError.emptyMembers, '队伍里还没有人，不能保存');
    }
    final snapshot = members.map((e) => e.toJson()).toList();
    await _withStorageError(() async {
      await _store.update((doc) {
        final lists = _listsOf(doc);
        if (lists.containsKey(trimmed) && !overwrite) {
          throw PersonException(PersonError.duplicateName, '已存在同名队伍：$trimmed');
        }
        lists[trimmed] = {
          'members': snapshot,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        };
        doc['lists'] = lists;
        return doc;
      });
      await _refreshNames();
    });
  }

  /// 读取一个已保存的队伍到当前编辑区
  Future<void> loadList(String name) async {
    final trimmed = _validateName(name);
    final doc = await _store.load();
    final entry = _listsOf(doc)[trimmed];
    if (entry == null) {
      throw PersonException(PersonError.notFound, '队伍不存在：$trimmed');
    }
    final loaded = _decodeMembers(_membersOf(entry));
    members
      ..clear()
      ..addAll(loaded);
    curIndex.value = 0;
    _markDirty();
    await flushDraft();
  }

  Future<void> deleteList(String name) async {
    final trimmed = _validateName(name);
    await _withStorageError(() async {
      await _store.update((doc) {
        final lists = _listsOf(doc);
        if (!lists.containsKey(trimmed)) {
          throw PersonException(PersonError.notFound, '队伍不存在：$trimmed');
        }
        lists.remove(trimmed);
        doc['lists'] = lists;
        return doc;
      });
      await _refreshNames();
    });
  }

  /// 改名（原版做不到，因为名字就是存储 key）
  Future<void> renameList(String oldName, String newName) async {
    final from = _validateName(oldName);
    final to = _validateName(newName);
    if (from == to) return;
    await _withStorageError(() async {
      await _store.update((doc) {
        final lists = _listsOf(doc);
        if (!lists.containsKey(from)) {
          throw PersonException(PersonError.notFound, '队伍不存在：$from');
        }
        if (lists.containsKey(to)) {
          throw PersonException(PersonError.duplicateName, '已存在同名队伍：$to');
        }
        lists[to] = lists.remove(from);
        doc['lists'] = lists;
        return doc;
      });
      await _refreshNames();
    });
  }

  /// 只读预览某个已保存队伍的成员（不改变当前编辑区）
  Future<List<Member>> peekList(String name) async {
    final trimmed = _validateName(name);
    final doc = await _store.load();
    final entry = _listsOf(doc)[trimmed];
    if (entry == null) {
      throw PersonException(PersonError.notFound, '队伍不存在：$trimmed');
    }
    return _decodeMembers(_membersOf(entry));
  }

  Future<void> _refreshNames() async {
    final doc = await _store.load();
    savedNames.value = _listsOf(doc).keys.toList()..sort();
  }

  /// 把存储层异常翻译成带错误码的 [PersonException]，UI 才能正确提示失败
  Future<T> _withStorageError<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on StoreException catch (e) {
      _log('写入失败: ${e.message}');
      throw PersonException(PersonError.storageFailed, e.message, cause: e);
    }
  }

  static void _log(String msg) => debugPrint('[人物存储] $msg');

  // ---------------- 工具 ----------------

  static String _validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw PersonException(PersonError.emptyName, '名称不能为空');
    }
    if (trimmed.length > maxNameLength) {
      throw PersonException(
        PersonError.nameTooLong,
        '名称不能超过 $maxNameLength 个字',
      );
    }
    return trimmed;
  }

  int _clampIndex(int index) {
    if (members.isEmpty) return 0;
    if (index < 0) return 0;
    if (index >= members.length) return members.length - 1;
    return index;
  }

  static Map<String, dynamic> _listsOf(Map<String, dynamic> doc) {
    final raw = doc['lists'];
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

  /// 兼容两种形状：`{members: [...], updatedAt: n}` 和直接一个数组
  static Object? _membersOf(Object? entry) {
    if (entry is List) return entry;
    if (entry is Map) return entry['members'];
    return null;
  }

  static List<Member> _decodeMembers(Object? raw) {
    if (raw is! List) return <Member>[];
    final result = <Member>[];
    for (final item in raw) {
      if (item is Map) {
        result.add(Member.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return result;
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
