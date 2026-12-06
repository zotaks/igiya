import '../models/models.dart';
import 'api_service.dart';

/// Remembers whether the Meta MMS AI service is running (checked at most once a minute).
///   * voiceReady → "Listen" uses the real Pangasinan voice
///   * canScore   → Say It! records the child and shows a pronunciation score
/// When it isn't running, the app falls back to the device's voice and recognition.
class AiService {
  AiService(this._api);

  final ApiService _api;
  AiStatus _status = AiStatus.off;
  DateTime? _checkedAt;

  AiStatus get status => _status;

  Future<AiStatus> check({bool force = false}) async {
    final fresh = _checkedAt != null && DateTime.now().difference(_checkedAt!) < const Duration(minutes: 1);
    if (fresh && !force) return _status;
    _status = await _api.aiStatus();
    _checkedAt = DateTime.now();
    return _status;
  }

  /// Call when an AI request failed, so the next one checks again.
  void markOffline() {
    _status = AiStatus.off;
    _checkedAt = DateTime.now();
  }
}
