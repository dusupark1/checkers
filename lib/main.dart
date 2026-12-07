import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'checkers_game.dart';

const String appTitle = 'International Draughts';

const _pine = Color(0xFF153D35);
const _pineLight = Color(0xFF1D5145);
const _darkSquare = Color(0xFFB58863);
const _cream = Color(0xFFF6F1E7);
const _lightSquare = Color(0xFFF0D9B5);
const _wood = Color(0xFF78583F);
const _gold = Color(0xFFE4B85B);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(
      size: Size(500, 800),
      center: true,
      title: appTitle,
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(const CheckersApp());
}

class CheckersApp extends StatelessWidget {
  const CheckersApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: appTitle,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: _pine),
          scaffoldBackgroundColor: _cream,
          fontFamily: 'Arial',
        ),
        home: const CheckersPage(),
      );
}

class CheckersPage extends StatefulWidget {
  const CheckersPage({super.key});

  @override
  State<CheckersPage> createState() => _CheckersPageState();
}

class _CheckersPageState extends State<CheckersPage> {
  final CheckersState _game = CheckersState();
  int _mode = 0; // 0: human vs human, 1: human vs AI, 2: AI vs human, 3: AI vs AI
  int? _selected;
  bool _aiBusy = false;

  bool get _isAiTurn => switch (_mode) {
        1 => _game.playerToMove == 2,
        2 => _game.playerToMove == 1,
        3 => true,
        _ => false,
      };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runAiIfNeeded());
  }

  void _newGame() {
    setState(() {
      _game.reset();
      _selected = null;
    });
    _runAiIfNeeded();
  }

  void _undo() {
    if (!_game.canUndo() || _aiBusy) return;
    setState(() {
      _game.undo();
      _selected = null;
      if (_mode == 1 || _mode == 2) {
        final human = _mode == 1 ? 1 : 2;
        while (_game.canUndo() && _game.playerToMove != human) {
          _game.undo();
        }
      }
    });
    _runAiIfNeeded();
  }

  Future<void> _resign() async {
    if (_game.isOver || _isAiTurn || _aiBusy) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Resign game?'),
        content: Text('${_game.turnName} will forfeit this game.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep playing')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Resign')),
        ],
      ),
    );
    if (confirm == true && mounted) {
      setState(() {
        _game.resign();
        _selected = null;
      });
    }
  }

  Future<void> _selectMode(int? value) async {
    if (value == null) return;
    setState(() {
      _mode = value;
      _selected = _game.isMultipleJump ? _index(_game.forcedRow!, _game.forcedCol!) : null;
    });
    await _runAiIfNeeded();
  }

  void _tapSquare(int row, int col) {
    if (_game.isOver || _aiBusy || _isAiTurn) return;
    final tappedIndex = _index(row, col);
    final targets = _selected == null
        ? const <CheckersMove>[]
        : _game.movesFrom(_selected! ~/ CheckersState.boardSize, _selected! % CheckersState.boardSize);
    final chosenMove = targets.where((move) => move.toRow == row && move.toCol == col);

    if (chosenMove.isNotEmpty) {
      final move = chosenMove.first;
      setState(() {
        _game.makeMove(move);
        _selected = _game.isMultipleJump ? _index(move.toRow, move.toCol) : null;
      });
      _runAiIfNeeded();
      return;
    }

    if (_selected == tappedIndex && !_game.isMultipleJump) {
      setState(() => _selected = null);
      return;
    }

    final piece = _game.board[row][col];
    final isCurrentPiece = (piece == CheckersState.whiteMan || piece == CheckersState.whiteKing)
        ? _game.playerToMove == 1
        : (piece == CheckersState.blackMan || piece == CheckersState.blackKing) && _game.playerToMove == 2;
    if (isCurrentPiece && _game.movesFrom(row, col).isNotEmpty) {
      setState(() => _selected = tappedIndex);
    }
  }

  Future<void> _runAiIfNeeded() async {
    if (!mounted || _game.isOver || !_isAiTurn || _aiBusy) return;
    setState(() => _aiBusy = true);
    try {
      while (mounted && !_game.isOver && _isAiTurn) {
        await Future<void>.delayed(const Duration(milliseconds: 260));
        if (!mounted || _game.isOver || !_isAiTurn) break;
        final move = chooseMctsMove(_game, iterations: _mode == 3 ? 220 : 700);
        setState(() {
          _game.makeMove(move);
          _selected = _game.isMultipleJump ? _index(move.toRow, move.toCol) : null;
        });
      }
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final moves = _selected == null
        ? const <CheckersMove>[]
        : _game.movesFrom(_selected! ~/ CheckersState.boardSize, _selected! % CheckersState.boardSize);
    final targets = moves.map((move) => _index(move.toRow, move.toCol)).toSet();
    return Scaffold(
      bottomNavigationBar: _navigationBar(),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 720;
            final spacing = compact ? 10.0 : 16.0;
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 22, vertical: compact ? 10 : 18),
              child: Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, boardConstraints) {
                        final side = math.min(boardConstraints.maxWidth, boardConstraints.maxHeight);
                        return Center(
                          child: SizedBox.square(
                            dimension: side,
                            child: _CheckersBoard(
                              board: _game.board,
                              capturedSquares: _game.capturedSquares,
                              selected: _selected,
                              targets: targets,
                              lastMove: _game.lastMove,
                              onTap: _tapSquare,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox(height: spacing),
                  _statusText(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _statusText() => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Text(
          _aiBusy && _isAiTurn ? 'Computer thinking…' : _game.status,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _game.isOver ? _pineLight : _pine,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _navigationBar() => SafeArea(
        top: false,
        child: BottomAppBar(
          color: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 10,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              TextButton(
                onPressed: _newGame,
                style: TextButton.styleFrom(foregroundColor: _pine, padding: const EdgeInsets.symmetric(horizontal: 9)),
                child: const Text('New'),
              ),
              TextButton(
                onPressed: _game.canUndo() && !_aiBusy ? _undo : null,
                style: TextButton.styleFrom(foregroundColor: _pine, padding: const EdgeInsets.symmetric(horizontal: 9)),
                child: const Text('Undo'),
              ),
              TextButton(
                onPressed: !_game.isOver && !_isAiTurn && !_aiBusy ? _resign : null,
                style: TextButton.styleFrom(foregroundColor: _pine, padding: const EdgeInsets.symmetric(horizontal: 8)),
                child: const Text('Resign'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _mode,
                  isExpanded: true,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: _cream,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Human vs Human', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: 1, child: Text('Human vs AI', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: 2, child: Text('AI vs Human', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: 3, child: Text('AI vs AI', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: _selectMode,
                ),
              ),
            ],
          ),
        ),
      );
}

class _CheckersBoard extends StatelessWidget {
  const _CheckersBoard({
    required this.board,
    required this.capturedSquares,
    required this.selected,
    required this.targets,
    required this.lastMove,
    required this.onTap,
  });

  final List<List<int>> board;
  final Set<int> capturedSquares;
  final int? selected;
  final Set<int> targets;
  final CheckersMove? lastMove;
  final void Function(int row, int col) onTap;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: _wood,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: _pine.withValues(alpha: 0.2), blurRadius: 22, offset: const Offset(0, 11))],
        ),
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: CheckersState.boardSize * CheckersState.boardSize,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: CheckersState.boardSize,
                  ),
                  itemBuilder: (context, index) {
                    final row = index ~/ CheckersState.boardSize;
                    final col = index % CheckersState.boardSize;
                    final piece = board[row][col];
                    final isDark = (row + col).isOdd;
                    final isSelected = selected == index;
                    final isTarget = targets.contains(index);
                    final isCaptured = capturedSquares.contains(index);
                    final isLast = lastMove != null &&
                        ((lastMove!.fromRow == row && lastMove!.fromCol == col) || (lastMove!.toRow == row && lastMove!.toCol == col));
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onTap(row, col),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? _gold
                              : isLast
                                  ? (isDark ? const Color(0xFF876A42) : const Color(0xFFECD39C))
                                  : isDark
                                      ? _darkSquare
                                      : _lightSquare,
                          border: Border.all(color: Colors.black.withValues(alpha: 0.045), width: 0.5),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (piece != 0)
                              Padding(
                                padding: const EdgeInsets.all(2),
                                child: Opacity(
                                  opacity: isCaptured ? 0.35 : 1.0,
                                  child: _CheckerPiece(
                                    color: piece == CheckersState.whiteMan || piece == CheckersState.whiteKing
                                        ? const Color(0xFFF5EBDD)
                                        : const Color(0xFF29312F),
                                    king: piece == CheckersState.whiteKing || piece == CheckersState.blackKing,
                                    selected: isSelected,
                                  ),
                                ),
                              ),
                            if (isTarget)
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: _gold.withValues(alpha: 0.95),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 1),
                                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 4)],
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      );
}

class _CheckerPiece extends StatelessWidget {
  const _CheckerPiece({required this.color, required this.king, this.selected = false});

  final Color color;
  final bool king;
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color, color.withValues(alpha: 0.77)]),
          border: Border.all(color: selected ? Colors.white : Colors.black.withValues(alpha: color.computeLuminance() > 0.5 ? 0.15 : 0.33), width: selected ? 2 : 1),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.27), blurRadius: 4, offset: const Offset(1, 2))],
        ),
        child: king
            ? const Center(child: Icon(Icons.workspace_premium_rounded, color: _gold, size: 18))
            : null,
      );
}

int _index(int row, int col) => row * CheckersState.boardSize + col;
