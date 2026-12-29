import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/session_state.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/courses/presentation/library_screen.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';

import '../../helpers/fakes.dart';
import '../../helpers/widget_test_harness.dart';

class _AuthenticatedSessionController extends SessionController {
  _AuthenticatedSessionController(this._user);

  final SessionUser _user;

  @override
  SessionState build() => SessionState(
    status: SessionStatus.authenticated,
    user: _user,
    sessionGeneration: 1,
  );
}

class _FakeCourseRepository implements CourseRepository {
  final List<CourseModel> _courses = <CourseModel>[];
  int _nextId = 1;
  bool offline = false;

  @override
  Future<List<CourseModel>> readCached(String userId) async =>
      List<CourseModel>.from(_courses);

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async {
    if (offline) {
      return const Failure<List<CourseModel>>(
        NetworkError(message: 'No network.'),
      );
    }
    return Success<List<CourseModel>>(List<CourseModel>.from(_courses));
  }

  @override
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) async {
    final now = DateTime.utc(2026, 12, 25);
    final course = CourseModel(
      id: courseId ?? 'course-${_nextId++}',
      userId: userId,
      name: name,
      description: description,
      colorHex: colorHex,
      createdAt: now,
      updatedAt: now,
    );
    _courses
      ..removeWhere((item) => item.id == course.id)
      ..add(course);
    return Success<CourseModel>(course);
  }

  @override
  Future<Result<void>> delete(String userId, String courseId) async {
    _courses.removeWhere((item) => item.id == courseId);
    return const Success<void>(null);
  }
}

class _FakeDocumentRepository implements DocumentRepository {
  bool offline = false;

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async => const <DocumentModel>[];

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async {
    if (offline) {
      return const Failure<List<DocumentModel>>(
        NetworkError(message: 'No network.'),
      );
    }
    return const Success<List<DocumentModel>>(<DocumentModel>[]);
  }

  @override
  Future<Result<DocumentModel>> upload({
    required String userId,
    required String courseId,
    required String filename,
    required List<int> bytes,
  }) async => throw UnimplementedError();

  @override
  Future<Result<DocumentModel>> refreshStatus(
    String userId,
    DocumentModel document,
  ) async => Success<DocumentModel>(document);

  @override
  Future<Result<void>> delete(String userId, String documentId) async =>
      const Success<void>(null);

  @override
  Future<Result<List<int>>> readPdf(String documentId) async =>
      const Success<List<int>>(<int>[]);
}

Future<void> _pumpLibraryScreen(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  Size surfaceSize = const Size(360, 800),
  double textScale = 1.0,
  bool offline = false,
}) async {
  tester.view.physicalSize = surfaceSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final user = makeTestUser();
  final courseRepository = _FakeCourseRepository()..offline = offline;
  final documentRepository = _FakeDocumentRepository()..offline = offline;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionControllerProvider.overrideWith(
          () => _AuthenticatedSessionController(user),
        ),
        courseRepositoryProvider.overrideWithValue(courseRepository),
        documentRepositoryProvider.overrideWithValue(documentRepository),
      ],
      child: MaterialApp(
        theme: buildSmartStudyTestTheme(brightness),
        home: MediaQuery(
          data: MediaQueryData(
            size: surfaceSize,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const LibraryScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows a subtle offline notice after refresh fails', (tester) async {
    await _pumpLibraryScreen(tester, offline: true);

    expect(find.textContaining('Không có kết nối mạng.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tạo môn học mới không gây lỗi dispose/unmount khi đóng dialog', (
    tester,
  ) async {
    await _pumpLibraryScreen(tester);

    await tester.tap(find.text('Tạo môn'));
    await tester.pumpAndSettle();

    expect(find.text('Tạo môn học'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tên môn học'),
      'Cấu trúc dữ liệu',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Tạo môn học'), findsNothing);
    expect(find.text('Cấu trúc dữ liệu'), findsOneWidget);
  });

  testWidgets('hủy dialog tạo môn học không gây lỗi dispose/unmount', (
    tester,
  ) async {
    await _pumpLibraryScreen(tester);

    await tester.tap(find.text('Tạo môn'));
    await tester.pumpAndSettle();

    expect(find.text('Tạo môn học'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Hủy'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Tạo môn học'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'chỉ hiện đúng 1 dấu tích màu, vùng chạm >=48dp (${brightness.name}, 360dp, 1.3x)',
      (tester) async {
        await _pumpLibraryScreen(
          tester,
          brightness: brightness,
          surfaceSize: const Size(360, 800),
          textScale: 1.3,
        );

        await tester.tap(find.text('Tạo môn'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        expect(find.text('Xanh dương'), findsOneWidget);

        for (var i = 0; i < 5; i++) {
          final swatch = find.byKey(ValueKey('course_color_$i'));
          expect(swatch, findsOneWidget);
          expectMinTouchTarget(tester, swatch);
        }

        await tester.tap(find.byKey(const ValueKey('course_color_1')));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        expect(find.text('Xanh lá'), findsOneWidget);
      },
    );
  }
}
