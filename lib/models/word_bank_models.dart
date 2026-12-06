/// Word bank (words not in the lessons yet) and the live word counts. Every number comes from the server's
/// database (library.php / admin.php?action=word_bank), never typed into the app.
library;

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
int? _intOrNull(Object? v) => v == null ? null : (v is num ? v.toInt() : int.tryParse('$v'));

class LibraryCounts {
  const LibraryCounts({
    required this.inLessons,
    required this.withNativeVoice,
    required this.bankWaiting,
    required this.bankRecorded,
    required this.bankAdopted,
    required this.bankRemoved,
  });

  /// Words in the lessons (what learners study).
  final int inLessons;

  /// Of those, words with a native speaker's recording.
  final int withNativeVoice;

  /// Word bank: not in the lessons, no native recording yet.
  final int bankWaiting;

  /// Word bank: recorded, waiting for a teacher to add them to the lessons.
  final int bankRecorded;
  final int bankAdopted;
  final int bankRemoved;

  /// Word-bank words still to come (waiting + recorded, not removed).
  int get bankPending => bankWaiting + bankRecorded;

  factory LibraryCounts.fromJson(Map<String, dynamic> j) => LibraryCounts(
        inLessons: _int(j['in_lessons']),
        withNativeVoice: _int(j['with_native_voice']),
        bankWaiting: _int(j['bank_waiting']),
        bankRecorded: _int(j['bank_recorded']),
        bankAdopted: _int(j['bank_adopted']),
        bankRemoved: _int(j['bank_removed']),
      );
}

enum BankStatus { waiting, recorded, adopted, removed }

class BankWord {
  const BankWord({
    required this.id,
    required this.pangasinan,
    required this.syllables,
    required this.english,
    required this.category,
    required this.status,
    this.stress,
    this.source,
    this.sourceRef,
    this.audioFile,
    this.wordId,
  });

  final int id;
  final String pangasinan;
  final String syllables;
  final int? stress;
  final String english;
  final String category;
  final String? source;
  final String? sourceRef;
  final BankStatus status;
  final String? audioFile;

  /// The lesson word it became (adopted).
  final int? wordId;

  bool get hasRecording => (audioFile ?? '').isNotEmpty;

  factory BankWord.fromJson(Map<String, dynamic> j) => BankWord(
        id: _int(j['bank_id']),
        pangasinan: '${j['pangasinan'] ?? ''}',
        syllables: '${j['syllables'] ?? ''}',
        stress: _intOrNull(j['stress']),
        english: '${j['english'] ?? ''}',
        category: '${j['category'] ?? 'Everyday Words'}',
        source: j['source'] as String?,
        sourceRef: j['source_ref'] as String?,
        status: BankStatus.values.firstWhere((s) => s.name == j['status'], orElse: () => BankStatus.waiting),
        audioFile: j['audio_file'] as String?,
        wordId: _intOrNull(j['word_id']),
      );
}

class WordBankData {
  const WordBankData({required this.counts, required this.words, required this.categories});

  final LibraryCounts counts;
  final List<BankWord> words;
  final List<String> categories;

  factory WordBankData.fromJson(Map<String, dynamic> j) => WordBankData(
        counts: LibraryCounts.fromJson(Map<String, dynamic>.from(j['counts'] as Map)),
        words: [for (final w in (j['words'] as List? ?? const [])) BankWord.fromJson(Map<String, dynamic>.from(w as Map))],
        categories: [for (final c in (j['categories'] as List? ?? const [])) '$c'],
      );
}

/// Result of adopting / importing / removing: the new counts plus what happened.
class BankChange {
  const BankChange({required this.counts, this.adopted = 0, this.added = 0, this.skipped = 0, this.changed = 0, this.newLessons = 0, this.errors = const []});

  final LibraryCounts? counts;
  final int adopted;
  final int added;
  final int skipped;
  final int changed;
  final int newLessons;
  final List<String> errors;

  factory BankChange.fromJson(Map<String, dynamic> j) => BankChange(
        counts: j['counts'] is Map ? LibraryCounts.fromJson(Map<String, dynamic>.from(j['counts'] as Map)) : null,
        adopted: _int(j['adopted']),
        added: _int(j['added']),
        skipped: _int(j['skipped']),
        changed: _int(j['changed']),
        newLessons: _int(j['new_lessons']),
        errors: [for (final e in (j['errors'] as List? ?? const [])) '$e'],
      );
}
