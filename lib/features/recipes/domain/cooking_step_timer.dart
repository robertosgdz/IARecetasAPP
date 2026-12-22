import 'dart:async';

typedef StepDuration = ({int seconds, String label});

// Número entero, decimal ("1,5"), fracción ("1/2", "1 1/2"), "½", "1½" o "un/una"
const _number = r'\d+\s+\d+/\d+|\d+/\d+|\d+(?:[.,]\d+)?\s*½?|½|una?';

final _durationRegex = RegExp(
  r'(?<![\p{L}\d])(?:'
  r'(?<fraction>tres\s+cuartos|(?:un\s+)?cuarto)\s+de\s+hora'
  '|(?<hours>$_number|media)\\s*(?:horas?|hrs?|h)(?!\\p{L})'
  r'(?:\s+y\s+(?<hourExtra>media|cuarto|tres\s+cuartos)(?!\p{L})'
  r'|\s*(?:y\s+)?(?<hourMinutes>\d+)\s*(?:minutos?|mins?)(?!\p{L}))?'
  '|(?<minutes>$_number|medio)\\s*(?:minutos?|mins?)(?!\\p{L})'
  r'(?:\s+y\s+(?<minuteExtra>medio)(?!\p{L})'
  r'|\s*(?:y\s+)?(?<minuteSeconds>\d+)\s*(?:segundos?|segs?)(?!\p{L}))?'
  '|(?<seconds>$_number)\\s*(?:segundos?|segs?)(?!\\p{L})'
  r')',
  caseSensitive: false,
  unicode: true,
);

double _parseNumber(String raw) {
  var text = raw.toLowerCase().trim();
  if (text == 'un' || text == 'una') return 1;
  if (text == 'media' || text == 'medio') return 0.5;

  var total = 0.0;
  if (text.endsWith('½')) {
    total = 0.5;
    text = text.substring(0, text.length - 1).trim();
  }
  for (final part in text.split(RegExp(r'\s+')).where((s) => s.isNotEmpty)) {
    final fraction = part.split('/');
    if (fraction.length == 2) {
      final divisor = double.parse(fraction[1]);
      if (divisor > 0) total += double.parse(fraction[0]) / divisor;
    } else {
      total += double.parse(part.replaceAll(',', '.'));
    }
  }
  return total;
}

double _parseQuarters(String text) => switch (text.toLowerCase()) {
      final t when t.startsWith('tres') => 0.75,
      final t when t.startsWith('med') => 0.5,
      _ => 0.25,
    };

/// Detecta las duraciones escritas en un paso ("1,5 horas", "1 hora y media"...).
List<StepDuration> parseStepDurations(String text) {
  final result = <StepDuration>[];
  for (final m in _durationRegex.allMatches(text)) {
    String? group(String name) => m.namedGroup(name);
    var seconds = 0.0;

    if (group('fraction') case final fraction?) {
      seconds = _parseQuarters(fraction) * 3600;
    } else if (group('hours') case final hours?) {
      seconds = _parseNumber(hours) * 3600;
      if (group('hourExtra') case final extra?) seconds += _parseQuarters(extra) * 3600;
      if (group('hourMinutes') case final minutes?) seconds += int.parse(minutes) * 60;
    } else if (group('minutes') case final minutes?) {
      seconds = _parseNumber(minutes) * 60;
      if (group('minuteExtra') != null) seconds += 30;
      if (group('minuteSeconds') case final extra?) seconds += int.parse(extra);
    } else if (group('seconds') case final value?) {
      seconds = _parseNumber(value);
    }

    if (seconds.round() > 0) {
      result.add((seconds: seconds.round(), label: m.group(0)!));
    }
  }
  return result;
}

/// Cuenta atrás basada en la hora de fin: si el sistema pausa la app,
/// al volver muestra el tiempo real que queda.
class CookingStepTimer {
  final int id;
  final int totalSeconds;
  final String label;
  final DateTime Function() _now;
  int remainingSeconds;
  bool isRunning = false;
  Timer? _timer;

  CookingStepTimer({
    this.id = 0,
    required this.totalSeconds,
    required this.label,
    DateTime Function()? now,
  })  : remainingSeconds = totalSeconds,
        _now = now ?? DateTime.now;

  void start(void Function() onTick, void Function() onFinished) {
    if (isRunning) return;
    if (remainingSeconds <= 0) remainingSeconds = totalSeconds;
    isRunning = true;
    final endsAt = _now().add(Duration(seconds: remainingSeconds));

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = (endsAt.difference(_now()).inMilliseconds / 1000).round();
      remainingSeconds = left > 0 ? left : 0;
      if (remainingSeconds == 0) {
        stop();
        onTick();
        onFinished();
      } else {
        onTick();
      }
    });
    onTick();
  }

  void pause(void Function() onTick) {
    stop();
    onTick();
  }

  void reset(void Function() onTick) {
    stop();
    remainingSeconds = totalSeconds;
    onTick();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    isRunning = false;
  }
}
