import 'package:critalarm/features/in_app_messages/presentation/crit_in_app_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cardImageHeight', () {
    test('a wide picture keeps its whole frame at the card width', () {
      expect(
        cardImageHeight(width: 300, aspectRatio: 2, maxHeight: 250),
        150,
      );
    });

    test('a square or tall picture stops at the height cap', () {
      expect(
        cardImageHeight(width: 300, aspectRatio: 1, maxHeight: 250),
        250,
      );
      expect(
        cardImageHeight(width: 300, aspectRatio: 0.5, maxHeight: 250),
        250,
      );
    });
  });
}
