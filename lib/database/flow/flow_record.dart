import 'package:yuan/service/image/image_validator.dart';
import 'package:yuan/utils/money.dart';

/// 收支类型（一张表、一个字段区分，与 `categories.kind` 同形态）。
enum FlowKind {
  expense('expense', '支出', 'expense'),
  income('income', '收入', 'income');

  const FlowKind(this.dbValue, this.label, this.refType);

  final String dbValue;
  final String label;
  final String refType;

  static FlowKind fromDb(String? value) =>
      value == income.dbValue ? income : expense;
}

/// 支出专属的报销标记；收入恒 none。
enum FlowReimburseState {
  none('none', '不报销'),
  pending('pending', '待报销'),
  settled('settled', '已报销');

  const FlowReimburseState(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static FlowReimburseState fromDb(String? value) => switch (value) {
        'pending' => pending,
        'settled' => settled,
        _ => none,
      };
}

/// 一条收支单据（落库行）。
///
/// 【真源】资金变动的唯一真源是 `account_entries.amount`；本单据的
/// [amount] 与之同事务写入、值恒等，只供品类 / 报销 / 日期拆解（F2-a）。
/// 【不可变】单据不提供编辑，`updatedAt` 恒等于 `createdAt`、
/// [revision] 恒 1；改错了删除后重新记一笔（F5 / F13）。
class FlowRecord {
  const FlowRecord({
    this.id,
    this.bookId = 'default',
    required this.kind,
    required this.amount,
    required this.categoryId,
    required this.accountId,
    required this.occurredAt,
    this.counterparty = '',
    this.note = '',
    this.imageRef,
    this.taxable = false,
    this.reimburseState = FlowReimburseState.none,
    this.reimburseOf,
    this.settleEntryType = '',
    required this.createdAt,
    this.revision = 1,
  });

  final int? id;
  final String bookId;
  final FlowKind kind;
  final double amount;
  final int categoryId;
  final int accountId;
  final DateTime occurredAt;
  final String counterparty;
  final String note;
  final String? imageRef;
  final bool taxable;
  final FlowReimburseState reimburseState;
  final int? reimburseOf;
  final String settleEntryType;
  final DateTime createdAt;
  final int revision;

  /// 可计支出（进品类拆解与月/周/日总额）；信用卡消费当天不计（F9-b）。
  bool get countableExpense => settleEntryType == 'expense';

  /// 可计收入（进收入拆解）；报销到账的冲减单不计收入统计（F10-a）。
  bool get countableIncome => settleEntryType == 'income' && reimburseOf == null;

  bool get isCreditSpend => settleEntryType == 'credit_spend';

  /// 整数分，供统计与删除回滚用：金额累加一律不走 double（统-17）。
  int get amountCents => Money.centsOf(amount);

  static DateTime _date(Object? v) => v is int
      ? DateTime.fromMillisecondsSinceEpoch(v)
      : DateTime.fromMillisecondsSinceEpoch(0);

  static FlowRecord fromMap(Map<String, Object?> m) => FlowRecord(
        id: m['id'] as int?,
        bookId: (m['book_id'] as String?) ?? 'default',
        kind: FlowKind.fromDb(m['kind'] as String?),
        amount: Money.yuan(m['amount'] as String?),
        categoryId: (m['category_id'] as int?) ?? 0,
        accountId: (m['account_id'] as int?) ?? 0,
        occurredAt: _date(m['occurred_at']),
        counterparty: (m['counterparty'] as String?) ?? '',
        note: (m['note'] as String?) ?? '',
        imageRef: m['image_ref'] as String?,
        taxable: (m['taxable'] as int?) == 1,
        reimburseState: FlowReimburseState.fromDb(m['reimburse_state'] as String?),
        reimburseOf: m['reimburse_of'] as int?,
        settleEntryType: (m['settle_entry_type'] as String?) ?? '',
        createdAt: _date(m['created_at']),
        revision: (m['revision'] as int?) ?? 1,
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'book_id': bookId,
        'kind': kind.dbValue,
        'amount': Money.fromCents(amountCents, padZeros: true),
        'category_id': categoryId,
        'account_id': accountId,
        'occurred_at': occurredAt.millisecondsSinceEpoch,
        'counterparty': counterparty,
        'note': note,
        'image_ref': imageRef,
        'taxable': taxable ? 1 : 0,
        'reimburse_state': reimburseState.dbValue,
        'reimburse_of': reimburseOf,
        'settle_entry_type': settleEntryType,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': createdAt.millisecondsSinceEpoch,
        'revision': revision,
      };

  FlowRecord copyWith({
    FlowReimburseState? reimburseState,
    int? reimburseOf,
  }) =>
      FlowRecord(
        id: id,
        bookId: bookId,
        kind: kind,
        amount: amount,
        categoryId: categoryId,
        accountId: accountId,
        occurredAt: occurredAt,
        counterparty: counterparty,
        note: note,
        imageRef: imageRef,
        taxable: taxable,
        reimburseState: reimburseState ?? this.reimburseState,
        reimburseOf: reimburseOf ?? this.reimburseOf,
        settleEntryType: settleEntryType,
        createdAt: createdAt,
        revision: revision,
      );
}

/// 记一笔的输入草稿（弹层产出，不写库）。
class FlowRecordDraft {
  const FlowRecordDraft({
    required this.kind,
    required this.amount,
    required this.categoryId,
    required this.accountId,
    required this.occurredAt,
    this.counterparty = '',
    this.note = '',
    this.imageRef,
    this.taxable = false,
    this.reimburseState = FlowReimburseState.none,
    this.imageCandidate,
  });

  final FlowKind kind;
  final double amount;
  final int categoryId;
  final int accountId;
  final DateTime occurredAt;
  final String counterparty;
  final String note;
  final String? imageRef;
  final bool taxable;
  final FlowReimburseState reimburseState;

  /// 小票 / 凭证的新图候选（内存字节），由写入口交给 ImageTransaction 落盘；
  /// 数据库只存 ImageRef 编码，本字段不写库。
  final ImageCandidate? imageCandidate;
}
