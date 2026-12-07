# Checkers

A Flutter implementation of OpenSpiel's standard 8×8 Checkers game.

## Run

```powershell
flutter pub get
flutter run -d windows
```

Other enabled Flutter targets include web, Android, iOS, Linux, and macOS.

## Rules and controls

- White moves first. Men move forward; kings move in both directions.
- Captures are compulsory. If a piece can continue jumping, it must do so.
- A man becomes a king on the far row. A newly crowned piece ends its turn.
- Forty consecutive moves without a capture result in a draw.
- Select a piece to show its legal destinations, then select a destination.
- Choose **Human vs Human**, **Human vs AI**, **AI vs Human**, or **AI vs AI** from the bottom bar. Computer play uses UCT Monte Carlo Tree Search.
- **Undo** reverses one move in two-player play, or the previous human/computer round in a one-player game.

The game logic is a Dart port of `open_spiel/games/checkers/checkers.cc` and its header. It runs locally; no network service is used.
