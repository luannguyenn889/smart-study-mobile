import 'package:flutter/foundation.dart';

import '../data/progress_models.dart';

/// Trạng thái bất biến (immutable) cho màn hình Tiến độ học tập.
@immutable
class ProgressUiState {
  const ProgressUiState({
    this.isLoading = false,
    this.hasLoaded = false,
    this.summary,
    this.errorMessage,
  });

  final bool isLoading;
  final bool hasLoaded;
  final ProgressSummaryModel? summary;
  final String? errorMessage;

  ProgressUiState copyWith({
    bool? isLoading,
    bool? hasLoaded,
    ProgressSummaryModel? summary,
    bool clearSummary = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProgressUiState(
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      summary: clearSummary ? null : (summary ?? this.summary),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
