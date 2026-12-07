import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/network/api_client.dart';
import 'package:quizhub/data/models/class_models.dart';
import 'package:quizhub/data/models/exam_models.dart';
import 'package:quizhub/data/repositories/class_repository.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/features/classroom/view/class_detail_view.dart';
import 'package:quizhub/features/classroom/view/my_classes_view.dart';

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeClasses extends ClassRepository {
  _FakeClasses() : super(_NoApi());
  final List<CourseClassModel> classes = [
    const CourseClassModel(
      courseClassId: 103,
      classCode: '171151',
      subjectId: 2,
      subjectCode: 'IT4409',
      subjectName: 'Công nghệ Web',
      semesterName: '20261',
      totalStudents: 6,
    ),
  ];
  final List<ClassStudent> roster = [
    const ClassStudent(
      userId: 1,
      studentCode: '20235650',
      fullName: 'Nguyễn Tuấn Anh',
      email: 'Anh.NT235650@sis.hust.edu.vn',
    ),
  ];
  List<String>? added;
  AssignResult nextResult = const AssignResult(enrolled: 2);

  @override
  Future<List<CourseClassModel>> myClasses() async => List.of(classes);
  @override
  Future<List<ClassStudent>> students(int courseClassId) async =>
      List.of(roster);
  @override
  Future<AssignResult> addStudents(int id, List<String> codes) async {
    added = codes;
    return nextResult;
  }
}

Future<void> _pump(WidgetTester tester, _FakeClasses repo, Widget home) async {
  tester.view
    ..physicalSize = const Size(400, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await getIt.reset();
  getIt.registerSingleton<ClassRepository>(repo);
  addTearDown(getIt.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      builder: EasyLoading.init(),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('mô hình', () {
    test('tách MSSV theo khoảng trắng, dấu phẩy, xuống dòng và bỏ trùng', () {
      expect(parseStudentCodes(' 20235184,20235185;\n20235186  20235184 \n'), [
        '20235184',
        '20235185',
        '20235186',
      ]);
      expect(parseStudentCodes('  \n , '), isEmpty);
    });

    test('kết quả gán đọc đủ số liệu và nêu mã không tồn tại', () {
      final r = AssignResult.fromJson({
        'total_enrolled': 3,
        'already_enrolled_count': 1,
        'not_found_count': 2,
        'not_found_codes': ['20239999', 20238888],
      });
      expect(r.enrolled, 3);
      expect(r.notFoundCodes, ['20239999', '20238888']);
      expect(
        r.summary,
        'Đã thêm 3 sinh viên · 1 đã có sẵn trong lớp · '
        '2 mã không tồn tại (20239999, 20238888)',
      );
    });

    test('sinh viên trong lớp đọc theo phản hồi thật', () {
      final s = ClassStudent.fromJson({
        'user_id': 144,
        'student_code': '20235650',
        'full_name': 'Nguyễn Tuấn Anh',
        'email': 'Anh.NT235650@sis.hust.edu.vn',
        'enrolled_at': '2026-11-27T12:52:56.555043Z',
      });
      expect(s.studentCode, '20235650');
      expect(s.enrolledAt, isNotNull);
    });
  });

  group('lọc sinh viên trong lớp', () {
    const roster = [
      ClassStudent(
        userId: 1,
        studentCode: '20235184',
        fullName: 'Mai Tố Như',
        email: 'Nhu.MT235184@sis.hust.edu.vn',
      ),
      ClassStudent(
        userId: 2,
        studentCode: '20235650',
        fullName: 'Nguyễn Tuấn Anh',
        email: 'Anh.NT235650@sis.hust.edu.vn',
      ),
      ClassStudent(
        userId: 3,
        studentCode: '20235635',
        fullName: 'Bùi Tuấn Anh',
      ),
    ];

    test('gõ không dấu vẫn tìm được tên có dấu', () {
      expect(foldVietnamese('Nguyễn Đỗ Hồng Nhân'), 'nguyen do hong nhan');
      expect(filterStudents(roster, 'nhu').map((s) => s.userId), [1]);
      expect(filterStudents(roster, 'TUẤN ANH').map((s) => s.userId), [2, 3]);
    });

    test('tìm theo MSSV, email và nhiều từ khoá phải khớp tất cả', () {
      expect(filterStudents(roster, '235650').map((s) => s.userId), [2]);
      expect(filterStudents(roster, 'sis.hust').map((s) => s.userId), [1, 2]);
      expect(filterStudents(roster, 'tuan 2023563').map((s) => s.userId), [3]);
      expect(filterStudents(roster, 'khongco'), isEmpty);
    });

    test('ô trống thì giữ nguyên danh sách', () {
      expect(filterStudents(roster, '   '), roster);
    });

    testWidgets('gõ vào ô tìm kiếm thì danh sách thu hẹp kèm số lượng', (
      tester,
    ) async {
      final repo = _FakeClasses()..roster.addAll(roster);
      await _pump(
        tester,
        repo,
        const ClassDetailView(
          courseClass: CourseClassModel(
            courseClassId: 103,
            classCode: '171151',
          ),
        ),
      );
      expect(find.text('Bùi Tuấn Anh'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'tuan anh');
      await tester.pumpAndSettle();
      expect(find.text('Bùi Tuấn Anh'), findsOneWidget);
      expect(find.text('Mai Tố Như'), findsNothing);
      expect(find.text('3/4 sinh viên'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Không có sinh viên phù hợp'), findsOneWidget);
    });
  });

  group('màn Lớp của tôi', () {
    testWidgets('hiện lớp mình phụ trách kèm sĩ số', (tester) async {
      await _pump(tester, _FakeClasses(), const MyClassesView());
      expect(find.text('Lớp 171151'), findsOneWidget);
      expect(find.textContaining('6 sinh viên'), findsOneWidget);
    });

    testWidgets('chưa được gán lớp: báo rõ và không cho tự tạo', (
      tester,
    ) async {
      final repo = _FakeClasses()..classes.clear();
      await _pump(tester, repo, const MyClassesView());
      expect(find.text('Bạn chưa được gán lớp nào'), findsOneWidget);
      expect(find.textContaining('liên hệ quản trị viên'), findsOneWidget);
      expect(find.text('Tạo lớp'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
    });
  });

  group('màn chi tiết lớp', () {
    const cls = CourseClassModel(
      courseClassId: 103,
      classCode: '171151',
      subjectCode: 'IT4409',
      subjectName: 'Công nghệ Web',
      semesterName: '20261',
    );

    testWidgets('liệt kê sinh viên với MSSV và email', (tester) async {
      await _pump(
        tester,
        _FakeClasses(),
        const ClassDetailView(courseClass: cls),
      );
      expect(find.text('Nguyễn Tuấn Anh'), findsOneWidget);
      expect(
        find.textContaining('20235650 · Anh.NT235650@sis.hust.edu.vn'),
        findsOneWidget,
      );
      expect(find.text('1 sinh viên'), findsOneWidget);
    });

    testWidgets('thêm sinh viên gửi danh sách MSSV đã tách và bỏ trùng', (
      tester,
    ) async {
      final repo = _FakeClasses();
      await _pump(tester, repo, const ClassDetailView(courseClass: cls));

      await tester.tap(find.text('Thêm sinh viên'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(TextField),
        ),
        '20235184, 20235185\n20235184',
      );
      await tester.pumpAndSettle();
      expect(find.text('2 MSSV'), findsOneWidget);
      await tester.tap(find.text('Thêm 2 sinh viên'));
      await tester.pumpAndSettle();

      expect(repo.added, ['20235184', '20235185']);
    });

    testWidgets('có mã không tồn tại thì hiện hộp thoại kết quả', (
      tester,
    ) async {
      final repo = _FakeClasses()
        ..nextResult = const AssignResult(
          enrolled: 1,
          notFoundCodes: ['20239999'],
        );
      await _pump(tester, repo, const ClassDetailView(courseClass: cls));

      await tester.tap(find.text('Thêm sinh viên'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(TextField),
        ),
        '20235184 20239999',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm 2 sinh viên'));
      await tester.pumpAndSettle();

      expect(find.text('Kết quả thêm sinh viên'), findsOneWidget);
      expect(find.textContaining('20239999'), findsOneWidget);
    });
  });
}