import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'package:braille_app/core/tts.dart';

/// Called when the user double-taps anywhere on the screen, if set.
///
/// It is detected above the semantics debugger, so it works whether the
/// screen reader is on or off (the debugger turns every tap into a
/// semantics action, which would hide double taps from the app).
VoidCallback? onScreenDoubleTap;

/// The app's own screen reader, used by "Screen Reader Preview" mode.
///
/// While [enabled], every tap is followed by speaking everything the
/// semantics tree knows about the tapped element: its label, value, role,
/// state and hint. It is speech only: taps still go through to the app.
///
/// If the tap itself made the app speak (for example "Correct. Next, letter
/// bee"), that speech wins and the element is not read over it.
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
  static const Duration _maxDoubleTapGap = Duration(milliseconds: 350);
  static const double _maxDoubleTapDistance = 60;

  SemanticsHandle? _semantics;

  int? _pointer;
  Offset? _downPosition;
  Duration? _downTime;
  int _speechCountAtDown = 0;

  Offset? _lastTapPosition;
  Duration? _lastTapTime;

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
      if (widget.enabled) {
        textToSpeech('Screen reader on. Tap anything to hear it.', force: true);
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
      // A second finger: this is not a simple tap.
      _pointer = null;
      return;
    }
    _pointer = event.pointer;
    _downPosition = event.position;
    _downTime = event.timeStamp;
    _speechCountAtDown = speechRequestCount;
  }

  void _onPointerUp(PointerUpEvent event) {
    final start = _downPosition;
    final startTime = _downTime;
    final isSamePointer = _pointer == event.pointer;
    _pointer = null;

    if (!isSamePointer || start == null || startTime == null) return;
    if ((event.position - start).distance > _maxTapMovement) return;
    if (event.timeStamp - startTime > _maxTapDuration) return;

    final position = event.position;

    final doubleTapHandler = onScreenDoubleTap;
    if (_isSecondTap(position, event.timeStamp)) {
      _lastTapPosition = null;
      _lastTapTime = null;
      if (doubleTapHandler != null) {
        // The double tap counts as handled; do not also read the element.
        doubleTapHandler();
        return;
      }
    } else {
      _lastTapPosition = position;
      _lastTapTime = event.timeStamp;
    }

    if (!widget.enabled) return;

    final speechCount = _speechCountAtDown;

    // Read the element after the tap has been handled and the screen has
    // updated, so states such as "selected" are already the new ones.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.enabled) return;
      if (speechRequestCount != speechCount) return; // the app spoke
      _readAt(position);
    });
    SchedulerBinding.instance.scheduleFrame();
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

  void _readAt(Offset logicalPosition) {
    final root = View.pipelineOwnerOf(context)
        .semanticsOwner
        ?.rootSemanticsNode;
    if (root == null) return;

    // The semantics tree is laid out in physical pixels at the root.
    final physical = logicalPosition * View.of(context).devicePixelRatio;
    final node = _hitTest(root, physical);
    if (node == null) return;

    final text = describeSemantics(node.getSemanticsData());
    if (text.isNotEmpty) textToSpeech(text, force: true);
  }

  /// Finds the deepest node under [position] (in the coordinate space of
  /// [node]'s parent) that has something to say.
  SemanticsNode? _hitTest(SemanticsNode node, Offset position) {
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

    // Merged nodes (for example a ListTile) are read as one item.
    if (node.mergeAllDescendantsIntoThisNode) {
      return _hasContent(data) ? node : null;
    }

    final children = <SemanticsNode>[];
    node.visitChildren((child) {
      children.add(child);
      return true;
    });

    // Later children are painted on top, so check them first.
    for (final child in children.reversed) {
      final hit = _hitTest(child, local);
      if (hit != null) return hit;
    }

    return _hasContent(data) ? node : null;
  }

  static bool _hasContent(SemanticsData data) {
    return data.label.trim().isNotEmpty ||
        data.value.trim().isNotEmpty ||
        data.tooltip.trim().isNotEmpty ||
        data.hint.trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    // Always listen, so double taps are seen with the reader off too.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: widget.child,
    );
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
