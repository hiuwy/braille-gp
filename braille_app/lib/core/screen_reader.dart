import 'dart:ui' show CheckedState, SemanticsAction, Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'package:braille_app/core/tts.dart';

/// Called when the user double-taps the screen, if set.
///
/// With the screen reader off, it is called for every double tap. With it
/// on, a double tap first presses the element that was just read; this is
/// only called when that element cannot be pressed (for example plain text
/// or an empty part of the screen).
VoidCallback? onScreenDoubleTap;

/// The app's own screen reader, used by "Screen Reader Preview" mode.
///
/// While [enabled], it works like VoiceOver and TalkBack:
///  * one tap reads the element under the finger (its label, value, role,
///    state and hint) without pressing it;
///  * a double tap presses the element that was just read;
///  * a swipe scrolls (or moves a slider), and a long press long-presses.
///
/// The app underneath gets no raw touches while the reader is on; it is
/// driven only through semantics actions.
///
/// If pressing an element made the app speak (for example "Correct. Next,
/// letter bee"), that speech wins and the element is not read over it.
class ScreenReader extends StatefulWidget {
  final bool enabled;
  final Widget child;

  const ScreenReader({super.key, required this.enabled, required this.child});

  @override
  State<ScreenReader> createState() => _ScreenReaderState();
}

class _ScreenReaderState extends State<ScreenReader> {
  static const double _maxTapMovement = 18;
  static const Duration _maxTapDuration = Duration(milliseconds: 600);
  static const Duration _maxDoubleTapGap = Duration(milliseconds: 500);
  static const double _maxDoubleTapDistance = 60;

  SemanticsHandle? _semantics;

  int? _pointer;
  bool _multiTouch = false;
  Offset? _downPosition;
  Duration? _downTime;

  Offset? _lastTapPosition;
  Duration? _lastTapTime;

  /// Where the element read by the last single tap is (logical pixels).
  /// A double tap presses that element.
  Offset? _focusPosition;

  @override
  void initState() {
    super.initState();
    _updateSemanticsHandle();
  }

  @override
  void didUpdateWidget(ScreenReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      _updateSemanticsHandle();
      _focusPosition = null;
      if (widget.enabled) {
        textToSpeech(
          'Screen reader on. Tap anything to hear it. '
          'Double tap to open it.',
          force: true,
        );
      }
    }
  }

  @override
  void dispose() {
    _semantics?.dispose();
    super.dispose();
  }

  /// The semantics tree is only built while someone asks for it, so keep it
  /// alive for as long as the reader is on.
  void _updateSemanticsHandle() {
    if (widget.enabled) {
      _semantics ??= SemanticsBinding.instance.ensureSemantics();
    } else {
      _semantics?.dispose();
      _semantics = null;
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_pointer != null) {
      // A second finger: this is not a simple tap or swipe.
      _multiTouch = true;
      return;
    }
    _pointer = event.pointer;
    _multiTouch = false;
    _downPosition = event.position;
    _downTime = event.timeStamp;
  }

  void _onPointerUp(PointerUpEvent event) {
    final start = _downPosition;
    final startTime = _downTime;
    final isSamePointer = _pointer == event.pointer;
    if (isSamePointer) _pointer = null;

    if (!isSamePointer || _multiTouch || start == null || startTime == null) {
      return;
    }

    final position = event.position;
    final moved = position - start;
    final duration = event.timeStamp - startTime;

    if (moved.distance > _maxTapMovement) {
      if (widget.enabled) _swipe(start, moved);
      return;
    }
    if (duration > _maxTapDuration) {
      if (widget.enabled) _performAt(start, SemanticsAction.longPress);
      return;
    }

    if (_isSecondTap(position, event.timeStamp)) {
      _lastTapPosition = null;
      _lastTapTime = null;
      _onDoubleTap();
      return;
    }

    _lastTapPosition = position;
    _lastTapTime = event.timeStamp;
    if (!widget.enabled) return;

    // One tap only reads; nothing is pressed.
    _focusPosition = position;
    _readAt(position);
  }

  void _onDoubleTap() {
    if (!widget.enabled) {
      // The taps already went through to the app.
      onScreenDoubleTap?.call();
      return;
    }

    final focus = _focusPosition;
    final speechCount = speechRequestCount;
    if (focus != null && _performAt(focus, SemanticsAction.tap)) {
      // Read the element again once the screen has updated, so states such
      // as "selected" or "switch on" are the new ones.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.enabled) return;
        if (speechRequestCount != speechCount) return; // the app spoke
        _readAt(focus);
      });
      SchedulerBinding.instance.scheduleFrame();
      return;
    }

    onScreenDoubleTap?.call();
  }

  /// Swipes scroll the list under the finger, like the semantics debugger
  /// does. Sideways swipes also move sliders.
  void _swipe(Offset start, Offset moved) {
    if (moved.dx.abs() == moved.dy.abs()) return;
    _focusPosition = null;
    if (moved.dx.abs() > moved.dy.abs()) {
      if (moved.dx < 0) {
        _performAt(start, SemanticsAction.decrease);
        _performAt(start, SemanticsAction.scrollLeft);
      } else {
        _performAt(start, SemanticsAction.increase);
        _performAt(start, SemanticsAction.scrollRight);
      }
    } else {
      _performAt(
        start,
        moved.dy < 0 ? SemanticsAction.scrollUp : SemanticsAction.scrollDown,
      );
    }
  }

  bool _isSecondTap(Offset position, Duration time) {
    final lastPosition = _lastTapPosition;
    final lastTime = _lastTapTime;
    if (lastPosition == null || lastTime == null) return false;
    return time - lastTime <= _maxDoubleTapGap &&
        (position - lastPosition).distance <= _maxDoubleTapDistance;
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (_pointer == event.pointer) _pointer = null;
  }

  SemanticsOwner? get _owner => View.pipelineOwnerOf(context).semanticsOwner;

  /// The semantics tree is laid out in physical pixels at the root.
  Offset _toPhysical(Offset logical) =>
      logical * View.of(context).devicePixelRatio;

  /// Performs [action] on the deepest element under [logicalPosition] that
  /// supports it. Returns whether there was such an element.
  bool _performAt(Offset logicalPosition, SemanticsAction action) {
    final root = _owner?.rootSemanticsNode;
    if (root == null) return false;
    final node = _hitTest(
      root,
      _toPhysical(logicalPosition),
      (data) => data.hasAction(action),
    );
    if (node == null) return false;
    _owner!.performAction(node.id, action);
    return true;
  }

  void _readAt(Offset logicalPosition) {
    final root = _owner?.rootSemanticsNode;
    if (root == null) return;

    final node = _hitTest(root, _toPhysical(logicalPosition), _hasContent);
    if (node == null) return;

    final text = describeSemantics(node.getSemanticsData());
    if (text.isNotEmpty) textToSpeech(text, force: true);
  }

  /// Finds the deepest node under [position] (in the coordinate space of
  /// [node]'s parent) whose data matches [test].
  SemanticsNode? _hitTest(
    SemanticsNode node,
    Offset position,
    bool Function(SemanticsData data) test,
  ) {
    var local = position;
    final transform = node.transform;
    if (transform != null) {
      final inverse = Matrix4.tryInvert(transform);
      if (inverse == null) return null;
      local = MatrixUtils.transformPoint(inverse, position);
    }

    if (!node.rect.contains(local) || node.isInvisible) return null;

    final data = node.getSemanticsData();
    if (data.flagsCollection.isHidden) return null;

    // Merged nodes (for example a ListTile) are handled as one item.
    if (node.mergeAllDescendantsIntoThisNode) {
      return test(data) ? node : null;
    }

    final children = <SemanticsNode>[];
    node.visitChildren((child) {
      children.add(child);
      return true;
    });

    // Later children are painted on top, so check them first.
    for (final child in children.reversed) {
      final hit = _hitTest(child, local, test);
      if (hit != null) return hit;
    }

    return test(data) ? node : null;
  }

  static bool _hasContent(SemanticsData data) {
    return data.label.trim().isNotEmpty ||
        data.value.trim().isNotEmpty ||
        data.tooltip.trim().isNotEmpty ||
        data.hint.trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    // Always listen, so double taps are seen with the reader off too. With
    // the reader on, the app gets no raw touches: everything goes through
    // the handlers above. The blocker is always there (only its flag
    // changes) so the app below keeps its state when the reader is toggled.
    return Listener(
      behavior: widget.enabled
          ? HitTestBehavior.opaque
          : HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: _PointerBlocker(blocking: widget.enabled, child: widget.child),
    );
  }
}

/// Stops touches from reaching [child] while [blocking], but unlike
/// [IgnorePointer] leaves its semantics actions working, so the screen
/// reader can still press things.
class _PointerBlocker extends SingleChildRenderObjectWidget {
  final bool blocking;

  const _PointerBlocker({required this.blocking, super.child});

  @override
  _RenderPointerBlocker createRenderObject(BuildContext context) =>
      _RenderPointerBlocker(blocking);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPointerBlocker renderObject,
  ) {
    renderObject.blocking = blocking;
  }
}

class _RenderPointerBlocker extends RenderProxyBox {
  _RenderPointerBlocker(this.blocking);

  bool blocking;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    return !blocking && super.hitTest(result, position: position);
  }
}

/// Turns everything a semantics node exposes into one spoken sentence,
/// in the order a screen reader would read it.
String describeSemantics(SemanticsData data) {
  final flags = data.flagsCollection;
  final parts = <String>[];

  void add(String text) {
    final trimmed = text.trim();
    if (trimmed.isNotEmpty && !parts.contains(trimmed)) parts.add(trimmed);
  }

  add(data.label);
  add(data.value);
  if (data.tooltip.trim() != data.label.trim()) add(data.tooltip);

  if (flags.isHeader) add('heading');
  if (flags.isTextField) add('text field');
  if (flags.isSlider) add('slider');
  if (flags.isLink) add('link');
  if (flags.isImage) add('image');

  if (flags.isToggled != Tristate.none) {
    add('switch, ${flags.isToggled == Tristate.isTrue ? 'on' : 'off'}');
  } else if (flags.isChecked != CheckedState.none) {
    final role = flags.isInMutuallyExclusiveGroup ? 'radio button' : 'checkbox';
    final state = switch (flags.isChecked) {
      CheckedState.isTrue => 'checked',
      CheckedState.mixed => 'partly checked',
      _ => 'not checked',
    };
    add('$role, $state');
  } else if (flags.isButton) {
    add('button');
  }

  if (flags.isSelected == Tristate.isTrue) add('selected');
  if (flags.isExpanded != Tristate.none) {
    add(flags.isExpanded == Tristate.isTrue ? 'expanded' : 'collapsed');
  }
  if (flags.isEnabled == Tristate.isFalse) add('disabled');

  add(data.hint);

  return parts.join('. ');
}
