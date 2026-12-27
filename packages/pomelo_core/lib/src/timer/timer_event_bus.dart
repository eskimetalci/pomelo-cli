import 'dart:async';

import 'timer_event.dart';

/// Simple event bus for timer events
/// Single Responsibility: Only handles event publishing and subscription
/// No business logic, no dependencies
class TimerEventBus {
  TimerEventBus();

  final _controller = StreamController<TimerEvent>.broadcast();

  /// Stream of all timer events
  Stream<TimerEvent> get events => _controller.stream;

  /// Publish an event to all subscribers
  void publish(TimerEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  /// Stream filtered to specific event type
  /// Generic method for type-safe event filtering
  Stream<T> on<T extends TimerEvent>() {
    return events.where((event) => event is T).cast<T>();
  }

  /// Cleanup
  void dispose() {
    _controller.close();
  }
}
