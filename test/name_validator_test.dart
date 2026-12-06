import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/services/name_validator.dart';

void main() {
  group('NameValidator (Start page rule: letters and spaces only)', () {
    test('accepts plain names', () {
      expect(NameValidator.check('Maria').ok, isTrue);
      expect(NameValidator.check('Juan Dela Cruz').ok, isTrue);
    });

    test('accepts Filipino and Pangasinan letters', () {
      expect(NameValidator.check('Niño').ok, isTrue);
      expect(NameValidator.check('Ëlena').ok, isTrue);
    });

    test('collapses extra spaces', () {
      final r = NameValidator.check('  Juan    Cruz ');
      expect(r.ok, isTrue);
      expect(r.name, 'Juan Cruz');
    });

    test('rejects numbers and lists them', () {
      final r = NameValidator.check('Maria2');
      expect(r.ok, isFalse);
      expect(r.invalidCharacters, ['2']);
    });

    test('rejects symbols and lists each one once', () {
      final r = NameValidator.check('J@n!@');
      expect(r.ok, isFalse);
      expect(r.invalidCharacters, ['@', '!']);
    });

    test('rejects hyphens and periods', () {
      expect(NameValidator.check('Ana-Lou').invalidCharacters, ['-']);
      expect(NameValidator.check('Juan.').invalidCharacters, ['.']);
    });

    test('needs at least 2 letters', () {
      expect(NameValidator.check('').ok, isFalse);
      expect(NameValidator.check('a').ok, isFalse);
      expect(NameValidator.check('a').hasInvalidCharacters, isFalse);
    });

    test('allows at most 40 letters', () {
      expect(NameValidator.check('a' * 40).ok, isTrue);
      expect(NameValidator.check('a' * 41).ok, isFalse);
    });
  });
}
