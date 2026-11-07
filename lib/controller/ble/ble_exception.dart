enum BleErrorCode {
  notConnected,
  channelNotReady,
  notifyFailed,
  emptyPayload,
  valueTooLong,
  writeTimeout,
  writeFailed,
  responseTimeout,
  aborted,
  queueFull,
  connectionLimitReached,

  linkUnhealthy,
}

class BleException implements Exception {
  const BleException(this.code, this.message, {this.cause});

  final BleErrorCode code;
  final String message;
  final Object? cause;

  String get friendly {
    switch (code) {
      case BleErrorCode.notConnected:
        return '设备未连接';
      case BleErrorCode.channelNotReady:
        return '通道未就绪，请重新连接';
      case BleErrorCode.notifyFailed:
        return '订阅通知失败，请重试或重连';
      case BleErrorCode.emptyPayload:
        return '发送内容为空';
      case BleErrorCode.valueTooLong:
        return '单包数据超出通道容量';
      case BleErrorCode.writeTimeout:
        return '写入超时，请靠近设备后重试';
      case BleErrorCode.writeFailed:
        return '发送失败：$message';
      case BleErrorCode.responseTimeout:
        return '等待设备应答超时';
      case BleErrorCode.aborted:
        return '发送已取消：$message';
      case BleErrorCode.queueFull:
        return '发送队列已满，请稍后再试';
      case BleErrorCode.connectionLimitReached:
        return '同时连接的设备数已达上限，请先断开其他设备';
      case BleErrorCode.linkUnhealthy:
        return '连接不稳定：$message';
    }
  }

  @override
  String toString() => 'BleException(${code.name}): $message';
}
