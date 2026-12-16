import 'package:flutter_test/flutter_test.dart';
import 'package:pokerhome/features/lessons/data/lessons_content.dart';

void main() {
  test('zehn Lektionen mit eindeutigen IDs und Inhalt', () {
    expect(lessons, hasLength(10));
    expect(lessons.map((l) => l.id).toSet(), hasLength(lessons.length));
    for (final l in lessons) {
      expect(l.id, matches(RegExp(r'^[a-z0-9-]+$')));
      expect(l.sections, isNotEmpty);
      expect(l.takeaways, isNotEmpty);
      expect(lessonById(l.id), same(l));
    }
  });
}
