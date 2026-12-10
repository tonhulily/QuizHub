import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/utils/json_utils.dart';
import '../models/class_models.dart';
import '../models/exam_models.dart';

class ClassRepository {
  final ApiClient _api;
  ClassRepository(this._api);
  Future<List<CourseClassModel>> myClasses() =>
      _api.get<List<CourseClassModel>>(
        ApiEndpoints.lecturerMyClasses,
        parser: (d) => J.list(d, CourseClassModel.fromJson),
      );

  Future<List<ClassStudent>> students(int courseClassId) =>
      _api.get<List<ClassStudent>>(
        ApiEndpoints.lecturerClassStudents(courseClassId),
        parser: (d) => J.list(d, ClassStudent.fromJson),
      );

  Future<AssignResult> addStudents(
    int courseClassId,
    List<String> studentCodes,
  ) => _api.post<AssignResult>(
    ApiEndpoints.lecturerClassStudents(courseClassId),
    body: {'student_codes': studentCodes},
    parser: (d) => AssignResult.fromJson(J.asMap(d) ?? const {}),
  );
}
