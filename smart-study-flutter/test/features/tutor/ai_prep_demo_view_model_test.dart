import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_picker_models.dart';
import 'package:smart_study_flutter/features/tutor/data/fake_tutor_repository.dart';
import 'package:smart_study_flutter/features/tutor/presentation/ai_prep_demo_view_model.dart';

void main() {
  group('AiPrepDemoViewModel (MVVM + UDF sample)', () {
    test('loadInitial transitions to success with metadata citations', () async {
      final viewModel = AiPrepDemoViewModel(repository: FakeTutorRepository());
      addTearDown(viewModel.dispose);

      await viewModel.loadInitial();

      expect(viewModel.state.isLoading, isFalse);
      expect(viewModel.state.errorMessage, isNull);
      expect(viewModel.state.response, isNotNull);
      expect(viewModel.state.response!.fallback, isFalse);
      expect(viewModel.state.response!.citations, isNotEmpty);
    });

    test('setScenario fallback preserves citations and flags fallback=true', () async {
      final viewModel = AiPrepDemoViewModel(repository: FakeTutorRepository());
      addTearDown(viewModel.dispose);

      await viewModel.setScenario(DemoScenario.fallback);

      expect(viewModel.state.isLoading, isFalse);
      expect(viewModel.state.errorMessage, isNull);
      expect(viewModel.state.response?.fallback, isTrue);
      expect(viewModel.state.response?.citations, isNotEmpty);
    });

    test('setScenario error exposes message without throwing', () async {
      final viewModel = AiPrepDemoViewModel(repository: FakeTutorRepository());
      addTearDown(viewModel.dispose);

      await viewModel.setScenario(DemoScenario.error);

      expect(viewModel.state.isLoading, isFalse);
      expect(viewModel.state.response, isNull);
      expect(viewModel.state.errorMessage, isNotNull);
    });

    test('applySelection updates course/documents and emits feedback event', () async {
      final viewModel = AiPrepDemoViewModel(repository: FakeTutorRepository());
      addTearDown(viewModel.dispose);

      final events = <AiPrepDemoEvent>[];
      final sub = viewModel.events.listen(events.add);
      addTearDown(sub.cancel);

      await viewModel.applySelection(
        const CourseDocumentSelection(
          courseId: 'course-java-oop-001',
          documentIds: ['doc-java-slide-002'],
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(viewModel.state.selectedDocumentIds, ['doc-java-slide-002']);
      expect(viewModel.state.response?.citations, hasLength(1));
      expect(viewModel.state.response?.citations.first.page, 15);
      expect(events.whereType<ShowFeedbackMessageEvent>(), hasLength(1));
    });

    test('onOpenCitationPage records proof and emits single one-shot event', () async {
      final viewModel = AiPrepDemoViewModel(repository: FakeTutorRepository());
      addTearDown(viewModel.dispose);

      final openedEvents = <CitationPageOpenedEvent>[];
      final sub = viewModel.events.listen((event) {
        if (event is CitationPageOpenedEvent) openedEvents.add(event);
      });
      addTearDown(sub.cancel);

      final citation = FakeTutorRepository.sampleCitations.first;
      viewModel.onOpenCitationPage(citation);
      await Future<void>.delayed(Duration.zero);

      expect(openedEvents, hasLength(1));
      expect(openedEvents.first.record.documentId, citation.documentId);
      expect(openedEvents.first.record.page, 42);
      expect(openedEvents.first.record.excerpt, citation.excerpt);
      expect(viewModel.state.lastOpenedCitation, openedEvents.first.record);
    });
  });
}
