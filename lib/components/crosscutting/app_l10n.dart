/// 【所属模块】components/crosscutting · 文案统一出口
/// 【实现功能】表单必填提示、校验错误、四态文案、刷新状态文案与异常清洗兜底文案全部经此取，组件内禁止拼中文；本文件是唯一允许写中文文案的组件层文件。
/// 【使用限制】与 AppConfig.locale 联动，新增文案先加 key 再使用；`tr` 未命中时返回 key 本身，禁止回退成硬编码中文；日期/数字格式化走 intl，不在此层实现。
/// 【入参与结果】`tr(key, {args})` 返回替换 `{name}` 占位后的文案；静态 getter 返回常用文案（required / empty / error / noNetwork / retry / loading / pullToRefresh / canRelease / refreshing / complete）。
/// 【异常与调用方处理】不抛异常；未命中 key 时返回 key 本身，调用方需自行在 debug 模式断言或补齐词条。
class AppL10n {
  const AppL10n._();
  static const Map<String, String> _zh = <String, String>{
    'form.required': '请填写{label}',
    'pageState.empty': '暂无数据',
    'pageState.error': '加载失败',
    'pageState.noNetwork': '网络不可用',
    'pageState.retry': '重试',
    'pageState.loading': '加载中……',
    'pageState.pullToRefresh': '下拉刷新',
    'pageState.canRelease': '释放立即刷新',
    'pageState.refreshing': '正在刷新……',
    'pageState.complete': '刷新成功',
    'form.minLen': '至少 {n} 个字',
    'form.maxLen': '最多 {n} 个字',
    'form.min': '不能小于 {n}',
    'form.max': '不能大于 {n}',
    'common.close': '关闭',
    'common.cancel': '取消',
    'common.confirm': '确定',
    'common.progress': '进度',
    'common.page': '页面',
    'common.fab': '悬浮操作',
    'common.submit': '提交',
    'common.loadMore': '加载更多',
    'error.generic': '操作未完成，请稍后重试',
  };

  static String tr(String key, {Map<String, Object?>? args}) {
    var text = _zh[key] ?? key;
    args?.forEach((k, v) => text = text.replaceAll('{$k}', '$v'));
    return text;
  }

  static String required(String label) =>
      tr('form.required', args: {'label': label});
  static String get empty => tr('pageState.empty');
  static String get error => tr('pageState.error');
  static String get noNetwork => tr('pageState.noNetwork');
  static String get retry => tr('pageState.retry');
  static String get loading => tr('pageState.loading');
  static String get pullToRefresh => tr('pageState.pullToRefresh');
  static String get canRelease => tr('pageState.canRelease');
  static String get refreshing => tr('pageState.refreshing');
  static String get complete => tr('pageState.complete');
  static String get close => tr('common.close');
  static String get cancel => tr('common.cancel');
  static String get confirm => tr('common.confirm');
  static String get progress => tr('common.progress');
  static String get page => tr('common.page');
  static String get fab => tr('common.fab');
  static String get submit => tr('common.submit');
  static String get loadMore => tr('common.loadMore');

  /// 异常清洗后的通用兜底文案：原始错误属内部错误 / 堆栈时不向用户暴露。
  static String get genericError => tr('error.generic');
}
