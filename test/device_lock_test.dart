import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/models/models.dart';
import 'package:igiya_alpha/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Tablet id is made once and kept after logout', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await SessionService.load();
    final id = s.deviceId;
    expect(RegExp(r'^[A-Za-z0-9-]{16,64}$').hasMatch(id), isTrue);
    await s.signIn(const Student(id: 1, name: 'Ana'), 'secret');
    await s.logout();
    expect(s.deviceId, id);
    expect(s.token, isNull);
    expect(s.isLoggedIn, isFalse);
  });

  test('A student saved without a token must log in again', () async {
    SharedPreferences.setMockInitialValues({'igiya_student': '{"student_id":3,"full_name":"Ben"}'});
    final s = await SessionService.load();
    expect(s.student?.name, 'Ben');
    expect(s.isLoggedIn, isFalse);
  });

  test('Offline answers get the new token at the next login', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await SessionService.load();
    await s.setPendingResults([
      {'student_id': 1, 'word_id': 5, 'token': 'old'},
      {'student_id': 2, 'word_id': 6, 'token': 'other'},
    ]);
    await s.signIn(const Student(id: 1, name: 'Ana'), 'new');
    final p = s.pendingResults;
    expect(p[0]['token'], 'new');
    expect(p[1]['token'], 'other');
  });

  test('Being unlinked logs the student out once', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await SessionService.load();
    await s.signIn(const Student(id: 1, name: 'Ana'), 'secret');
    await s.markSignedOut();
    await s.markSignedOut();
    expect(s.signedOut.value, 1);
    expect(s.student, isNull);
  });
}
