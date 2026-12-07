import 'dart:math' as math;

typedef CheckersMove = ({
  int fromRow,
  int fromCol,
  int toRow,
  int toCol,
  bool capture,
  int? capturedRow,
  int? capturedCol,
});

class _Snapshot {
  const _Snapshot({
    required this.board,
    required this.player,
    required this.winner,
    required this.draw,
    required this.quietMoves,
    required this.forcedRow,
    required this.forcedCol,
    required this.lastMove,
    required this.capturedSquares,
  });

  final List<List<int>> board;
  final int player;
  final int? winner;
  final bool draw;
  final int quietMoves;
  final int? forcedRow;
  final int? forcedCol;
  final CheckersMove? lastMove;
  final Set<int> capturedSquares;
}

/// Dart implementation of International Draughts (10x10 board, 20 pieces per player).
///
/// White (player 1) starts. Captures are compulsory and strictly follow the
/// FMJD Maximum Capture Rule (Majority Rule — mandatory longest jump chain).
/// Men jump both forward and backward, Flying Kings move & capture over long
/// diagonals, and pieces reach promotion only if they finish their move on the
/// back row without further captures.
class CheckersState {
  static const int boardSize = 10;
  static const int whiteMan = 1;
  static const int whiteKing = 2;
  static const int blackMan = 3;
  static const int blackKing = 4;

  List<List<int>> board = [];
  Set<int> capturedSquares = {};
  int playerToMove = 1;
  int? winner;
  bool draw = false;
  int quietMoves = 0;
  int? forcedRow;
  int? forcedCol;
  CheckersMove? lastMove;
  final List<_Snapshot> _history = [];

  CheckersState() {
    reset();
  }

  bool get isOver => winner != null || draw;

  bool get isMultipleJump => forcedRow != null;

  int get whiteCount => _pieceCount(1);

  int get blackCount => _pieceCount(2);

  String get turnName => playerToMove == 1 ? 'White' : 'Black';

  String get status {
    if (draw) return 'Draw — 50 moves without a capture';
    if (winner != null) return '${winner == 1 ? 'White' : 'Black'} wins';
    if (isMultipleJump) return '$turnName — continue your jump';
    return '$turnName to move';
  }

  void reset() {
    board = List.generate(boardSize, (_) => List.filled(boardSize, 0));
    capturedSquares.clear();

    // Top 4 rows for Black (player 2)
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < boardSize; col++) {
        if ((row + col).isOdd) board[row][col] = blackMan;
      }
    }
    // Bottom 4 rows for White (player 1)
    for (var row = 6; row < boardSize; row++) {
      for (var col = 0; col < boardSize; col++) {
        if ((row + col).isOdd) board[row][col] = whiteMan;
      }
    }
    playerToMove = 1;
    winner = null;
    draw = false;
    quietMoves = 0;
    forcedRow = null;
    forcedCol = null;
    lastMove = null;
    _history.clear();
  }

  CheckersState copy() {
    final state = CheckersState._empty();
    state.board = _copyBoard(board);
    state.capturedSquares = Set.of(capturedSquares);
    state.playerToMove = playerToMove;
    state.winner = winner;
    state.draw = draw;
    state.quietMoves = quietMoves;
    state.forcedRow = forcedRow;
    state.forcedCol = forcedCol;
    state.lastMove = lastMove;
    return state;
  }

  CheckersState._empty();

  bool canUndo() => _history.isNotEmpty;

  void undo() {
    if (_history.isEmpty) return;
    final previous = _history.removeLast();
    board = _copyBoard(previous.board);
    capturedSquares = Set.of(previous.capturedSquares);
    playerToMove = previous.player;
    winner = previous.winner;
    draw = previous.draw;
    quietMoves = previous.quietMoves;
    forcedRow = previous.forcedRow;
    forcedCol = previous.forcedCol;
    lastMove = previous.lastMove;
  }

  void resign() {
    if (isOver) return;
    _saveSnapshot();
    winner = 3 - playerToMove;
    draw = false;
    forcedRow = null;
    forcedCol = null;
  }

  List<CheckersMove> get legalMoves => _legalMoves(playerToMove);

  List<CheckersMove> movesFrom(int row, int col) =>
      legalMoves.where((move) => move.fromRow == row && move.fromCol == col).toList();

  void makeMove(CheckersMove move, {bool recordHistory = true}) {
    if (isOver || !legalMoves.contains(move)) return;
    if (recordHistory) _saveSnapshot();

    final actor = playerToMove;
    final piece = board[move.fromRow][move.fromCol];

    board[move.toRow][move.toCol] = piece;
    board[move.fromRow][move.fromCol] = 0;
    lastMove = move;

    if (move.capture && move.capturedRow != null && move.capturedCol != null) {
      capturedSquares.add(_idx(move.capturedRow!, move.capturedCol!));
      quietMoves = 0;
    } else {
      quietMoves++;
    }

    final nextJumps = move.capture
        ? _captureMovesFrom(actor, move.toRow, move.toCol, piece)
        : <CheckersMove>[];

    if (nextJumps.isNotEmpty) {
      forcedRow = move.toRow;
      forcedCol = move.toCol;
      playerToMove = actor;
    } else {
      // Turn finishes — crown if stopping on promotion row
      if (!_isKing(piece)) {
        if ((actor == 1 && move.toRow == 0) || (actor == 2 && move.toRow == boardSize - 1)) {
          board[move.toRow][move.toCol] = actor == 1 ? whiteKing : blackKing;
        }
      }
      // Remove captured pieces from board at the end of capture sequence
      for (final idx in capturedSquares) {
        board[idx ~/ boardSize][idx % boardSize] = 0;
      }
      capturedSquares.clear();

      forcedRow = null;
      forcedCol = null;
      playerToMove = 3 - actor;
    }

    if (quietMoves >= 50) {
      draw = true;
    } else if (_legalMoves(playerToMove).isEmpty) {
      winner = 3 - playerToMove;
    }
  }

  int _pieceCount(int player) {
    var count = 0;
    for (var r = 0; r < boardSize; r++) {
      for (var c = 0; c < boardSize; c++) {
        if (_owner(board[r][c]) == player && !capturedSquares.contains(_idx(r, c))) {
          count++;
        }
      }
    }
    return count;
  }

  void _saveSnapshot() {
    _history.add(_Snapshot(
      board: _copyBoard(board),
      player: playerToMove,
      winner: winner,
      draw: draw,
      quietMoves: quietMoves,
      forcedRow: forcedRow,
      forcedCol: forcedCol,
      lastMove: lastMove,
      capturedSquares: Set.of(capturedSquares),
    ));
  }

  List<CheckersMove> _legalMoves(int player) {
    if (isOver || quietMoves >= 50) return [];

    final allChains = <List<CheckersMove>>[];

    if (forcedRow != null && forcedCol != null) {
      final p = board[forcedRow!][forcedCol!];
      _findChainsForPiece(forcedRow!, forcedCol!, p, player, capturedSquares, [], allChains);
    } else {
      for (var r = 0; r < boardSize; r++) {
        for (var c = 0; c < boardSize; c++) {
          final p = board[r][c];
          if (_owner(p) != player) continue;
          _findChainsForPiece(r, c, p, player, capturedSquares, [], allChains);
        }
      }
    }

    if (allChains.isNotEmpty) {
      // FMJD Maximum Capture Rule (Majority Rule):
      // Only capture chains with maximum total number of captures are legal!
      var maxCaptures = 0;
      for (final chain in allChains) {
        if (chain.length > maxCaptures) maxCaptures = chain.length;
      }

      final validFirstSteps = <CheckersMove>{};
      for (final chain in allChains) {
        if (chain.length == maxCaptures && chain.isNotEmpty) {
          validFirstSteps.add(chain.first);
        }
      }
      return validFirstSteps.toList();
    }

    // No captures available -> generate non-capturing step moves
    final steps = <CheckersMove>[];
    for (var r = 0; r < boardSize; r++) {
      for (var c = 0; c < boardSize; c++) {
        final p = board[r][c];
        if (_owner(p) != player) continue;
        _nonCaptureStepsForPiece(r, c, p, player, steps);
      }
    }
    return steps;
  }

  List<CheckersMove> _captureMovesFrom(int player, int row, int col, int piece) {
    final allChains = <List<CheckersMove>>[];
    _findChainsForPiece(row, col, piece, player, capturedSquares, [], allChains);
    if (allChains.isEmpty) return [];

    var maxCaptures = 0;
    for (final chain in allChains) {
      if (chain.length > maxCaptures) maxCaptures = chain.length;
    }

    final validFirstSteps = <CheckersMove>{};
    for (final chain in allChains) {
      if (chain.length == maxCaptures && chain.isNotEmpty) {
        validFirstSteps.add(chain.first);
      }
    }
    return validFirstSteps.toList();
  }

  void _findChainsForPiece(
    int r,
    int c,
    int piece,
    int player,
    Set<int> currentCaptured,
    List<CheckersMove> currentChain,
    List<List<CheckersMove>> allChains,
  ) {
    final isKing = _isKing(piece);
    var foundAny = false;

    if (!isKing) {
      // Man captures in all 4 diagonal directions (forward & backward)
      for (final dr in const [-1, 1]) {
        for (final dc in const [-1, 1]) {
          final midR = r + dr;
          final midC = c + dc;
          final landR = r + 2 * dr;
          final landC = c + 2 * dc;

          if (!_inside(landR, landC)) continue;

          final midIdx = _idx(midR, midC);
          final target = board[midR][midC];

          if (_owner(target) == 3 - player && !currentCaptured.contains(midIdx)) {
            final landPiece = board[landR][landC];
            final isVacant = landPiece == 0 && !currentCaptured.contains(_idx(landR, landC));

            if (isVacant) {
              foundAny = true;
              final move = (
                fromRow: r,
                fromCol: c,
                toRow: landR,
                toCol: landC,
                capture: true,
                capturedRow: midR,
                capturedCol: midC,
              );

              final newCaptured = Set<int>.of(currentCaptured)..add(midIdx);

              final origFrom = board[r][c];
              final origTo = board[landR][landC];
              board[r][c] = 0;
              board[landR][landC] = piece;

              currentChain.add(move);
              _findChainsForPiece(landR, landC, piece, player, newCaptured, currentChain, allChains);
              currentChain.removeLast();

              board[r][c] = origFrom;
              board[landR][landC] = origTo;
            }
          }
        }
      }
    } else {
      // Flying King captures in all 4 diagonal directions
      for (final dr in const [-1, 1]) {
        for (final dc in const [-1, 1]) {
          var step = 1;
          int? oppR;
          int? oppC;
          int? oppIdx;

          while (true) {
            final checkR = r + dr * step;
            final checkC = c + dc * step;
            if (!_inside(checkR, checkC)) break;

            final p = board[checkR][checkC];
            final idx = _idx(checkR, checkC);

            if (oppR == null) {
              if (p == 0) {
                step++;
                continue;
              } else if (_owner(p) == player) {
                break; // Friendly piece blocks diagonal
              } else if (_owner(p) == 3 - player) {
                if (currentCaptured.contains(idx)) {
                  break; // Already captured piece blocks diagonal
                }
                oppR = checkR;
                oppC = checkC;
                oppIdx = idx;
                step++;
              }
            } else {
              if (p != 0) {
                break; // Blocked by another piece
              }

              foundAny = true;
              final move = (
                fromRow: r,
                fromCol: c,
                toRow: checkR,
                toCol: checkC,
                capture: true,
                capturedRow: oppR,
                capturedCol: oppC,
              );

              final newCaptured = Set<int>.of(currentCaptured)..add(oppIdx!);

              final origFrom = board[r][c];
              final origTo = board[checkR][checkC];
              board[r][c] = 0;
              board[checkR][checkC] = piece;

              currentChain.add(move);
              _findChainsForPiece(checkR, checkC, piece, player, newCaptured, currentChain, allChains);
              currentChain.removeLast();

              board[r][c] = origFrom;
              board[checkR][checkC] = origTo;

              step++;
            }
          }
        }
      }
    }

    if (!foundAny && currentChain.isNotEmpty) {
      allChains.add(List.from(currentChain));
    }
  }

  void _nonCaptureStepsForPiece(int r, int c, int piece, int player, List<CheckersMove> steps) {
    if (!_isKing(piece)) {
      // Men move forward only (White moves r - 1, Black moves r + 1)
      final dr = player == 1 ? -1 : 1;
      for (final dc in const [-1, 1]) {
        final nr = r + dr;
        final nc = c + dc;
        if (_inside(nr, nc) && board[nr][nc] == 0) {
          steps.add((
            fromRow: r,
            fromCol: c,
            toRow: nr,
            toCol: nc,
            capture: false,
            capturedRow: null,
            capturedCol: null,
          ));
        }
      }
    } else {
      // Flying Kings move any number of empty squares along 4 diagonals
      for (final dr in const [-1, 1]) {
        for (final dc in const [-1, 1]) {
          var step = 1;
          while (true) {
            final nr = r + dr * step;
            final nc = c + dc * step;
            if (!_inside(nr, nc) || board[nr][nc] != 0) break;
            steps.add((
              fromRow: r,
              fromCol: c,
              toRow: nr,
              toCol: nc,
              capture: false,
              capturedRow: null,
              capturedCol: null,
            ));
            step++;
          }
        }
      }
    }
  }

  static bool _isKing(int piece) => piece == whiteKing || piece == blackKing;

  static int _owner(int piece) {
    if (piece == whiteMan || piece == whiteKing) return 1;
    if (piece == blackMan || piece == blackKing) return 2;
    return 0;
  }

  static bool _inside(int row, int col) =>
      row >= 0 && row < boardSize && col >= 0 && col < boardSize;

  static int _idx(int row, int col) => row * boardSize + col;

  static List<List<int>> _copyBoard(List<List<int>> source) =>
      source.map(List<int>.from).toList();
}

class _MctsNode {
  _MctsNode({this.move, this.parent, required CheckersState state})
      : untriedMoves = List.of(state.legalMoves);

  final CheckersMove? move;
  final _MctsNode? parent;
  final List<CheckersMove> untriedMoves;
  final List<_MctsNode> children = [];
  int visits = 0;
  double value = 0;
}

/// UCT Monte Carlo Tree Search for International Draughts.
CheckersMove chooseMctsMove(CheckersState root, {int iterations = 800}) {
  final moves = root.legalMoves;
  if (moves.isEmpty) throw StateError('No legal move is available.');
  final random = math.Random();
  final rootPlayer = root.playerToMove;
  final rootNode = _MctsNode(state: root);

  for (var iteration = 0; iteration < iterations; iteration++) {
    final state = root.copy();
    var node = rootNode;

    // Selection and expansion.
    while (!state.isOver) {
      if (node.untriedMoves.isNotEmpty) {
        final move = node.untriedMoves.removeAt(random.nextInt(node.untriedMoves.length));
        state.makeMove(move, recordHistory: false);
        final child = _MctsNode(move: move, parent: node, state: state);
        node.children.add(child);
        node = child;
        break;
      }
      if (node.children.isEmpty) break;
      node = _selectMctsChild(node, state.playerToMove == rootPlayer);
      state.makeMove(node.move!, recordHistory: false);
    }

    final result = _rollout(state, rootPlayer, random);
    for (_MctsNode? cursor = node; cursor != null; cursor = cursor.parent) {
      cursor.visits++;
      cursor.value += result;
    }
  }

  if (rootNode.children.isEmpty) return moves.first;
  rootNode.children.sort((a, b) => a.visits.compareTo(b.visits));
  return rootNode.children.last.move!;
}

_MctsNode _selectMctsChild(_MctsNode parent, bool maximizeRootValue) {
  final logParentVisits = math.log(math.max(1, parent.visits));
  _MctsNode? best;
  var bestScore = -double.infinity;
  for (final child in parent.children) {
    final mean = child.value / child.visits;
    final exploitation = maximizeRootValue ? mean : 1 - mean;
    final exploration = 1.41421356237 * math.sqrt(logParentVisits / child.visits);
    final score = exploitation + exploration;
    if (score > bestScore) {
      best = child;
      bestScore = score;
    }
  }
  return best!;
}

double _rollout(CheckersState state, int rootPlayer, math.Random random) {
  const maxPlies = 140;
  for (var ply = 0; ply < maxPlies && !state.isOver; ply++) {
    final moves = state.legalMoves;
    if (moves.isEmpty) break;
    state.makeMove(moves[random.nextInt(moves.length)], recordHistory: false);
  }

  if (state.winner != null) return state.winner == rootPlayer ? 1 : 0;
  if (state.draw || state.isOver) return 0.5;

  final whiteProbability = 1 / (1 + math.exp(-_evaluate(state) / 300));
  return rootPlayer == 1 ? whiteProbability : 1 - whiteProbability;
}

double _evaluate(CheckersState state) {
  var score = 0.0;
  for (var row = 0; row < CheckersState.boardSize; row++) {
    for (var col = 0; col < CheckersState.boardSize; col++) {
      final piece = state.board[row][col];
      if (piece == 0 || state.capturedSquares.contains(CheckersState._idx(row, col))) continue;
      final owner = CheckersState._owner(piece);
      final king = CheckersState._isKing(piece);
      final advancement = owner == 1 ? 9 - row : row;
      final center = (4.5 - row).abs() + (4.5 - col).abs();
      final value = (king ? 320.0 : 100.0) + advancement * 4.0 - center * 2.0;
      score += owner == 1 ? value : -value;
    }
  }
  return score;
}
