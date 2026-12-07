import 'package:checkers/checkers_game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('International Draughts Game Tests', () {
    test('Initial board setup has 20 pieces per side on 10x10 board', () {
      final game = CheckersState();
      expect(CheckersState.boardSize, equals(10));
      expect(game.whiteCount, equals(20));
      expect(game.blackCount, equals(20));
      expect(game.playerToMove, equals(1));
    });

    test('Men can jump backward', () {
      final game = CheckersState();
      // Clear board
      game.board = List.generate(10, (_) => List.filled(10, 0));
      // Place White Man at (5, 5) and Black Man at (6, 6)
      game.board[5][5] = CheckersState.whiteMan;
      game.board[6][6] = CheckersState.blackMan;

      final moves = game.legalMoves;
      expect(moves.length, equals(1));
      final move = moves.first;
      expect(move.fromRow, equals(5));
      expect(move.fromCol, equals(5));
      expect(move.toRow, equals(7));
      expect(move.toCol, equals(7));
      expect(move.capture, isTrue);
    });

    test('Maximum Capture Rule (Majority Rule) is enforced', () {
      final game = CheckersState();
      game.board = List.generate(10, (_) => List.filled(10, 0));

      // White Piece 1 at (5, 5) can capture 1 piece
      game.board[5][5] = CheckersState.whiteMan;
      game.board[4][4] = CheckersState.blackMan;

      // White Piece 2 at (7, 1) can capture 2 pieces (7,1 -> 5,3 -> 3,5)
      game.board[7][1] = CheckersState.whiteMan;
      game.board[6][2] = CheckersState.blackMan;
      game.board[4][4] = CheckersState.blackMan;

      final moves = game.legalMoves;
      // All legal first steps MUST belong to Piece 2 because it captures 2 pieces instead of 1
      for (final move in moves) {
        expect(move.fromRow, equals(7));
        expect(move.fromCol, equals(1));
      }
    });

    test('Flying Kings can move and jump over long diagonals', () {
      final game = CheckersState();
      game.board = List.generate(10, (_) => List.filled(10, 0));

      game.board[9][0] = CheckersState.whiteKing;
      game.board[6][3] = CheckersState.blackMan;

      final moves = game.legalMoves;
      expect(moves, isNotEmpty);
      for (final move in moves) {
        expect(move.fromRow, equals(9));
        expect(move.fromCol, equals(0));
        expect(move.capture, isTrue);
        // Can land on any vacant square beyond (6,3) along diagonal: (5,4), (4,5), (3,6), (2,7), (1,8), (0,9)
        expect(move.toRow, lessThan(6));
      }
    });
  });
}
