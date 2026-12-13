# 孔雀 Peacock

面向应援场景的 Android 多设备光控 App。通过 BLE 同时连接多台灯光设备，按队伍成员发送应援色，支持单色/多色、常亮/闪烁/呼吸、设备端灯效、电量查询，以及一个用于调试协议的 ESP32 测试工具。

- 平台：Android
- 技术栈：Flutter + Dart 3.10、GetX、flutter_blue_plus、flutter_inappwebview
- 包名：`com.example.peacock.peacock`

---

## 一、功能总览

| 模块 | 能力 |
|---|---|
| 设备连接 | 扫描、连接、断开、忘记设备；连接状态、RSSI、MTU、收发字节统计 |
| 协议识别 | 手动指定 → GATT 指纹自动识别 → 未知设备（通用信息面板） |
| 多设备 | 同时连接多台；AppBar 联控开关控制「只发当前设备 / 全部设备」 |
| 成员队伍 | 成员增删、队伍保存/加载、当前成员切换、头像发色 |
| 光剑控制台 | 单色/多色、主灯/预览灯、常亮/闪烁/呼吸（5 种曲线）、亮灭时间、亮度、校准 |
| 小孔雀控制台 | 亮度、单色、动态单色/多色、纵向/横向色块、亮灭时间、电量/充电查询、关灯、关机 |
| RGB 孔雀控制台 | 单色/多色、常亮/呼吸、亮度、速度、方向、灯珠数量、RGB 顺序、开机/关灯/关机 |
| ESP32 测试 | 手动绑定服务/特征、HEX/文本发送、接收记录、高速发送压测（含/不含回显） |
| 网页联动 | 内嵌 llcall 页面，读取网页「笔色」变化并可选择是否同步到灯光 |
| 主题 | 6 套主题，选择后持久化 |
| 退出保护 | 连续两次返回才退出 App |

---

## 二、支持的设备协议

| 设备 | 协议 ID | 服务 UUID | 写入 / 通知 | 帧格式 |
|---|---|---|---|---|
| 光剑 | `lightsaber_v1` | `4fafc201-…` | `758b` / `758d` / `758c` | `A0 \| op(2) \| p1..p4 \| len \| payload` |
| 小孔雀 | `little_peacock_v1` | `FFF0` | `FFF2` / `FFF1` | `55 AA \| cmd(2) \| len \| data \| CRC16` |
| RGB 孔雀 | `rgb_peacock_v1` | `FFE0` | `FFE1`（仅 WRITE_NR） | `7B FF \| op \| params… \| FF… \| BF` |
| ESP32 测试设备 | `esp32_echo_v1` | `A5A0` | `A5A1` / `A5A2` | 原始回显，无帧头 |

其中 **光剑、小孔雀、RGB 孔雀** 实现了 `ColorDevice` 能力接口，会被「点头像发色」「清空并关灯」自动纳入控制范围；ESP32 测试设备不实现该接口。

### 识别顺序

1. **手动绑定**：`ProtocolBindingStore` 按设备 MAC 记录 `remoteId → protocolId`
2. **GATT 指纹**：`ProtocolRegistry.matchByFingerprint()` 依次匹配各协议的 `matchesServices`
3. **兜底**：都不中 → 未知设备，显示通用信息面板，可手动指定类型

> 手动指定默认会校验 GATT 指纹；`ProtocolEntry.validateManual = false` 的协议（如 ESP32 测试设备）可以挂到任意设备上。

---

## 三、界面与使用

### 1. 主界面

- 顶部 AppBar：
  - 左侧联控开关（仅连接 ≥2 台设备时显示）
  - 清空队伍并关灯、选择成员、队伍、蓝牙
- 头像网格：点头像切换当前成员并发送应援色；长按移除成员
- 设备面板：按当前选中设备切换，面板内容由设备协议决定
- 底部导航：主界面 / llcall / 主题

### 2. 光剑控制台

- 单色 / 多色
- 主灯 / 预览灯
- 常亮 / 闪烁 / 呼吸
  - 闪烁：亮灯、灭灯时间各自独立（含快捷值）
  - 呼吸：单一「周期」参数 + 5 种曲线（平滑/心跳/脉冲/阶梯/双峰）
- 亮度、关灯、校准（gamma / ratio / offset，下发到固件）

呼吸为手机端逐帧发送（约 25fps），使用无响应写入，按 RGB 量化去重。

### 3. 小孔雀控制台

- 亮度 0~100
- 单色 / 动态单色 / 动态多色
- 纵向色块（7 色一组）、横向色块（12 色一组），不足补黑
- 亮灭时间滑块 + 快捷值
- 电量（电压）、充电状态查询
- 关灯（发黑色单色帧）、关机（0x0080）

### 4. RGB 孔雀控制台

- 单色 / 多色，常亮 / 呼吸
- 亮度（面板 1~1000 映射设备 1~8292）、速度 1~100、方向正/反
- 灯珠数量（0~1024）与 RGB 顺序（12 种，默认 GRB），会持久化
- 开机 / 关灯 / 关机

常亮走单色指令；多色或呼吸走「渐变效果 + 自定义色表」，由设备端循环。

### 5. ESP32 测试设备

设备面板保留状态信息（连接状态、信号、MTU、已发/已收），下方有「前往测试界面」按钮。

测试界面：

1. **顶部**：选择服务、写入特征、通知特征（可选），点「绑定」手动建立通道
2. **中部**：收发记录（时间 + 发送/接收 + 十六进制），可清空
3. **底部**：HEX/文本输入、发送；可选「等待回显」
4. **高速发送**：自定义数据、包数、速率，可选「无回显」或「等回显」，结束后输出发送/接收包数与字节数、耗时、速率
5. **高优先级连接**：请求 Android `CONNECTION_PRIORITY_HIGH`（约 11.25ms 间隔），提升吞吐

> 该协议默认**不做**特征值自动绑定，需要手动选择。

### 6. llcall 网页

- 内嵌 `https://llcall.live/`，支持网页内的前进/后退
- 通过注入脚本监听网页「笔色（PENLIGHT）」变化
- 右下角两个悬浮按钮：
  - 🔗 网页控制灯光：开启后网页笔色变化会同步到灯光设备
  - ↻ 刷新网页
- 返回键优先让网页后退，无法后退时切回主界面

### 7. 主题

内置 6 套主题（蓝/绿/粉/紫/橙/黄），选择后立即全局生效并持久化。

---

## 四、架构说明

### 目录结构

```
lib/
├── controller/
│   ├── ble/                 # BLE 底层：连接、写入引擎、分帧、存储
│   ├── navigation/          # 底部导航状态
│   ├── person/              # 成员/队伍控制器
│   └── theme/               # 主题控制器
├── data/                    # 数据模型（Member、JSON 存储、静态角色数据）
├── dialog/                  # 蓝牙、成员、队伍等弹窗
├── page/                    # 主界面、主题页、网页页
├── protocol/                # 设备协议层
│   ├── ble_protocol.dart    # 协议基类 + 注册项
│   ├── color_device.dart    # 可发色设备能力接口
│   ├── protocol_registry.dart
│   ├── protocol_runtime.dart
│   ├── lightsaber/          # 光剑
│   ├── little_peacock/      # 小孔雀
│   ├── rgb_peacock/         # RGB 孔雀
│   └── esp32_echo/          # ESP32 测试设备
├── theme/                   # 主题定义
├── utils/                   # 日志、悬浮提示等
└── widget/                  # 通用组件（头像、面板切换、退出守卫等）
```

### 协议层

```dart
abstract class BleProtocol {
  BleProtocol(this.device);
  final DeviceController device;

  String get id;
  String get displayName;
  Future<void> bootstrap({List<BluetoothService>? services});
  void onFrame(List<int> frame) {}
  Widget? buildPanel(BuildContext context) => null;
  void dispose() {}
}
```

- **一个设备一个协议实例**，避免多设备状态串台
- `bootstrap()` 负责发现服务、绑定通道、必要的握手
- 实现 `ColorDevice` 才能被「点头像发色 / 清空关灯」选中

### 运行时（ProtocolRuntime）

- 维护每台设备的 `ProtocolState`（未识别/识别中/已绑定/未知/不匹配/失败）
- 连接后自动识别；手动指定走 `assignProtocol`
- 联控模式 `broadcastColor`：按模式发给当前设备或全部设备
- 每 5 秒轮询已连接设备的 RSSI

### BLE 底层（lib/controller/ble）

- `DeviceController`：连接状态、MTU 协商、服务/特征绑定、收发统计
- `WriteEngine`：
  - 串行写队列，容量 64
  - `send`（带响应）/ `sendFast`（无响应，包间 `fastGap` 12ms）
  - 失败重试、AIMD 自适应节拍、断链自愈
  - 通知数据先入 `_rxBuffer`，由协议提供的 `frameParser` 分帧
  - `sendAndAwait` 会把匹配的应答帧交给调用方（此时不会走 `onFrame`）

> 新增设备请只改 `lib/protocol/`，蓝牙底层保持设备无关。

---

## 五、快速开始

### 环境

- Flutter SDK 3.10+（Dart 3.10）
- Android SDK（compileSdk / targetSdk 跟随 Flutter 模板）
- 一台 Android 手机（BLE 4.0+）

### 运行

```bash
flutter pub get
flutter run
```

### 构建

```bash
# 调试包
flutter build apk --debug

# 正式包（当前使用 debug 签名，如需上架请自行配置 keystore）
flutter build apk --release

# 按 ABI 拆分，减小体积
flutter build apk --release --split-per-abi
```

### 权限

`android/app/src/main/AndroidManifest.xml` 已声明：

- `BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT`（Android 12+）
- `BLUETOOTH` / `BLUETOOTH_ADMIN`（Android 11 及以下）
- `ACCESS_FINE_LOCATION`（仅 Android 11 及以下扫描 BLE 需要）
- `INTERNET`（网页页）

---

## 六、新增一种设备协议

1. 新建目录 `lib/protocol/<device>/`，至少包含：
   - `<device>_frame.dart`：纯帧构造（静态方法，无 IO）
   - `<device>_protocol.dart`：继承 `BleProtocol`，实现 `bootstrap()` 与业务命令
2. 在 `protocol_registry.dart` 的 `_defaults` 中注册：

```dart
ProtocolEntry(
  id: MyDeviceProtocol.protocolId,
  name: '我的设备',
  matches: MyDeviceProtocol.matchesServices,
  create: MyDeviceProtocol.new,
  validateManual: true,
)
```

3. 需要发色能力时实现 `ColorDevice`：

```dart
class MyDeviceProtocol extends BleProtocol implements ColorDevice {
  @override
  Future<void> applyColor(Color color) => setColor(color);

  @override
  Future<void> clear() => setColor(Colors.black);

  @override
  bool get acceptsSingleColor => true;
}
```

4. 自定义面板：覆写 `buildPanel(context)` 返回控制台 Widget；不覆写则显示通用信息面板。

---

## 七、协议速查

### 光剑

```
A0 | opHi opLo | p1 p2 p3 p4 | len | payload
```

| op | 含义 |
|---|---|
| `0x0000` / `0x0001` | 从灯 单色 / 闪烁 |
| `0x0002` / `0x0005` | 从灯 / 主灯 多色 |
| `0x0003` / `0x0004` | 主灯 单色 / 闪烁 |
| `0x0100` / `0x0101` | 校准（从灯 / 主灯） |

实时帧：`55 AA 10 00 03 | R G B | CRC16`。

### 小孔雀

```
55 AA | cmdHi cmdLo | len | data | crcLo crcHi
```

| cmd | 含义 |
|---|---|
| `0x0000` | 亮度 0~100 |
| `0x0010` | 单色（RGB） |
| `0x0020` | 动态色：`帧数 + (RGB+亮+灭) × 帧数`，时间单位 10ms |
| `0x0021` | 纵向：每帧 7 组 RGB + 亮 + 灭 |
| `0x0022` | 横向：每帧 12 组 RGB + 亮 + 灭 |
| `0x0070` | 保存当前光效（0~8） |
| `0x0080` | 关机 |
| `0x8000` / `0x8001` / `0x8002` | 电池电压 / 充电状态 / 系统状态 |

### RGB 孔雀

```
7B FF | op | params… | FF… | BF
```

| op | 含义 |
|---|---|
| `0x04` | 开机 / 关机 |
| `0x05` | 灯珠数量 + RGB 顺序 |
| `0x07` | 单色 / 添加自定义色 / 删除自定义色 |
| `0x01` | 亮度 1~8292 |
| `0x02` | 速度 1~100 |
| `0x13` | 效果 0~7（渐变/拖尾/流水/追光/堆积/拉幕/呼吸/跑马） |
| `0x0D` | 方向 |

### ESP32 测试设备

- 写入什么，notify 就回什么（回显）
- 写入 `STAT` 时返回一行统计文本：`STAT rx=<字节> pkts=<包> drop=<丢> mtu=<mtu>`

---

## 八、测试

```bash
flutter test
```

现有用例覆盖：

- `write_engine_test.dart`：写入队列、重试、退避、自愈
- `person_controller_test.dart` / `person_catalog_test.dart`：成员与队伍
- `ble_store_test.dart`：通道绑定存储
- `widget_test.dart`：冒烟测试

静态检查：

```bash
dart analyze lib
```

---

## 九、常见问题

**Q：网页页左右滑动切不了 Tab？**
A：WebView 是原生平台视图，会吃掉横向手势。当前底部导航切页，网页页不参与左右滑动。

**Q：呼吸/闪烁没有反应？**
A：呼吸是手机端逐帧发送，切后台可能被限流；闪烁由设备端计时，参数需在有效范围内（光剑 on/off 1~1000ms）。

**Q：勾选「等待回显」后收发记录里没有接收条目？**
A：`sendAndAwait` 的应答帧会被写入引擎交给调用方，不会走 `onFrame`。测试页会把返回值补进接收记录。

**Q：高速发送丢包严重？**
A：无回显模式没有 ACK，发送速率超过空口能力时会在 Android GATT 队列被丢弃。建议降低速率、开启高优先级连接，或改用「等回显」模式。

**Q：为什么没有语音输入？**
A：当前版本未内置语音输入。若后续接入，需要注意部分机型没有系统语音识别服务（`RecognitionService`），`speech_to_text` 会直接返回不支持。

---

## 十、开发约定

- 设备相关代码放在 `lib/protocol/<device>/`，不要往 `lib/controller/ble/` 里塞设备逻辑
- 协议帧构造保持纯函数，便于单测
- UI 状态读取 Rx 时必须放在 `Obx` 闭包内（`LayoutBuilder` 内读取不会被追踪）
- 新增协议后同步更新本文档的「支持的设备协议」表

---

## 十一、许可

本项目暂未附带开源许可证。如需开源，请补充 `LICENSE` 文件（如 MIT / Apache-2.0）并在此说明。
