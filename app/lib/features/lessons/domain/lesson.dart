class LessonSection {
  const LessonSection(this.heading, this.body);

  final String heading;

  /// Absätze durch Leerzeile getrennt; Zeilen mit "• " werden als Liste gezeigt.
  final String body;
}

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.summary,
    required this.minutes,
    required this.level,
    required this.sections,
    required this.takeaways,
  });

  /// Stabile ID, wird in `lesson_progress.lesson_id` gespeichert. Nie ändern.
  final String id;
  final String title;
  final String summary;
  final int minutes;

  /// "Einsteiger" oder "Fortgeschritten".
  final String level;
  final List<LessonSection> sections;
  final List<String> takeaways;
}
