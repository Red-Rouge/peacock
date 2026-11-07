import 'package:get/get.dart';
import 'package:peacock/data/json_store.dart';

/// 「这台设备用哪个协议」的手动绑定记录：remoteId → protocolId。
///
/// 自动识别（GATT 指纹）猜不准时，用户在界面上手动指定一次，以后连接直接命中。
/// 存自己的 key，不动蓝牙底层的 `BleStore`。
class ProtocolBindingStore {
  ProtocolBindingStore._();

  static final ProtocolBindingStore instance = ProtocolBindingStore._();

  static const String defaultKey = 'ble_protocol_bindings_v1';

  final JsonStore _store = JsonStore(key: defaultKey);

  /// remoteId → protocolId（响应式，界面可直接 Obx）
  final RxMap<String, String> bindings = <String, String>{}.obs;

  Future<void>? _loading;

  /// 首次使用前载入（幂等）
  Future<void> ensureLoaded() => _loading ??= load();

  Future<void> load() async {
    final doc = await _store.load();
    final raw = doc['bindings'];
    bindings.clear();
    if (raw is Map) {
      raw.forEach((key, value) {
        if (key is String && value is String) bindings[key] = value;
      });
    }
  }

  String? protocolIdOf(String remoteId) => bindings[remoteId];

  Future<void> bind(String remoteId, String protocolId) async {
    bindings[remoteId] = protocolId;
    await _persist();
  }

  Future<void> unbind(String remoteId) async {
    bindings.remove(remoteId);
    await _persist();
  }

  Future<void> _persist() {
    return _store.update((doc) {
      doc['bindings'] = Map<String, dynamic>.from(bindings);
      return doc;
    });
  }
}
