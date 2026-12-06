import 'dart:async';

import 'package:flutter/widgets.dart';

import 'api_service.dart';
import 'session_service.dart';

/// While a student has the app open, tells the server about once a minute
/// so the Admin Dashboard can show who is "online now".
/// Pauses when the app goes to the background and stops when the student logs out.
class HeartbeatService with WidgetsBindingObserver {
  HeartbeatService(this._session, this._api);

  static const interval = Duration(seconds: 60);

  final SessionService _session;
  final ApiService _api;
  Timer? _timer;
  bool _observing = false;

  /// Call after a student logs in (and when the app starts with a student).
  void start() {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _timer?.cancel();
    _beat();
    _timer = Timer.periodic(interval, (_) => _beat());
  }

  /// Call when the student logs out.
  void stop() {
    _timer?.cancel();
    _timer = null;
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
  }

  Future<void> _beat() async {
    final student = _session.student;
    if (student == null) return stop();
    try {
      await _api.flushAnswers(); // answers saved with no Wi-Fi go out once the server is back (never throws)
      await _api.heartbeat(student.id);
    } catch (_) {
      // Offline or the server is stopped: try again next time.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_session.student != null) {
        _timer?.cancel();
        _beat();
        _timer = Timer.periodic(interval, (_) => _beat());
      }
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _timer?.cancel();
      _timer = null;
    }
  }
}
