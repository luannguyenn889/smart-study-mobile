/// Khai báo route khung cho domain AI Gia sư (TV4).
///
/// Sẵn sàng cắm vào `go_router` gốc của TV2 trong Sprint 1–2.
abstract final class TutorRoutes {
  static const String root = '/tutor';
  static const String demo = '/tutor/demo';
  static const String sessions = '/tutor/sessions';
  static const String chatPattern = '/tutor/chat/:sessionId';

  static String chatPath(String sessionId) => '/tutor/chat/$sessionId';
}
