import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_study_flutter/features/tutor/data/chat_session_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'clearAllData removes all chat caches but preserves other preferences',
    () async {
      SharedPreferences.setMockInitialValues({});
      final cache = const SharedPrefsChatSessionCache();
      await cache.saveSessions('user-a', const []);
      await cache.saveSessions('user-b', const []);
      await cache.togglePinnedSession('user-a', 'session-a');
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('unrelated-setting', 'keep');

      await cache.clearAllData();

      expect(preferences.getKeys(), {'unrelated-setting'});
    },
  );
}
