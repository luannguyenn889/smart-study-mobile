import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/features/tutor/presentation/ai_prep_demo_screen.dart';

import '../../helpers/widget_test_harness.dart';

/// Template kiểm thử chuẩn nhóm (Sprint 1 – TV4 bàn giao).
///
/// Khi TV2 merge `lib/core/designsystem/`, mở các dòng comment bên dưới để
/// kiểm chứng đủ 7 component chung ở cả Light/Dark Mode, `360dp`, `textScaler 1.3`
/// và touch target ≥ 48×48:
/// - `SmartStudyTopBar`
/// - `SmartStudyCard`
/// - `PrimaryButton`
/// - `StatusBadge` (`UPLOADED` / `PROCESSING` / `READY` / `FAILED`)
/// - `LoadingSkeleton`
/// - `EmptyStateView`
/// - `ErrorRetryView`
void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'Demo screen matrix passes (${brightness.name}, 360dp, 1.3x)',
      (tester) async {
        await pumpThemedWidget(
          tester,
          const AiPrepDemoScreen(),
          brightness: brightness,
          surfaceSize: const Size(360, 800),
          textScale: 1.3,
          wrapInScaffold: false,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('AI Gia sư • Demo S1'), findsOneWidget);
        expectMinTouchTarget(
          tester,
          find.byKey(const ValueKey('open_document_picker_button')),
        );
      },
    );
  }

  // TODO(TV2 merge): Bỏ comment và import `lib/core/designsystem/...` khi sẵn sàng.
  // group('TV2 Shared Design System Widgets', () {
  //   for (final brightness in Brightness.values) {
  //     testWidgets('PrimaryButton >= 48dp (${brightness.name})', (tester) async {
  //       await pumpThemedWidget(
  //         tester,
  //         PrimaryButton(label: 'Bắt đầu học', onPressed: () {}),
  //         brightness: brightness,
  //         surfaceSize: const Size(360, 800),
  //         textScale: 1.3,
  //       );
  //       expect(tester.takeException(), isNull);
  //       expectMinTouchTarget(tester, find.byType(PrimaryButton));
  //     });
  //   }
  // });
}
