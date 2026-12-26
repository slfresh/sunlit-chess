import 'package:flutter/gestures.dart';

/// Taps and drags in one. A piece that may move follows the finger at once, even inside a scrolling page; anywhere else
/// the page may still scroll.
class BoardGestureRecognizer extends OneSequenceGestureRecognizer {
  BoardGestureRecognizer({super.debugOwner});

  late bool Function(Offset position) canDrag;
  late void Function(Offset position) onTap;
  late void Function(Offset down, Offset position, PointerDeviceKind kind) onDragStart;
  late void Function(Offset position) onDragUpdate, onDragEnd;
  late void Function() onDragCancel;

  static const _dragSlop = 6.0;

  int? _pointer;
  late Offset _down;
  Offset? _tapped;
  bool _movable = false, _dragging = false, _won = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _pointer == null && event.buttons == kPrimaryButton && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _pointer = event.pointer;
    _down = event.localPosition;
    _movable = canDrag(_down);
    if (_movable) resolve(GestureDisposition.accepted);
  }

  /// A second finger must not disturb the first.
  @override
  void handleNonAllowedPointer(PointerDownEvent event) {
    if (_pointer == null) super.handleNonAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    final position = event.localPosition;
    if (event is PointerMoveEvent) {
      if (_dragging) {
        onDragUpdate(position);
      } else if ((position - _down).distance > (_movable ? _dragSlop : kTouchSlop)) {
        if (_movable) {
          _dragging = true;
          onDragStart(_down, position, event.kind);
        } else {
          _giveUp(event.pointer);
        }
      }
    } else if (event is PointerUpEvent) {
      if (_dragging) {
        _dragging = false;
        onDragEnd(position);
      } else if (_won) {
        onTap(position);
      } else {
        _tapped = position;
        resolve(GestureDisposition.accepted);
      }
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      _giveUp(event.pointer);
    }
  }

  void _giveUp(int pointer) {
    if (_dragging) onDragCancel();
    _dragging = false;
    resolve(GestureDisposition.rejected);
    stopTrackingPointer(pointer);
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _pointer) return;
    _won = true;
    final tapped = _tapped;
    _tapped = null;
    if (tapped != null) onTap(tapped);
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer == _pointer) _giveUp(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _pointer = null;
    _movable = _dragging = _won = false;
  }

  @override
  String get debugDescription => 'chess board';
}
