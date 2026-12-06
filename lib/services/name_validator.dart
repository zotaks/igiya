/// Name rule for the Start (login) page: letters and spaces only.
///
/// Letters from any alphabet are allowed (including ñ, ë and accented letters),
/// so names like "Niño" work. Numbers and symbols are rejected, and the
/// characters to remove are listed so the warning banner can show them.
/// The PHP backend (backend/igiya/api/login.php) checks the same rule.
class NameCheck {
  const NameCheck({required this.ok, required this.name, required this.invalidCharacters, required this.message});

  final bool ok;
  final String name;
  final List<String> invalidCharacters;
  final String message;

  bool get hasInvalidCharacters => invalidCharacters.isNotEmpty;
}

class NameValidator {
  NameValidator._();

  static const minLength = 2;
  static const maxLength = 40;
  static final _notAllowed = RegExp(r'[^\p{L} ]', unicode: true);

  static NameCheck check(String raw) {
    final name = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    final bad = <String>[];
    for (final m in _notAllowed.allMatches(name)) {
      final c = m.group(0)!;
      if (!bad.contains(c)) bad.add(c);
    }
    if (bad.isNotEmpty) {
      return NameCheck(
        ok: false,
        name: name,
        invalidCharacters: bad,
        message: 'Letters only, please! Your name can’t have numbers or symbols.',
      );
    }
    if (name.length < minLength) {
      return NameCheck(ok: false, name: name, invalidCharacters: const [], message: 'Please type your name (at least 2 letters).');
    }
    if (name.length > maxLength) {
      return NameCheck(ok: false, name: name, invalidCharacters: const [], message: 'Your name is too long (40 letters at most).');
    }
    return NameCheck(ok: true, name: name, invalidCharacters: const [], message: '');
  }
}
