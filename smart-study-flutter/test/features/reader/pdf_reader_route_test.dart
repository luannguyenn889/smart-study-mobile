import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/session_state.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/courses/navigation/library_routes.dart';
import 'package:smart_study_flutter/features/courses/presentation/library_screen.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/quiz/navigation/quiz_routes.dart';
import 'package:smart_study_flutter/features/reader/data/pdf_reader_repository.dart';
import 'package:smart_study_flutter/features/reader/presentation/pdf_reader_screen.dart';
import 'package:smart_study_flutter/features/tutor/navigation/tutor_routes.dart';

import '../../helpers/fakes.dart';
import '../../helpers/pdf_reader_fakes.dart';

class _AuthenticatedSessionController extends SessionController {
  @override
  SessionState build() => SessionState(
    status: SessionStatus.authenticated,
    user: makeTestUser(id: 'reader-user'),
    sessionGeneration: 1,
  );
}

void main() {
  testWidgets(
    'opens the root Reader route from Tutor and forwards Reader handover params',
    (tester) async {
      final pdfs = FakePdfReaderRepository(
        const Failure<File>(NetworkError(message: 'Mất kết nối mạng.')),
      );
      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(
            _AuthenticatedSessionController.new,
          ),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
          documentRepositoryProvider.overrideWithValue(
            FakeDocumentRepository(documents: [readerDocument()]),
          ),
          pdfReaderRepositoryProvider.overrideWithValue(pdfs),
        ],
      );
      addTearDown(container.dispose);

      final readerLocation = LibraryRoutes.readerLocation(
        documentId: 'document-1',
        page: 3,
        excerpt: 'Quote with spaces & symbols.',
      );
      final router = GoRouter(
        initialLocation: TutorRoutes.root,
        routes: [
          GoRoute(
            path: TutorRoutes.root,
            builder: (context, state) {
              final parameters = state.uri.queryParameters;
              return Scaffold(
                body: Column(
                  children: [
                    Text(
                      parameters.entries
                          .map((entry) => '${entry.key}=${entry.value}')
                          .join(' • '),
                    ),
                    FilledButton(
                      key: const ValueKey('open_reader_from_tutor'),
                      onPressed: () => context.push<void>(readerLocation),
                      child: const Text('Open Reader'),
                    ),
                  ],
                ),
              );
            },
          ),
          GoRoute(
            path: TutorRoutes.newChat,
            builder: (context, state) => Scaffold(
              body: Text(
                state.uri.queryParameters.entries
                    .map((entry) => '${entry.key}=${entry.value}')
                    .join(' • '),
              ),
            ),
          ),
          ...LibraryRoutes.rootRoutes,
          GoRoute(
            path: QuizRoutes.quiz,
            builder: (context, state) => Scaffold(
              body: Column(
                children: [
                  Text('courseId=${state.uri.queryParameters['courseId']}'),
                  Text('documentId=${state.uri.queryParameters['documentId']}'),
                  Text('page=${state.uri.queryParameters['page']}'),
                ],
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open_reader_from_tutor')));
      await tester.pumpAndSettle();

      expect(find.byType(PdfReaderScreen), findsOneWidget);
      expect(find.text('Reader source.pdf'), findsOneWidget);
      expect(find.text('Trích dẫn • Trang 3'), findsOneWidget);
      expect(find.text('Quote with spaces & symbols.'), findsOneWidget);
      expect(
        Navigator.of(
          tester.element(find.byType(PdfReaderScreen)),
          rootNavigator: true,
        ).canPop(),
        isTrue,
      );

      await tester.tap(find.byKey(const ValueKey('pdf_action_summarize')));
      await tester.pumpAndSettle();
      expect(find.textContaining('courseId=course-1'), findsOneWidget);
      expect(find.textContaining('documentIds=document-1'), findsOneWidget);
      expect(find.textContaining('tóm tắt'), findsOneWidget);
      expect(find.textContaining('trang 3'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pdf_action_quiz')));
      await tester.pumpAndSettle();
      expect(find.textContaining('courseId=course-1'), findsOneWidget);
      expect(find.textContaining('documentId=document-1'), findsOneWidget);
      expect(find.textContaining('page=3'), findsOneWidget);
    },
  );

  testWidgets('opens Reader when a library document is tapped', (tester) async {
    final container = ProviderContainer(
      overrides: [
        sessionControllerProvider.overrideWith(
          _AuthenticatedSessionController.new,
        ),
        userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
        courseRepositoryProvider.overrideWithValue(
          FakeCourseRepository(courses: [readerCourse()]),
        ),
        documentRepositoryProvider.overrideWithValue(
          FakeDocumentRepository(documents: [readerDocument()]),
        ),
        pdfReaderRepositoryProvider.overrideWithValue(
          FakePdfReaderRepository(
            const Failure<File>(NetworkError(message: 'Mất kết nối mạng.')),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: LibraryRoutes.library,
      routes: [
        GoRoute(
          path: LibraryRoutes.library,
          builder: (context, state) => const LibraryScreen(),
        ),
        ...LibraryRoutes.rootRoutes,
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reader source.pdf'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('document-1')).last);
    await tester.pumpAndSettle();

    expect(find.byType(PdfReaderScreen), findsOneWidget);
    expect(find.text('Reader source.pdf'), findsOneWidget);
  });
}
