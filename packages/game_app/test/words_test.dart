import 'package:flutter_test/flutter_test.dart';
import 'package:game_app/src/words.dart';

void main() {
  test('moves as they are said aloud', () {
    expect(spokenMove('e4'), 'pawn to e4');
    expect(spokenMove('Nxf3+'), 'knight takes f3, check');
    expect(spokenMove('Rad1'), 'rook a to d1');
    expect(spokenMove('exd8=Q#'), 'pawn e takes d8 becomes a queen, checkmate');
    expect(spokenMove('O-O-O+'), 'castles queen side, check');
    expect(spokenMove('O-O'), 'castles king side');
  });
}
