import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/one_shot_event.dart';
import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../../documents/data/document_model.dart';
import '../../documents/data/document_repository.dart';
import '../data/course_model.dart';
import '../data/course_repository.dart';
import 'library_ui_state.dart';

class LibraryEvent {
  const LibraryEvent(this.message);

  final String message;
}

class LibraryViewModel extends AutoDisposeNotifier<LibraryUiState> {
  static const int _maxPdfBytes = 20 * 1024 * 1024;

  final EventController<LibraryEvent> _events = EventController<LibraryEvent>();
  Timer? _pollTimer;
  bool _polling = false;
  String? _userId;
  int _sessionGeneration = -1;

  Stream<LibraryEvent> get events => _events.stream;

  @override
  LibraryUiState build() {
    ref.onDispose(() {
      _pollTimer?.cancel();
      _events.dispose();
    });
    Future<void>.microtask(load);
    return const LibraryUiState();
  }

  CourseRepository get _courseRepository => ref.read(courseRepositoryProvider);
  DocumentRepository get _documentRepository =>
      ref.read(documentRepositoryProvider);

  bool _captureSession() {
    final session = ref.read(sessionControllerProvider);
    if (!session.isAuthenticated || session.user == null) return false;
    if (_userId != null && _userId != session.user!.id) {
      pausePolling();
      state = const LibraryUiState();
    }
    _userId = session.user!.id;
    _sessionGeneration = session.sessionGeneration;
    return true;
  }

  bool get _sessionIsCurrent {
    final session = ref.read(sessionControllerProvider);
    return _userId != null &&
        session.isAuthenticated &&
        session.user?.id == _userId &&
        session.sessionGeneration == _sessionGeneration;
  }

  Future<void> load() async {
    if (!_captureSession()) return;
    final userId = _userId!;
    final generation = _sessionGeneration;
    state = state.copyWith(isLoading: !state.hasLoaded, clearError: true);

    final cachedCourses = await _courseRepository.readCached(userId);
    final cachedDocuments = await _documentRepository.readCached(userId);
    if (!_isCurrent(userId, generation)) return;
    state = state.copyWith(
      courses: cachedCourses,
      documents: cachedDocuments,
      hasLoaded: true,
    );

    final results = await Future.wait([
      _courseRepository.refresh(userId),
      _documentRepository.refresh(userId),
    ]);
    if (!_isCurrent(userId, generation)) return;

    final courseResult = results[0] as Result<List<CourseModel>>;
    final documentResult = results[1] as Result<List<DocumentModel>>;
    final courseError = courseResult.errorOrNull;
    final documentError = documentResult.errorOrNull;
    state = state.copyWith(
      courses: courseResult.dataOrNull ?? state.courses,
      documents: documentResult.dataOrNull ?? state.documents,
      isLoading: false,
      hasLoaded: true,
      isOffline: courseError is NetworkError || documentError is NetworkError,
      errorMessage: courseError?.message ?? documentError?.message,
      clearError: courseError == null && documentError == null,
    );
    _startPolling();
  }

  bool _isCurrent(String userId, int generation) {
    final session = ref.read(sessionControllerProvider);
    return session.isAuthenticated &&
        session.user?.id == userId &&
        session.sessionGeneration == generation;
  }

  void setSearchQuery(String value) {
    state = state.copyWith(searchQuery: value);
  }

  void setFilter(LibraryDocumentFilter value) {
    state = state.copyWith(filter: value);
  }

  Future<void> loadCourse(String courseId) async {
    if (!_captureSession()) return;
    final userId = _userId!;
    final generation = _sessionGeneration;
    var course = state.courses.where((item) => item.id == courseId).firstOrNull;
    if (course == null) {
      final result = await _courseRepository.refresh(userId);
      if (!_isCurrent(userId, generation)) return;
      course = result.dataOrNull
          ?.where((item) => item.id == courseId)
          .firstOrNull;
      if (course == null) {
        state = state.copyWith(
          isLoading: false,
          isOffline: result.errorOrNull is NetworkError,
          errorMessage:
              result.errorOrNull?.message ?? 'Không tìm thấy môn học.',
        );
        return;
      }
    }
    state = state.copyWith(
      activeCourse: course,
      isLoading: true,
      clearError: true,
    );
    final cached = await _documentRepository.readCached(
      userId,
      courseId: courseId,
    );
    if (!_isCurrent(userId, generation)) return;
    _replaceCourseDocuments(courseId, cached);
    final result = await _documentRepository.refresh(
      userId,
      courseId: courseId,
    );
    if (!_isCurrent(userId, generation)) return;
    final documents = result.dataOrNull;
    if (documents != null) {
      _replaceCourseDocuments(courseId, documents);
    }
    state = state.copyWith(
      isLoading: false,
      isOffline: result.errorOrNull is NetworkError,
      errorMessage: result.errorOrNull?.message,
      clearError: result.errorOrNull == null,
    );
    _startPolling();
  }

  void pausePolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void resumePolling() {
    _startPolling();
  }

  Future<bool> saveCourse({
    String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) async {
    if (!_captureSession()) return false;
    final userId = _userId!;
    final generation = _sessionGeneration;
    state = state.copyWith(isSavingCourse: true, clearError: true);
    final result = await _courseRepository.save(
      userId: userId,
      courseId: courseId,
      name: name.trim(),
      description: description?.trim(),
      colorHex: colorHex,
    );
    if (!_isCurrent(userId, generation)) return false;
    state = state.copyWith(isSavingCourse: false);
    final course = result.dataOrNull;
    if (course == null) {
      _emitError(result.errorOrNull?.message ?? 'Không thể lưu môn học.');
      return false;
    }
    final updated = [
      ...state.courses.where((item) => item.id != course.id),
      course,
    ];
    state = state.copyWith(
      courses: updated,
      activeCourse: state.activeCourse?.id == course.id
          ? course
          : state.activeCourse,
    );
    _events.emit(
      LibraryEvent(
        courseId == null ? 'Đã tạo môn học.' : 'Đã cập nhật môn học.',
      ),
    );
    return true;
  }

  Future<bool> deleteCourse(String courseId) async {
    if (!_captureSession()) return false;
    final userId = _userId!;
    final generation = _sessionGeneration;
    final result = await _courseRepository.delete(userId, courseId);
    if (!_isCurrent(userId, generation)) return false;
    if (result is Failure<void>) {
      _emitError(result.error.message);
      return false;
    }
    state = state.copyWith(
      courses: state.courses.where((course) => course.id != courseId).toList(),
      documents: state.documents
          .where((document) => document.courseId != courseId)
          .toList(),
      clearActiveCourse: state.activeCourse?.id == courseId,
    );
    _startPolling();
    _events.emit(const LibraryEvent('Đã xóa môn học và tài liệu.'));
    return true;
  }

  Future<void> uploadPdf({
    required String courseId,
    required String filename,
    required List<int> bytes,
  }) async {
    if (!filename.toLowerCase().endsWith('.pdf')) {
      _emitError('Chỉ hỗ trợ tệp có đuôi .pdf. Vui lòng chọn lại.');
      return;
    }
    if (bytes.isEmpty) {
      _emitError('Tệp PDF đang rỗng. Vui lòng chọn tệp khác.');
      return;
    }
    if (bytes.length < 5 ||
        bytes[0] != 0x25 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x44 ||
        bytes[3] != 0x46 ||
        bytes[4] != 0x2D) {
      _emitError('Tệp không có header PDF hợp lệ (%PDF-). Vui lòng chọn lại.');
      return;
    }
    if (bytes.length > _maxPdfBytes) {
      _emitError('PDF vượt quá dung lượng tối đa 20 MB. Vui lòng chọn lại.');
      return;
    }
    if (!_captureSession()) return;
    final userId = _userId!;
    final generation = _sessionGeneration;
    state = state.copyWith(isUploading: true, clearError: true);
    final result = await _documentRepository.upload(
      userId: userId,
      courseId: courseId,
      filename: filename,
      bytes: bytes,
    );
    if (!_isCurrent(userId, generation)) return;
    state = state.copyWith(isUploading: false);
    final document = result.dataOrNull;
    if (document == null) {
      _emitError(
        result.errorOrNull?.message ?? 'Không tải được PDF. Vui lòng chọn lại.',
      );
      return;
    }
    _upsertDocument(document);
    _events.emit(LibraryEvent('Đã tải ${document.filename}; đang xử lý PDF.'));
    _startPolling();
  }

  Future<bool> deleteDocument(String documentId) async {
    if (!_captureSession()) return false;
    final userId = _userId!;
    final generation = _sessionGeneration;
    final result = await _documentRepository.delete(userId, documentId);
    if (!_isCurrent(userId, generation)) return false;
    if (result is Failure<void>) {
      _emitError(result.error.message);
      return false;
    }
    state = state.copyWith(
      documents: state.documents
          .where((document) => document.id != documentId)
          .toList(),
    );
    _startPolling();
    _events.emit(const LibraryEvent('Đã xóa tài liệu.'));
    return true;
  }

  Future<Result<List<int>>> readPdf(String documentId) {
    return _documentRepository.readPdf(documentId);
  }

  Future<void> retryStatus(String documentId) async {
    final document = state.documents
        .where((item) => item.id == documentId)
        .firstOrNull;
    if (document == null) return;
    await _pollDocument(document);
  }

  void _startPolling() {
    if (!_sessionIsCurrent) {
      pausePolling();
      return;
    }
    final hasPending = state.documents.any(
      (document) => document.status.isProcessing,
    );
    if (!hasPending) {
      pausePolling();
      return;
    }
    _pollTimer ??= Timer.periodic(
      const Duration(seconds: 3),
      (_) => _pollPendingDocuments(),
    );
    unawaited(_pollPendingDocuments());
  }

  Future<void> _pollPendingDocuments() async {
    if (!_sessionIsCurrent) {
      pausePolling();
      return;
    }
    if (_polling) return;
    _polling = true;
    try {
      final pending = state.documents
          .where((document) => document.status.isProcessing)
          .toList(growable: false);
      for (final document in pending) {
        if (!_sessionIsCurrent) return;
        await _pollDocument(document);
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _pollDocument(DocumentModel document) async {
    final userId = _userId;
    if (userId == null || !_sessionIsCurrent) return;
    final result = await _documentRepository.refreshStatus(userId, document);
    if (!_sessionIsCurrent) return;
    final updated = result.dataOrNull;
    if (updated != null) {
      _upsertDocument(updated);
      if (!updated.status.isProcessing) {
        if (updated.status == DocumentStatus.failed) {
          _events.emit(
            LibraryEvent(
              '${updated.filename} xử lý thất bại: '
              '${updated.errorMessage ?? 'Vui lòng thử lại.'}',
            ),
          );
        } else {
          _events.emit(LibraryEvent('${updated.filename} đã sẵn sàng.'));
        }
      }
    }
    _startPolling();
  }

  void _replaceCourseDocuments(String courseId, List<DocumentModel> documents) {
    final otherDocuments = state.documents.where(
      (item) => item.courseId != courseId,
    );
    state = state.copyWith(documents: [...otherDocuments, ...documents]);
  }

  void _upsertDocument(DocumentModel document) {
    state = state.copyWith(
      documents: [
        ...state.documents.where((item) => item.id != document.id),
        document,
      ],
    );
  }

  void _emitError(String message) {
    state = state.copyWith(errorMessage: message);
    _events.emit(LibraryEvent(message));
  }
}

final libraryViewModelProvider =
    AutoDisposeNotifierProvider<LibraryViewModel, LibraryUiState>(
      LibraryViewModel.new,
    );
