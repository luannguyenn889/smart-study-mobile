import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/designsystem/designsystem.dart';
import 'package:smart_study_flutter/features/profile/data/profile_models.dart';
import 'package:smart_study_flutter/features/profile/presentation/profile_screen.dart';
import 'package:smart_study_flutter/features/profile/presentation/profile_ui_state.dart';

import '../../helpers/fakes.dart';

Widget _wrap(Widget child, {required Brightness brightness}) {
  return MaterialApp(
    theme: brightness == Brightness.light
        ? SmartStudyTheme.light
        : SmartStudyTheme.dark,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.3),
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  void setPhoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
    final mode = brightness == Brightness.light ? 'Light' : 'Dark';

    testWidgets(
      'ProfileView renders account, stats, settings, and >=48dp logout ($mode)',
      (tester) async {
        setPhoneSize(tester);
        ThemeMode? selectedTheme;
        var logoutTapped = false;

        await tester.pumpWidget(
          _wrap(
            ProfileView(
              uiState: ProfileUiState(
                user: makeTestUser(
                  fullName: 'Trương Thùy Trang',
                  email: 'trang@example.com',
                ),
                stats: const ProfileStats(
                  totalDocumentsReady: 5,
                  totalStudyMinutes: 120,
                  streakDays: 3,
                ),
                settings: const ProfileSettings(
                  themeMode: ThemeMode.light,
                  dailyGoalMinutes: 45,
                  reminderEnabled: true,
                  reminderTime: '20:00',
                  languageCode: 'vi',
                ),
              ),
              onRefresh: () async {},
              onThemeModeChanged: (m) => selectedTheme = m,
              onPickDailyGoal: () {},
              onReminderToggled: (_) {},
              onPickReminderTime: () {},
              onPickLanguage: () {},
              onLogoutPressed: () => logoutTapped = true,
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Trương Thùy Trang'), findsOneWidget);
        expect(find.text('trang@example.com'), findsOneWidget);
        expect(find.text('2 giờ'), findsOneWidget);
        expect(find.text('5 PDF'), findsOneWidget);
        expect(find.text('3 ngày'), findsOneWidget);

        final darkChip = find.byKey(const ValueKey('profile_theme_dark'));
        await tester.scrollUntilVisible(
          darkChip,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(darkChip);
        await tester.pump();
        expect(selectedTheme, ThemeMode.dark);

        final logoutBtn = find.byKey(const ValueKey('profile_logout_button'));
        await tester.scrollUntilVisible(
          logoutBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        final size = tester.getSize(logoutBtn);
        expect(size.height, greaterThanOrEqualTo(48));

        await tester.tap(logoutBtn);
        await tester.pump();
        expect(logoutTapped, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ProfileView handles Loading, Error, and Empty states cleanly ($mode)',
      (tester) async {
        setPhoneSize(tester);

        await tester.pumpWidget(
          _wrap(
            ProfileView(
              uiState: const ProfileUiState(isLoading: true),
              onRefresh: () async {},
              onThemeModeChanged: (_) {},
              onPickDailyGoal: () {},
              onReminderToggled: (_) {},
              onPickReminderTime: () {},
              onPickLanguage: () {},
              onLogoutPressed: () {},
            ),
            brightness: brightness,
          ),
        );
        await tester.pump();
        expect(find.byType(LoadingSkeletonList), findsOneWidget);

        await tester.pumpWidget(
          _wrap(
            ProfileView(
              uiState: const ProfileUiState(errorMessage: 'Mất kết nối mạng'),
              onRefresh: () async {},
              onThemeModeChanged: (_) {},
              onPickDailyGoal: () {},
              onReminderToggled: (_) {},
              onPickReminderTime: () {},
              onPickLanguage: () {},
              onLogoutPressed: () {},
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Mất kết nối mạng'), findsOneWidget);

        await tester.pumpWidget(
          _wrap(
            ProfileView(
              uiState: const ProfileUiState(),
              onRefresh: () async {},
              onThemeModeChanged: (_) {},
              onPickDailyGoal: () {},
              onReminderToggled: (_) {},
              onPickReminderTime: () {},
              onPickLanguage: () {},
              onLogoutPressed: () {},
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Chưa có thông tin tài khoản'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('ProfileView switches labels live when English is selected',
      (tester) async {
    setPhoneSize(tester);

    await tester.pumpWidget(
      _wrap(
        ProfileView(
          uiState: ProfileUiState(
            user: makeTestUser(),
            stats: const ProfileStats(
              totalDocumentsReady: 3,
              totalStudyMinutes: 90,
              streakDays: 2,
            ),
            settings: const ProfileSettings(
              themeMode: ThemeMode.dark,
              dailyGoalMinutes: 30,
              languageCode: 'en',
            ),
          ),
          onRefresh: () async {},
          onThemeModeChanged: (_) {},
          onPickDailyGoal: () {},
          onReminderToggled: (_) {},
          onPickReminderTime: () {},
          onPickLanguage: () {},
          onLogoutPressed: () {},
        ),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('1.5 hrs'), findsOneWidget);
    expect(find.text('2 days'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Study settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
