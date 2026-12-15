import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/sheet/contents/category_picker_sheet_content.dart';
import 'package:yuan/database/category/category_record.dart'
    show CategoryIconKind, CategoryKind, CategoryRecord;
import 'package:yuan/service/category/category_controller.dart';

/// 【所属模块】components/sheet/contents · 分类数据 → 选择器候选项适配器
/// 【实现功能】从 [CategoryController] 读可见支出分类，把每条
///   `CategoryRecord.icon` 原样映射成 [CategoryPick]：内置矢量图标走
///   `AppIcons.categoryIcon`、上传图片走 `ImageRef`、坏数据退名称首字。
///   账户绑定支出类型与后续「记支出选分类」共用这一处映射，**图标永远是
///   用户在新增分类里选/传的那个**，不在业务页重复写一套图标表。
/// 【使用限制】必须在有 `Provider<CategoryController>` 的页面上下文调用
///   （内部 `context.read`）；只读，不修改分类、不写库。本适配器依赖
///   database / service 层，故刻意**不进** `components.dart` 桶导出，业务页
///   需显式 `import 'package:yuan/components/sheet/contents/category_pick_adapter.dart';`。
///   只取支出分类；收入分类需另传 kind 时请扩展本函数，不要就地复制映射。
/// 【入参与结果】[context] 必填；返回 `List<CategoryPick<Object>>`，value 为
///   分类 `id`（无 id 时用 0，业务层应保证持久化分类都有 id）。列表不可增长，
///   可直接传给 `CategoryPickerSheetContent.show` / `showOne` 的 [items]。
/// 【异常与调用方处理】不抛异常；Controller 未注入时 `context.read` 会抛
///   `ProviderNotFoundException`，属装配错误，由调用方在页面入口保证注入。
///   分类列表为空时返回空列表 —— 调用方需自行决定空态提示，本函数不编造
///   占位分类，也不替业务层拦截空列表保存。
List<CategoryPick<Object>> expenseCategoryPicks(BuildContext context) =>
    context
        .read<CategoryController>()
        .visible(CategoryKind.expense)
        .map((CategoryRecord c) => CategoryPick<Object>(
              value: c.id ?? 0,
              label: c.name,
              icon: c.icon.kind == CategoryIconKind.icon
                  ? AppIcons.categoryIcon(c.icon.value)
                  : null,
              image: c.icon.imageRef,
              fallbackText: c.name.isEmpty ? '·' : c.name.substring(0, 1),
            ))
        .toList(growable: false);
