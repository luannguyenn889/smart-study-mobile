import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/main.dart';

import 'helpers/fakes.dart';

void main() {
  testWidgets('SmartStudyApp boots to Onboarding when no tokens exist',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          preferencesStorageProvider
              .overrideWithValue(FakePreferencesStorage()),
        ],
        child: const SmartStudyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Học thông minh hơn mỗi ngày'), findsOneWidget);
    expect(find.text('Bỏ qua'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsOneWidget);
  });
}
