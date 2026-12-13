import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/design_tokens.dart';
import '../../../core/widgets/app_feedback.dart';
import 'question_txt_parser.dart';

/// File mẫu đóng gói trong app (cũng là định dạng chuẩn để người dùng copy).
const String questionSampleAsset = 'assets/import/cau_hoi_mau.txt';

/// File người dùng đã chọn: tên + nội dung thô.
typedef PickedTextFile = ({String name, Uint8List bytes});

/// Mở hộp chọn file. Trả về null nếu người dùng huỷ.
/// Test thay hàm này để không phải mở hộp chọn file thật.
@visibleForTesting
Future<PickedTextFile?> Function() pickTextFile = _pickWithFilePicker;

Future<PickedTextFile?> _pickWithFilePicker() async {
  final result = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['txt'],
    withData: true,
  );
  final file = result?.files.singleOrNull;
  if (file == null) return null;
  final bytes = file.bytes ?? await file.xFile.readAsBytes();
  return (name: file.name, bytes: bytes);
}

/// Chọn file .txt rồi đọc câu hỏi. Lỗi (sai đuôi, rỗng, sai mã hoá, không có
/// câu hợp lệ...) được báo bằng hộp thoại tiếng Việt và trả về null.
Future<QuestionImportResult?> pickAndParseQuestionFile(
  BuildContext context,
) async {
  final PickedTextFile? file;
  try {
    file = await pickTextFile();
  } catch (_) {
    if (context.mounted) {
      await showImportError(context, 'Không mở được file. Hãy thử lại.');
    }
    return null;
  }
  if (file == null || !context.mounted) return null;
  try {
    return QuestionTxtParser.parseFile(file.name, file.bytes);
  } on QuestionImportException catch (e) {
    if (context.mounted) {
      await showImportError(context, e.message, issues: e.issues);
    }
  } catch (_) {
    if (context.mounted) {
      await showImportError(context, 'Không đọc được file. Hãy thử lại.');
    }
  }
  return null;
}

/// Hộp báo lỗi khi tải file.
Future<void> showImportError(
  BuildContext context,
  String message, {
  List<ParseIssue> issues = const [],
}) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    icon: const Icon(Icons.error_outline, color: AppColors.error),
    title: const Text('Tải file thất bại'),
    content: _DialogBody(message: message, issues: issues),
    actions: [
      TextButton(
        onPressed: () {
          Navigator.pop(ctx);
          showImportFormatSheet(context);
        },
        child: const Text('Xem định dạng mẫu'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(ctx),
        child: const Text('Đóng'),
      ),
    ],
  ),
);

/// Hộp báo kết quả "Tải file thành công: X câu" (kèm các câu bị bỏ qua).
Future<void> showImportSuccess(
  BuildContext context, {
  required int count,
  List<ParseIssue> issues = const [],
}) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    icon: const Icon(Icons.check_circle_outline, color: AppColors.success),
    title: Text('Tải file thành công: $count câu'),
    content: _DialogBody(
      message: issues.isEmpty
          ? 'Hãy kiểm tra lại các câu vừa thêm trước khi gửi.'
          : 'Bỏ qua ${issues.length} câu sai định dạng. Hãy kiểm tra lại các '
                'câu vừa thêm trước khi gửi.',
      issues: issues,
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
    ],
  ),
);

class _DialogBody extends StatelessWidget {
  final String message;
  final List<ParseIssue> issues;

  const _DialogBody({required this.message, required this.issues});

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          if (issues.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final i in issues.take(10))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• $i',
                  style: small?.copyWith(color: AppColors.error),
                ),
              ),
            if (issues.length > 10)
              Text('… và ${issues.length - 10} lỗi khác.', style: small),
          ],
        ],
      ),
    );
  }
}

/// Bảng "Xem định dạng mẫu": quy tắc + nội dung file mẫu, có nút sao chép.
Future<void> showImportFormatSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _FormatSheet(),
    );

class _FormatSheet extends StatelessWidget {
  const _FormatSheet();

  static const _rules = [
    'Nội dung câu hỏi viết trên 1 dòng.',
    'Mỗi đáp án một dòng: chữ cái, dấu chấm, dấu cách rồi nội dung '
        '(VD: "A. O(1)"). Đánh chữ liên tiếp từ A, ít nhất 2 đáp án, tối đa '
        'tới Z.',
    'Dòng cuối của câu: "ANSWER: " + đúng 1 chữ cái đã có ở trên.',
    'Các câu cách nhau bằng dòng trống (tuỳ chọn).',
    'Lưu file đuôi .txt, mã hoá UTF-8. Mỗi phiên tối đa 50 câu.',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: FutureBuilder<String>(
          future: rootBundle.loadString(questionSampleAsset),
          builder: (context, snap) {
            final sample = snap.data ?? '';
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text('Định dạng file .txt', style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                for (final r in _rules)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('• $r', style: theme.textTheme.bodyMedium),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'File mẫu',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: sample.isEmpty
                          ? null
                          : () async {
                              await Clipboard.setData(
                                ClipboardData(text: sample),
                              );
                              if (context.mounted) {
                                AppFeedback.success(
                                  context,
                                  'Đã sao chép file mẫu.',
                                );
                              }
                            },
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Sao chép'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.backgroundTertiary,
                    borderRadius: BorderRadius.circular(DesignTokens.radiusSM),
                  ),
                  child: snap.connectionState != ConnectionState.done
                      ? const Center(child: CircularProgressIndicator())
                      : SelectableText(
                          sample.isEmpty ? 'Không tải được file mẫu.' : sample,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            height: 1.5,
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
