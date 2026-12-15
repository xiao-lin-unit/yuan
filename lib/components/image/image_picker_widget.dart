import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:yuan/components/components.dart' show AppFeedback, AppErrorText;
import 'package:yuan/service/image/image_category.dart';
import 'package:yuan/service/image/image_policy.dart';
import 'package:yuan/service/image/image_ref.dart';
import 'package:yuan/service/image/image_validator.dart';
import 'package:yuan/styles/theme_tokens.dart';

import 'package:yuan/components/icons/app_icons.dart';

import 'package:yuan/components/image/app_image.dart';
import 'package:yuan/styles/spec/app_spec.dart';

// ── 组件私有样式（只服务本文件）────────────────────────────────
const double _kAddIconSize = 32;
const double _kCloseIconSize = 14;
const double _kBadgePadding = AppSpacingSpec.gapBadgeInner;
const double _kBadgeOffset = AppSpacingSpec.badgeOffset;
const double _kProgressRatio = 0.32;
const int _kCacheScale = 2;

// 兼容旧 import：ImageShape 现在由统一展示组件定义
// export 'app_image.dart' show ImageShape, AppImageRef;

/// ================== 单图组件 ==================
///
/// 输入：已存图片的 [initialRef]（由统一展示组件渲染）
/// 输出：[imageUndefined] 不会出现；[ImageCandidate] = 换了新图，null = 清空
///
/// 组件只管「选 + 预览」，压缩/校验走 ImagePolicy，落盘由业务层
/// 调 ImageService 完成 —— 组件本身永不碰数据库、永不拼路径。
class SingleImagePickerWidget extends StatefulWidget {
  /// 已持久化的图片引用
  final ImageRef? initialRef;

  /// false = 纯预览，不显示上传/删除控件
  final bool enableUpload;

  /// 决定压缩尺寸、画质、体积、格式上限
  final ImageCategory category;

  final double size;
  final ImageShape shape;
  final double radius;

  /// 无图且不可上传时的占位
  final Widget? placeholder;

  /// ImageCandidate = 新图；null = 删除/清空
  final ValueChanged<Object?> onImageChanged;

  const SingleImagePickerWidget({
    super.key,
    this.initialRef,
    this.enableUpload = true,
    this.category = ImageCategory.avatar,
    this.size = 80,
    this.shape = ImageShape.rect,
    this.radius = 8,
    this.placeholder,
    required this.onImageChanged,
  });

  @override
  State<SingleImagePickerWidget> createState() =>
      _SingleImagePickerWidgetState();
}

class _SingleImagePickerWidgetState extends State<SingleImagePickerWidget> {
  ImageCandidate? _candidate;

  /// true = 用户主动删掉/清空了已有图，此时不再回显 initialRef
  bool _cleared = false;

  bool _busy = false;
  final ImagePicker _picker = ImagePicker();

  ImagePolicy get _policy => ImagePolicy.of(widget.category);

  @override
  void didUpdateWidget(covariant SingleImagePickerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 外部引用真的换了才重置本地编辑态，避免普通 rebuild 冲掉刚选的图
    if (oldWidget.initialRef != widget.initialRef) {
      _candidate = null;
      _cleared = false;
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    AppFeedback.of(context).error(msg);
  }

  Future<void> _pickImage() async {
    if (!widget.enableUpload || _busy) return;
    setState(() => _busy = true);

    try {
      final policy = _policy;
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: policy.maxLongSide,
        maxHeight: policy.maxLongSide,
        imageQuality: policy.imageQuality,
      );
      if (picked == null) return; // 用户取消

      final candidate = await ImageValidator.validateWithFile(
        file: File(picked.path),
        policy: policy,
      );

      if (!mounted) return;
      setState(() {
        _candidate = candidate;
        _cleared = false;
      });
      widget.onImageChanged(candidate);
    } catch (e) {
      _showError(AppErrorText.of(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _removeImage() {
    setState(() {
      _candidate = null;
      _cleared = true;
    });
    widget.onImageChanged(null);
  }

  BorderRadius get _borderRadius => widget.shape == ImageShape.circle
      ? BorderRadius.circular(widget.size / 2)
      : BorderRadius.circular(widget.radius);

  Widget _buildUploadBox() {
    final cs = AppColorSpec.global(context);
    return GestureDetector(
      onTap: _busy ? null : _pickImage,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          borderRadius: _borderRadius,
          border: AppBorderSpec.outlineOf(cs),
          color: cs.surfaceContainerLow,
        ),
        child: _busy
            ? Center(
                child: SizedBox(
                  width: widget.size * _kProgressRatio,
                  height: widget.size * _kProgressRatio,
                  child: const CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : Icon(AppIcons.add, size: _kAddIconSize, color: cs.onSurfaceVariant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = AppColorSpec.global(context);
    final candidate = _candidate;
    final hasNew = candidate != null;
    final hasStored = !_cleared && widget.initialRef != null;
    final hasImage = hasNew || hasStored;

    if (hasImage) {
      final Widget picture = hasNew
          ? Image.memory(
              candidate.bytes,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              cacheWidth: (widget.size * _kCacheScale).toInt(),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const Icon(AppIcons.brokenImage),
            )
          : AppImageRef(
              ref: widget.initialRef,
              size: widget.size,
              shape: widget.shape,
              radius: widget.radius,
              placeholder: widget.placeholder,
            );

      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            widget.shape == ImageShape.circle
                ? ClipOval(child: picture)
                : ClipRRect(
                    borderRadius: _borderRadius,
                    child: picture,
                  ),
            if (widget.enableUpload)
              Positioned(
                top: _kBadgeOffset,
                right: _kBadgeOffset,
                child: GestureDetector(
                  onTap: _removeImage,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.all(_kBadgePadding),
                    decoration: BoxDecoration(
                      color: cs.inverseSurface,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(AppIcons.clear, size: _kCloseIconSize, color: cs.onInverseSurface),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (widget.enableUpload) return _buildUploadBox();

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: widget.placeholder ??
          ClipRRect(
            borderRadius: _borderRadius,
            child: Container(color: cs.surfaceContainerHighest),
          ),
    );
  }
}

/// ================== 多图组件 ==================
///
/// 输出 `List<ImageEntry>`：StoredImage = 原有图，NewImage = 本次新选。
/// 业务层把它整体交给 ImageService.plan，与单图走完全相同的落盘/回滚逻辑。
class MultiImagePickerWidget extends StatefulWidget {
  final List<ImageRef> initialRefs;

  final bool enableUpload;
  final int maxCount;
  final ImageCategory category;

  final double size;
  final ImageShape shape;
  final double radius;

  final Widget? fullPlaceholder;

  final ValueChanged<List<ImageEntry>> onImagesChanged;

  const MultiImagePickerWidget({
    super.key,
    this.initialRefs = const [],
    this.enableUpload = true,
    this.maxCount = 9,
    this.category = ImageCategory.receipt,
    this.size = 80,
    this.shape = ImageShape.rect,
    this.radius = 8,
    this.fullPlaceholder,
    required this.onImagesChanged,
  });

  @override
  State<MultiImagePickerWidget> createState() =>
      _MultiImagePickerWidgetState();
}

class _MultiImagePickerWidgetState extends State<MultiImagePickerWidget> {
  late List<ImageEntry> _entries;
  bool _busy = false;
  final ImagePicker _picker = ImagePicker();

  ImagePolicy get _policy => ImagePolicy.of(widget.category);

  @override
  void initState() {
    super.initState();
    _entries = widget.initialRefs.map((r) => StoredImage(r)).toList();
  }

  @override
  void didUpdateWidget(covariant MultiImagePickerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialRefs != widget.initialRefs) {
      _entries = widget.initialRefs.map((r) => StoredImage(r)).toList();
    }
  }

  bool get _isFull => _entries.length >= widget.maxCount;

  void _showError(String msg) {
    if (!mounted) return;
    AppFeedback.of(context).error(msg);
  }

  void _notify() => widget.onImagesChanged(List.unmodifiable(_entries));

  Future<void> _pickImages() async {
    if (!widget.enableUpload || _busy || _isFull) return;
    setState(() => _busy = true);

    try {
      final policy = _policy;
      final remain = widget.maxCount - _entries.length;
      final pickedList = await _picker.pickMultiImage(
        maxWidth: policy.maxLongSide,
        maxHeight: policy.maxLongSide,
        imageQuality: policy.imageQuality,
      );
      if (pickedList.isEmpty) return;

      final added = <ImageEntry>[];
      final errors = <String>[];

      for (final picked in pickedList.take(remain)) {
        try {
          final candidate = await ImageValidator.validateWithFile(
            file: File(picked.path),
            policy: policy,
          );
          added.add(NewImage(candidate));
        } catch (e) {
          errors.add(AppErrorText.of(e)); // 单张失败不影响其余张
        }
      }

      if (!mounted) return;

      if (added.isNotEmpty) {
        setState(() => _entries = [..._entries, ...added]);
        _notify();
      }

      if (pickedList.length > remain) {
        _showError(
          '最多上传 ${widget.maxCount} 张，本次仅添加 $remain 张，'
          '其余 ${pickedList.length - remain} 张未添加',
        );
      } else if (errors.isNotEmpty) {
        _showError(errors.first);
      }
    } catch (e) {
      _showError(AppErrorText.of(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _removeImage(int index) {
    setState(() => _entries = List<ImageEntry>.from(_entries)..removeAt(index));
    _notify();
  }

  Widget _buildUploadBox() {
    final cs = AppColorSpec.global(context);
    return GestureDetector(
      onTap: _busy ? null : _pickImages,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(
            widget.shape == ImageShape.circle ? widget.size / 2 : widget.radius,
          ),
          border: AppBorderSpec.outlineOf(cs),
          color: cs.surfaceContainerLow,
        ),
        child: _busy
            ? Center(
                child: SizedBox(
                  width: widget.size * _kProgressRatio,
                  height: widget.size * _kProgressRatio,
                  child: const CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : Icon(AppIcons.add, size: _kAddIconSize, color: cs.onSurfaceVariant),
      ),
    );
  }

  Widget _buildDisabledBox() {
    final cs = AppColorSpec.global(context);
    return widget.fullPlaceholder ??
        Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: AppBorderSpec.outlineOf(cs),
            color: cs.surfaceContainerLow,
          ),
          child: Icon(AppIcons.block, size: AppIconSize.medium + 2, color: cs.onSurfaceVariant.withValues(alpha: AppOpacity.disabled)),
        );
  }

  @override
  Widget build(BuildContext context) {
    final cs = AppColorSpec.global(context);
    final children = <Widget>[];

    for (var i = 0; i < _entries.length; i++) {
      final entry = _entries[i];
      final Widget picture = entry is StoredImage
          ? AppImageRef(
              ref: entry.ref,
              size: widget.size,
              shape: widget.shape,
              radius: widget.radius,
            )
          : Image.memory(
              (entry as NewImage).candidate.bytes,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              cacheWidth: (widget.size * _kCacheScale).toInt(),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const Icon(AppIcons.brokenImage),
            );

      children.add(
        SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              widget.shape == ImageShape.circle
                  ? ClipOval(child: picture)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(widget.radius),
                      child: picture,
                    ),
              if (widget.enableUpload)
                Positioned(
                  top: _kBadgeOffset,
                  right: _kBadgeOffset,
                  child: GestureDetector(
                    onTap: () => _removeImage(i),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      padding: const EdgeInsets.all(_kBadgePadding),
                      decoration: BoxDecoration(
                      color: cs.inverseSurface,
                      shape: BoxShape.circle,
                    ),
                      child: Icon(AppIcons.clear, size: _kCloseIconSize, color: cs.onInverseSurface),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (widget.enableUpload) {
      children.add(_isFull ? _buildDisabledBox() : _buildUploadBox());
    }

    return Wrap(spacing: 8, runSpacing: 8, children: children);
  }
}
