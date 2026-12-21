import 'dart:async';

/// Lightweight broadcast stream controller for one-shot UI events
/// (navigation, SnackBars, dialogs) so they are not replayed on rebuild.
class EventController<E> {
  final StreamController<E> _controller = StreamController<E>.broadcast();

  Stream<E> get stream => _controller.stream;

  bool get isClosed => _controller.isClosed;

  void emit(E event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  void dispose() {
    if (!_controller.isClosed) {
      _controller.close();
    }
  }
}
