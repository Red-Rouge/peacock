/// 网页页注册的返回处理器。
///
/// 返回 `true` 表示这次返回已经被网页消费（比如网页后退、切回上一个界面），
/// 外层的 [ExitGuard] 不再走"再滑一次退出"。
typedef WebBackHandler = Future<bool> Function();

class WebBackHandlerRegistry {
  WebBackHandlerRegistry._();

  static WebBackHandler? handler;
}
