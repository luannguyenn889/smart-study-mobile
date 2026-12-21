import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/widgets/ai/ai_picker_models.dart';
import '../data/fake_tutor_repository.dart';
import '../data/models/chat_models.dart';
import '../data/models/citation_item.dart';
import '../data/tutor_repository.dart';

/// Kịch bản mẫu để TV4 kiểm chứng các trạng thái UI ngay trong Sprint 1.
enum DemoScenario {
  normal('Bình thường'),
  fallback('Fallback AI'),
  error('Lỗi mạng');

  const DemoScenario(this.label);

  final String label;
}

/// Bản ghi bằng chứng dữ liệu trích dẫn được chuyển đi khi bấm mở trang PDF.
@immutable
class OpenedCitationRecord {
  const OpenedCitationRecord({
    required this.documentId,
    required this.documentName,
    required this.page,
    required this.excerpt,
  });

  final String documentId;
  final String documentName;
  final int page;
  final String excerpt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenedCitationRecord &&
          documentId == other.documentId &&
          documentName == other.documentName &&
          page == other.page &&
          excerpt == other.excerpt;

  @override
  int get hashCode => Object.hash(documentId, documentName, page, excerpt);
}

/// Trạng thái bất biến (Immutable UiState) cho Prototype Demo Sprint 1 của TV4.
@immutable
class AiPrepDemoUiState {
  const AiPrepDemoUiState({
    required this.courses,
    required this.documents,
    required this.selectedCourseId,
    this.selectedDocumentIds = const [],
    this.scenario = DemoScenario.normal,
    this.isLoading = false,
    this.errorMessage,
    this.response,
    this.lastOpenedCitation,
  });

  final List<SelectableCourse> courses;
  final List<SelectableDocument> documents;
  final String selectedCourseId;
  final List<String> selectedDocumentIds;
  final DemoScenario scenario;
  final bool isLoading;
  final String? errorMessage;
  final ChatResponse? response;
  final OpenedCitationRecord? lastOpenedCitation;

  SelectableCourse? get selectedCourse {
    for (final course in courses) {
      if (course.id == selectedCourseId) return course;
    }
    return null;
  }

  List<SelectableDocument> get courseReadyDocuments {
    return documents
        .where((doc) => doc.courseId == selectedCourseId && doc.isSelectable)
        .toList(growable: false);
  }

  List<SelectableDocument> get effectiveSelectedDocuments {
    final ready = courseReadyDocuments;
    if (selectedDocumentIds.isEmpty) return ready;
    return ready
        .where((doc) => selectedDocumentIds.contains(doc.id))
        .toList(growable: false);
  }

  String get sampleQuestion {
    if (selectedCourseId == 'course-db-002') {
      return 'Thế nào là dạng chuẩn 3NF trong Cơ sở dữ liệu?';
    }
    return 'Tính đa hình (Polymorphism) trong Java hoạt động như thế nào? '
        'Cho mình ví dụ ngắn gọn nhé.';
  }

  AiPrepDemoUiState copyWith({
    List<SelectableCourse>? courses,
    List<SelectableDocument>? documents,
    String? selectedCourseId,
    List<String>? selectedDocumentIds,
    DemoScenario? scenario,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    ChatResponse? response,
    bool clearResponse = false,
    OpenedCitationRecord? lastOpenedCitation,
  }) {
    return AiPrepDemoUiState(
      courses: courses ?? this.courses,
      documents: documents ?? this.documents,
      selectedCourseId: selectedCourseId ?? this.selectedCourseId,
      selectedDocumentIds: selectedDocumentIds ?? this.selectedDocumentIds,
      scenario: scenario ?? this.scenario,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      response: clearResponse ? null : (response ?? this.response),
      lastOpenedCitation: lastOpenedCitation ?? this.lastOpenedCitation,
    );
  }
}

/// Sự kiện một lần (One-shot Events) — không lưu vào state bền vững.
sealed class AiPrepDemoEvent {
  const AiPrepDemoEvent();
}

final class CitationPageOpenedEvent extends AiPrepDemoEvent {
  const CitationPageOpenedEvent(this.record);

  final OpenedCitationRecord record;
}

final class ShowFeedbackMessageEvent extends AiPrepDemoEvent {
  const ShowFeedbackMessageEvent(this.message);

  final String message;
}

/// ViewModel mẫu chuẩn **MVVM + UDF** của TV4 (không phụ thuộc `BuildContext`).
class AiPrepDemoViewModel extends ChangeNotifier {
  AiPrepDemoViewModel({TutorRepository? repository})
    : _repository = repository ?? FakeTutorRepository(),
      _state = const AiPrepDemoUiState(
        courses: defaultCourses,
        documents: defaultDocuments,
        selectedCourseId: 'course-java-oop-001',
      );

  static const List<SelectableCourse> defaultCourses = [
    SelectableCourse(
      id: 'course-java-oop-001',
      name: 'Java OOP',
      description: 'Lập trình hướng đối tượng với Java',
      documentCount: 4,
    ),
    SelectableCourse(
      id: 'course-db-002',
      name: 'Cơ sở dữ liệu',
      description: 'Thiết kế và chuẩn hóa CSDL quan hệ',
      documentCount: 2,
    ),
    SelectableCourse(
      id: 'course-os-003',
      name: 'Hệ điều hành',
      description: 'Chưa có giáo trình phân tích xong',
      documentCount: 1,
    ),
  ];

  static const List<SelectableDocument> defaultDocuments = [
    SelectableDocument(
      id: 'doc-java-oop-001',
      courseId: 'course-java-oop-001',
      filename: 'Giao_trinh_Java_OOP_PTIT.pdf',
      status: AiDocumentStatus.ready,
      pageCount: 84,
    ),
    SelectableDocument(
      id: 'doc-java-slide-002',
      courseId: 'course-java-oop-001',
      filename: 'Slide_Chuong_4_Da_hinh.pdf',
      status: AiDocumentStatus.ready,
      pageCount: 32,
    ),
    SelectableDocument(
      id: 'doc-java-processing-003',
      courseId: 'course-java-oop-001',
      filename: 'Bai_tap_Ke_thua_Java.pdf',
      status: AiDocumentStatus.processing,
      pageCount: 18,
    ),
    SelectableDocument(
      id: 'doc-java-failed-004',
      courseId: 'course-java-oop-001',
      filename: 'De_cuong_scan_loi.pdf',
      status: AiDocumentStatus.failed,
      pageCount: 12,
      errorMessage: 'PDF dạng ảnh scan chưa có lớp văn bản để trích xuất.',
    ),
    SelectableDocument(
      id: 'doc-db-001',
      courseId: 'course-db-002',
      filename: 'Giao_trinh_CSDL_PTIT.pdf',
      status: AiDocumentStatus.ready,
      pageCount: 112,
    ),
    SelectableDocument(
      id: 'doc-db-uploaded-002',
      courseId: 'course-db-002',
      filename: 'Chuan_hoa_CSDL_3NF.pdf',
      status: AiDocumentStatus.uploaded,
      pageCount: 20,
    ),
    SelectableDocument(
      id: 'doc-os-processing-001',
      courseId: 'course-os-003',
      filename: 'Chuong_3_Deadlock.pdf',
      status: AiDocumentStatus.processing,
      pageCount: 40,
    ),
  ];

  final TutorRepository _repository;
  final StreamController<AiPrepDemoEvent> _eventController =
      StreamController<AiPrepDemoEvent>.broadcast();

  AiPrepDemoUiState _state;
  bool _disposed = false;

  AiPrepDemoUiState get state => _state;

  Stream<AiPrepDemoEvent> get events => _eventController.stream;

  Future<void> loadInitial() => reloadSampleResponse();

  Future<void> applySelection(CourseDocumentSelection selection) async {
    _updateState(
      _state.copyWith(
        selectedCourseId: selection.courseId,
        selectedDocumentIds: List<String>.unmodifiable(selection.documentIds),
      ),
    );
    _emitEvent(
      ShowFeedbackMessageEvent(
        selection.isAllReadyDocuments
            ? 'Đã chọn tất cả tài liệu sẵn sàng của môn.'
            : 'Đã chọn ${selection.documentIds.length} tài liệu PDF.',
      ),
    );
    await reloadSampleResponse();
  }

  Future<void> setScenario(DemoScenario scenario) async {
    if (_state.scenario == scenario && !_state.isLoading) return;
    _updateState(_state.copyWith(scenario: scenario));
    await reloadSampleResponse();
  }

  Future<void> reloadSampleResponse() async {
    _configureFakeRepoIfNeeded(_state.scenario);
    _updateState(
      _state.copyWith(
        isLoading: true,
        clearError: true,
        clearResponse: true,
      ),
    );

    try {
      final response = await _repository.ask(
        ChatRequest(
          question: _state.sampleQuestion,
          courseId: _state.selectedCourseId,
          documentIds: _state.selectedDocumentIds.isEmpty
              ? null
              : _state.selectedDocumentIds,
        ),
      );
      if (_disposed) return;
      _updateState(
        _state.copyWith(
          isLoading: false,
          response: response,
          clearError: true,
        ),
      );
    } on TutorRepositoryException catch (error) {
      if (_disposed) return;
      _updateState(
        _state.copyWith(
          isLoading: false,
          errorMessage: error.message,
          clearResponse: true,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      _updateState(
        _state.copyWith(
          isLoading: false,
          errorMessage: 'Đã xảy ra lỗi không xác định. Vui lòng thử lại.',
          clearResponse: true,
        ),
      );
    }
  }

  void onOpenCitationPage(CitationItem citation) {
    final record = OpenedCitationRecord(
      documentId: citation.documentId,
      documentName: citation.documentName,
      page: citation.page,
      excerpt: citation.excerpt,
    );
    _updateState(_state.copyWith(lastOpenedCitation: record));
    _emitEvent(CitationPageOpenedEvent(record));
  }

  void _configureFakeRepoIfNeeded(DemoScenario scenario) {
    final repo = _repository;
    if (repo is FakeTutorRepository) {
      repo.simulateFallback = scenario == DemoScenario.fallback;
      repo.simulateError = scenario == DemoScenario.error;
    }
  }

  void _updateState(AiPrepDemoUiState nextState) {
    if (_disposed) return;
    _state = nextState;
    notifyListeners();
  }

  void _emitEvent(AiPrepDemoEvent event) {
    if (_disposed || _eventController.isClosed) return;
    _eventController.add(event);
  }

  @override
  void dispose() {
    _disposed = true;
    _eventController.close();
    super.dispose();
  }
}
