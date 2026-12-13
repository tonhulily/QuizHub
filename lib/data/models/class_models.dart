import 'package:equatable/equatable.dart';
import '../../core/utils/json_utils.dart';

class ClassStudent extends Equatable {
  final int userId;
  final String studentCode;
  final String fullName;
  final String? email;
  final DateTime? enrolledAt;

  const ClassStudent({
    required this.userId,
    required this.studentCode,
    required this.fullName,
    this.email,
    this.enrolledAt,
  });

  factory ClassStudent.fromJson(Map<String, dynamic> json) => ClassStudent(
    userId: J.intOr(json['user_id']),
    studentCode: J.stringOr(json['student_code']),
    fullName: J.stringOr(json['full_name'], 'Sinh viên'),
    email: J.asString(json['email']),
    enrolledAt: J.asDate(json['enrolled_at']),
  );

  @override
  List<Object?> get props => [userId, studentCode, fullName, email];
}

class AssignResult extends Equatable {
  final int enrolled;
  final int alreadyEnrolled;
  final List<String> notFoundCodes;

  const AssignResult({
    this.enrolled = 0,
    this.alreadyEnrolled = 0,
    this.notFoundCodes = const [],
  });

  factory AssignResult.fromJson(Map<String, dynamic> json) => AssignResult(
    enrolled: J.intOr(json['total_enrolled']),
    alreadyEnrolled: J.intOr(json['already_enrolled_count']),
    notFoundCodes: [
      for (final c in J.asList(json['not_found_codes']))
        if (c != null) c.toString(),
    ],
  );

  String get summary {
    final parts = <String>[
      'Đã thêm $enrolled sinh viên',
      if (alreadyEnrolled > 0) '$alreadyEnrolled đã có sẵn trong lớp',
      if (notFoundCodes.isNotEmpty)
        '${notFoundCodes.length} mã không tồn tại '
            '(${notFoundCodes.join(', ')})',
    ];
    return parts.join(' · ');
  }

  @override
  List<Object?> get props => [enrolled, alreadyEnrolled, notFoundCodes];
}

String foldVietnamese(String input) {
  const from =
      'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const to =
      'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final sb = StringBuffer();
  for (final ch in input.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    sb.write(i < 0 ? ch : to[i]);
  }
  return sb.toString();
}

List<ClassStudent> filterStudents(List<ClassStudent> all, String query) {
  final terms = foldVietnamese(
    query,
  ).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (terms.isEmpty) return all;
  return [
    for (final s in all)
      if (_matchesAll(
        foldVietnamese('${s.fullName} ${s.studentCode} ${s.email ?? ''}'),
        terms,
      ))
        s,
  ];
}

bool _matchesAll(String haystack, List<String> terms) =>
    terms.every(haystack.contains);

List<String> parseStudentCodes(String input) {
  final seen = <String>{};
  return [
    for (final raw in input.split(RegExp(r'[\s,;]+')))
      if (raw.trim().isNotEmpty && seen.add(raw.trim())) raw.trim(),
  ];
}
