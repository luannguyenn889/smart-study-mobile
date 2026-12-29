import 'package:flutter/foundation.dart';

import '../../documents/data/document_model.dart';
import '../data/course_model.dart';

enum LibraryDocumentFilter { all, processing, ready, failed }

@immutable
class LibraryUiState {
  const LibraryUiState({
    this.courses = const [],
    this.documents = const [],
    this.activeCourse,
    this.searchQuery = '',
    this.filter = LibraryDocumentFilter.all,
    this.isLoading = false,
    this.isSavingCourse = false,
    this.isUploading = false,
    this.hasLoaded = false,
    this.isOffline = false,
    this.errorMessage,
  });

  final List<CourseModel> courses;
  final List<DocumentModel> documents;
  final CourseModel? activeCourse;
  final String searchQuery;
  final LibraryDocumentFilter filter;
  final bool isLoading;
  final bool isSavingCourse;
  final bool isUploading;
  final bool hasLoaded;
  final bool isOffline;
  final String? errorMessage;

  List<CourseModel> get filteredCourses {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return courses;
    return courses
        .where(
          (course) =>
              course.name.toLowerCase().contains(query) ||
              (course.description?.toLowerCase().contains(query) ?? false),
        )
        .toList(growable: false);
  }

  List<DocumentModel> get visibleDocuments {
    final query = searchQuery.trim().toLowerCase();
    final filtered = documents
        .where((document) {
          final matchesStatus = switch (filter) {
            LibraryDocumentFilter.all => true,
            LibraryDocumentFilter.processing => document.status.isProcessing,
            LibraryDocumentFilter.ready =>
              document.status == DocumentStatus.ready,
            LibraryDocumentFilter.failed =>
              document.status == DocumentStatus.failed,
          };
          return matchesStatus &&
              (query.isEmpty ||
                  document.filename.toLowerCase().contains(query));
        })
        .toList(growable: false);
    return filtered..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  LibraryUiState copyWith({
    List<CourseModel>? courses,
    List<DocumentModel>? documents,
    CourseModel? activeCourse,
    bool clearActiveCourse = false,
    String? searchQuery,
    LibraryDocumentFilter? filter,
    bool? isLoading,
    bool? isSavingCourse,
    bool? isUploading,
    bool? hasLoaded,
    bool? isOffline,
    String? errorMessage,
    bool clearError = false,
  }) => LibraryUiState(
    courses: courses ?? this.courses,
    documents: documents ?? this.documents,
    activeCourse: clearActiveCourse
        ? null
        : (activeCourse ?? this.activeCourse),
    searchQuery: searchQuery ?? this.searchQuery,
    filter: filter ?? this.filter,
    isLoading: isLoading ?? this.isLoading,
    isSavingCourse: isSavingCourse ?? this.isSavingCourse,
    isUploading: isUploading ?? this.isUploading,
    hasLoaded: hasLoaded ?? this.hasLoaded,
    isOffline: isOffline ?? this.isOffline,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}
