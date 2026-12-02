import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class CourseSummary {
  const CourseSummary({
    required this.id,
    required this.title,
    required this.description,
    required this.lessonCount,
    this.userScore,
    required this.passed,
    this.completedAt,
    this.certificationCode,
  });

  final String id;
  final String title;
  final String description;
  final int lessonCount;
  final double? userScore;
  final bool passed;
  final DateTime? completedAt;
  final String? certificationCode;

  factory CourseSummary.fromJson(Map<String, dynamic> json) => CourseSummary(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String,
    lessonCount: json['lessonCount'] as int? ?? 0,
    userScore: json['userScore'] != null
        ? (json['userScore'] as num).toDouble()
        : null,
    passed: json['passed'] as bool? ?? false,
    completedAt: json['completedAt'] != null
        ? DateTime.tryParse(json['completedAt'].toString())
        : null,
    certificationCode: json['certificationCode'] as String?,
  );
}

class LessonItem {
  const LessonItem({
    required this.id,
    required this.courseId,
    required this.title,
    required this.content,
    required this.sortOrder,
  });

  final String id;
  final String courseId;
  final String title;
  final String content;
  final int sortOrder;

  factory LessonItem.fromJson(Map<String, dynamic> json) => LessonItem(
    id: json['id'] as String,
    courseId: json['courseId'] as String,
    title: json['title'] as String,
    content: json['content'] as String,
    sortOrder: json['sortOrder'] as int? ?? 1,
  );
}

class QuizQuestionItem {
  const QuizQuestionItem({
    required this.id,
    required this.question,
    required this.options,
  });

  final int id;
  final String question;
  final List<String> options;

  factory QuizQuestionItem.fromJson(Map<String, dynamic> json) =>
      QuizQuestionItem(
        id: json['id'] as int,
        question: json['question'] as String,
        options: (json['options'] as List<dynamic>).cast<String>(),
      );
}

class CourseDetail {
  const CourseDetail({
    required this.id,
    required this.title,
    required this.description,
    required this.lessons,
    required this.quiz,
  });

  final String id;
  final String title;
  final String description;
  final List<LessonItem> lessons;
  final List<QuizQuestionItem> quiz;

  factory CourseDetail.fromJson(Map<String, dynamic> json) => CourseDetail(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String,
    lessons: (json['lessons'] as List<dynamic>)
        .map((e) => LessonItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    quiz: (json['quiz'] as List<dynamic>)
        .map((e) => QuizQuestionItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class QuizResult {
  const QuizResult({
    required this.score,
    required this.passed,
    required this.feedback,
    this.certificationCode,
  });

  final double score;
  final bool passed;
  final String feedback;
  final String? certificationCode;

  factory QuizResult.fromJson(Map<String, dynamic> json) => QuizResult(
    score: (json['score'] as num).toDouble(),
    passed: json['passed'] as bool,
    feedback: json['feedback'] as String,
    certificationCode: json['certificationCode'] as String?,
  );
}

class TrainingRepository {
  TrainingRepository(this._api);

  final ApiClient _api;

  Future<List<CourseSummary>> listCourses() async {
    try {
      final response = await _api.get<List<dynamic>>('/api/training/courses');
      return (response.data ?? const [])
          .cast<Map<String, dynamic>>()
          .map(CourseSummary.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<CourseDetail> getCourseDetail(String courseId) async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/training/courses/$courseId',
      );
      return CourseDetail.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<QuizResult> submitQuiz(String courseId, List<int> answers) async {
    try {
      final response = await _api.post<Map<String, dynamic>>(
        '/api/training/courses/$courseId/quiz',
        data: {'answers': answers},
      );
      return QuizResult.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
