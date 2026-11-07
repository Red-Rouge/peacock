import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 存储层写入失败（由业务层翻译成自己的错误码）。
class StoreException implements Exception {
  StoreException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'StoreException: $message';
}

/// 极简 JSON 文档存储：一个 key 存一份「带版本号的文档」。
///
/// 相比「一个列表一个 key + 一个名字索引 key」的写法，这里：
/// - 只有一份文档，读改写一次落盘，不会出现「有名字没数据」的脏引用；
/// - 写入串行化，并发调用不会互相覆盖；
/// - 带版本号，字段变了可以按版本迁移或安全丢弃；
/// - 解析容错，脏数据降级为空文档，不影响启动；
/// - **写入失败会抛 [StoreException]**，上层不会误报"已保存"。
class JsonStore {
  JsonStore({required this.key, this.version = 1});

  final String key;
  final int version;

  Map<String, dynamic>? _data;
  Future<Map<String, dynamic>>? _loading;
  Future<void> _tail = Future<void>.value();

  /// 当前内存中的文档（未 load 时为空文档）
  Map<String, dynamic> get data => _data ?? const <String, dynamic>{};

  Future<Map<String, dynamic>> load({bool force = false}) {
    if (!force && _data != null) return Future<Map<String, dynamic>>.value(_data);
    return _loading ??= _readFromDisk();
  }

  /// 读-改-写：回调里改 [current] 即可，返回修改后的文档。
  ///
  /// 回调抛异常时不会落盘；**落盘失败会抛 [StoreException]**，
  /// 并且内存里的文档保持旧值（不会出现「内存成功、磁盘失败」的错觉）。
  Future<Map<String, dynamic>> update(
    Map<String, dynamic> Function(Map<String, dynamic> current) mutate,
  ) {
    return _serialize(() async {
      final current = await load();
      final next = mutate(Map<String, dynamic>.from(current));
      await _writeToDisk(next);
      _data = next;
      return next;
    });
  }

  Future<void> clear() => update((_) => <String, dynamic>{});

  Future<Map<String, dynamic>> _readFromDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) {
        return _data = <String, dynamic>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        debugPrint('[JsonStore] $key 结构异常，按空文档处理');
        return _data = <String, dynamic>{};
      }
      final payload = decoded['data'];
      final storedVersion = decoded['v'];
      if (payload is! Map) {
        return _data = <String, dynamic>{};
      }
      if (storedVersion != version) {
        debugPrint('[JsonStore] $key 版本不符($storedVersion != $version)，按空文档处理');
        return _data = <String, dynamic>{};
      }
      return _data = Map<String, dynamic>.from(payload);
    } catch (e) {
      debugPrint('[JsonStore] 读取 $key 失败: $e');
      return _data = <String, dynamic>{};
    } finally {
      _loading = null;
    }
  }

  Future<void> _writeToDisk(Map<String, dynamic>? payload) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(
        key,
        jsonEncode({'v': version, 'data': payload}),
      );
      if (!ok) throw StoreException('写入 $key 被系统拒绝');
    } on StoreException {
      rethrow;
    } catch (e) {
      debugPrint('[JsonStore] 写入 $key 异常: $e');
      throw StoreException('写入 $key 失败：$e', cause: e);
    }
  }

  /// 串行闸门：保证同一文档上的读改写不会交叉
  Future<T> _serialize<T>(Future<T> Function() task) async {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    await previous;
    try {
      return await task();
    } finally {
      done.complete();
    }
  }
}
