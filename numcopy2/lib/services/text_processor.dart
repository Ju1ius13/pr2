class TextProcessor {
  /// Filter: keep A-Z, 0-9, hyphens, dots. Remove everything else.
  static String filter(String raw) {
    final buffer = StringBuffer();
    for (final ch in raw.toUpperCase().characters) {
      if (RegExp(r'[A-Z0-9\-\.]').hasMatch(ch)) {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  /// Pick best candidate from list of detected strings:
  /// - prefer longer (more complete numbers)
  /// - prefer those closest to center of frame
  static String? pickBest(List<_Candidate> candidates) {
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) {
      // Prefer longer
      final lenDiff = b.text.length - a.text.length;
      if (lenDiff != 0) return lenDiff;
      // Prefer closer to center
      return a.distanceFromCenter.compareTo(b.distanceFromCenter);
    });
    return candidates.first.text;
  }
}

class _Candidate {
  final String text;
  final double distanceFromCenter;
  _Candidate(this.text, this.distanceFromCenter);
}

/// Stabilizer: confirms a value after N consistent frames
class ValueStabilizer {
  final int requiredFrames;
  String? _candidate;
  int _consecutiveCount = 0;
  String? _confirmedValue;

  ValueStabilizer({this.requiredFrames = 4});

  /// Feed a new raw value. Returns confirmed value if stable, else null.
  String? feed(String? newValue) {
    if (newValue == null || newValue.isEmpty) {
      _reset();
      return null;
    }

    if (newValue == _candidate) {
      _consecutiveCount++;
    } else {
      _candidate = newValue;
      _consecutiveCount = 1;
    }

    if (_consecutiveCount >= requiredFrames) {
      _confirmedValue = _candidate;
      return _confirmedValue;
    }
    return null;
  }

  String? get lastConfirmed => _confirmedValue;

  void _reset() {
    _candidate = null;
    _consecutiveCount = 0;
  }
}

class Candidate {
  final String text;
  final double distanceFromCenter;
  Candidate(this.text, this.distanceFromCenter);
}
