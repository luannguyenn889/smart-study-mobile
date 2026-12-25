import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/designsystem/designsystem.dart';
import 'package:smart_study_flutter/features/tutor/presentation/ai_prep_demo_screen.dart';

import '../../helpers/widget_test_harness.dart';

Future<void> _pumpWithSmartStudyTheme(
  WidgetTester tester,
  Widget child, {
  required Brightness brightness,
  bool settle = true,
  bool disableAnimations = false,
  bool wrapInScaffold = true,
}) async {
  const surfaceSize = Size(360, 800);
  tester.view.physicalSize = surfaceSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.dark
          ? SmartStudyTheme.dark
          : SmartStudyTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: surfaceSize,
          textScaler: const TextScaler.linear(1.3),
          disableAnimations: disableAnimations,
        ),
        child: wrapInScaffold ? Scaffold(body: child) : child,
      ),
    ),
  );

  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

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

  group('TV2 Shared Design System Widgets', () {
    for (final brightness in Brightness.values) {
      testWidgets(
        'SmartStudyTopBar renders title & subtitle (${brightness.name})',
        (tester) async {
          await _pumpWithSmartStudyTheme(
            tester,
            const Scaffold(
              appBar: SmartStudyTopBar(
                title: 'Thư viện của tôi',
                subtitle: '3 môn học',
              ),
              body: SizedBox.shrink(),
            ),
            brightness: brightness,
            wrapInScaffold: false,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Thư viện của tôi'), findsOneWidget);
          expect(find.text('3 môn học'), findsOneWidget);
        },
      );

      testWidgets(
        'SmartStudyCard handles tap without error (${brightness.name})',
        (tester) async {
          var tapped = false;
          await _pumpWithSmartStudyTheme(
            tester,
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SmartStudyCard(
                onTap: () => tapped = true,
                child: const Text('Lập trình Java OOP'),
              ),
            ),
            brightness: brightness,
          );

          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Lập trình Java OOP'));
          await tester.pump();
          expect(tapped, isTrue);
        },
      );

      testWidgets(
        'PrimaryButton >= 48dp and handles loading (${brightness.name})',
        (tester) async {
          var pressed = false;
          await _pumpWithSmartStudyTheme(
            tester,
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: PrimaryButton(
                label: 'Bắt đầu học',
                onPressed: () => pressed = true,
              ),
            ),
            brightness: brightness,
          );

          expect(tester.takeException(), isNull);
          expectMinTouchTarget(tester, find.byType(PrimaryButton));

          await tester.tap(find.byType(PrimaryButton));
          await tester.pump();
          expect(pressed, isTrue);

          await _pumpWithSmartStudyTheme(
            tester,
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: PrimaryButton(
                label: 'Đang tải',
                isLoading: true,
                onPressed: () {},
              ),
            ),
            brightness: brightness,
            settle: false,
          );
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
        },
      );

      testWidgets(
        'StatusBadge displays all 4 PDF statuses (${brightness.name})',
        (tester) async {
          await _pumpWithSmartStudyTheme(
            tester,
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                StatusBadge.fromApiValue('UPLOADED'),
                StatusBadge.fromApiValue('PROCESSING'),
                StatusBadge.fromApiValue('READY'),
                StatusBadge.fromApiValue('FAILED'),
              ],
            ),
            brightness: brightness,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Đã tải lên'), findsOneWidget);
          expect(find.text('Đang phân tích'), findsOneWidget);
          expect(find.text('Đã phân tích'), findsOneWidget);
          expect(find.text('Lỗi xử lý'), findsOneWidget);
        },
      );

      testWidgets(
        'LoadingSkeleton renders in normal & reduced motion (${brightness.name})',
        (tester) async {
          await _pumpWithSmartStudyTheme(
            tester,
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: LoadingSkeletonList(itemCount: 2),
            ),
            brightness: brightness,
            settle: false,
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(LoadingSkeleton), findsNWidgets(2));

          await _pumpWithSmartStudyTheme(
            tester,
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: LoadingSkeleton(),
            ),
            brightness: brightness,
            disableAnimations: true,
          );
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'EmptyStateView renders CTA >= 48dp (${brightness.name})',
        (tester) async {
          var clicked = false;
          await _pumpWithSmartStudyTheme(
            tester,
            EmptyStateView(
              title: 'Chưa có tài liệu nào',
              description: 'Hãy tải lên giáo trình PDF đầu tiên để bắt đầu.',
              actionLabel: 'Thêm PDF đầu tiên',
              onAction: () => clicked = true,
            ),
            brightness: brightness,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Chưa có tài liệu nào'), findsOneWidget);
          expectMinTouchTarget(tester, find.byType(PrimaryButton));

          await tester.tap(find.byType(PrimaryButton));
          await tester.pump();
          expect(clicked, isTrue);
        },
      );

      testWidgets(
        'ErrorRetryView shows error message and triggers retry (${brightness.name})',
        (tester) async {
          var retried = false;
          await _pumpWithSmartStudyTheme(
            tester,
            ErrorRetryView(
              message: 'Không thể kết nối máy chủ. Vui lòng thử lại.',
              onRetry: () => retried = true,
            ),
            brightness: brightness,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Thử lại'), findsOneWidget);
          expectMinTouchTarget(tester, find.byType(PrimaryButton));

          await tester.tap(find.byType(PrimaryButton));
          await tester.pump();
          expect(retried, isTrue);
        },
      );
    }
  });
}
