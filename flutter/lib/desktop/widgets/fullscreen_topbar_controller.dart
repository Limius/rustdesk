import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

enum FullscreenBarPosition {
  topCenter,
  topFull,
  leftDock,
}

extension FullscreenBarPositionCodec on FullscreenBarPosition {
  String get storageValue {
    switch (this) {
      case FullscreenBarPosition.topCenter:
        return 'topCenter';
      case FullscreenBarPosition.topFull:
        return 'topFull';
      case FullscreenBarPosition.leftDock:
        return 'leftDock';
    }
  }
}

FullscreenBarPosition parseFullscreenBarPosition(String? raw) {
  switch (raw?.trim().toLowerCase()) {
    case 'topfull':
    case 'top_full':
    case 'top-full':
      return FullscreenBarPosition.topFull;
    case 'leftdock':
    case 'left_dock':
    case 'left-dock':
      return FullscreenBarPosition.leftDock;
    case 'topcenter':
    case 'top_center':
    case 'top-center':
    default:
      return FullscreenBarPosition.topCenter;
  }
}

class FullscreenTopBarController extends ChangeNotifier {
  static const Duration defaultRevealDelay = Duration(milliseconds: 180);
  static const Duration defaultHideDelay = Duration(milliseconds: 1200);
  static const Duration defaultPeekDuration = Duration(milliseconds: 2400);

  final Duration revealDelay;
  final Duration hideDelay;

  bool _pinned;
  bool _revealed;
  FullscreenBarPosition _position;
  bool _hotspotVisible;

  bool _hoveringHotspot = false;
  bool _hoveringBar = false;
  int _activeMenuCount = 0;
  bool _isDraggingTab = false;
  bool _disposed = false;

  Timer? _revealTimer;
  Timer? _hideTimer;
  Timer? _peekTimer;

  FullscreenTopBarController({
    this.revealDelay = defaultRevealDelay,
    this.hideDelay = defaultHideDelay,
    bool initialPinned = false,
    FullscreenBarPosition initialPosition = FullscreenBarPosition.topCenter,
    bool initialHotspotVisible = true,
  })  : _pinned = initialPinned,
        _revealed = initialPinned,
        _position = initialPosition,
        _hotspotVisible = initialHotspotVisible;

  bool get pinned => _pinned;
  bool get revealed => _revealed;
  bool get isVisible => _pinned || _revealed;
  FullscreenBarPosition get position => _position;
  bool get hotspotVisible => _hotspotVisible;
  int get activeMenuCount => _activeMenuCount;
  bool get isDraggingTab => _isDraggingTab;
  bool get isHoveringHotspot => _hoveringHotspot;
  bool get isHoveringBar => _hoveringBar;
  bool get isDisposed => _disposed;
  bool get isAutoHideBlocked =>
      _pinned || _activeMenuCount > 0 || _isDraggingTab;

  void peekOnEnterFullscreen({
    Duration duration = defaultPeekDuration,
  }) {
    if (_disposed) return;
    _cancelRevealTimer();
    _cancelHideTimer();
    _cancelPeekTimer();
    if (!_revealed) {
      _revealed = true;
      notifyListeners();
    }
    if (isAutoHideBlocked || _hoveringBar || _hoveringHotspot) {
      return;
    }
    _peekTimer = Timer(duration, () {
      _peekTimer = null;
      if (_disposed || isAutoHideBlocked || _hoveringBar || _hoveringHotspot) {
        return;
      }
      if (_revealed) {
        _revealed = false;
        notifyListeners();
      }
    });
  }

  void onHotspotEnter() {
    if (_disposed) return;
    _hoveringHotspot = true;
    _cancelHideTimer();
    _cancelPeekTimer();
    if (isVisible) return;
    if (_revealTimer != null) return;
    _revealTimer = Timer(revealDelay, () {
      _revealTimer = null;
      if (_disposed || !_hoveringHotspot) return;
      _hoveringHotspot = false;
      if (!_revealed) {
        _revealed = true;
        _scheduleHideIfAllowed();
        notifyListeners();
      }
    });
  }

  void onHotspotExit() {
    if (_disposed) return;
    final wasHoveringHotspot = _hoveringHotspot;
    _hoveringHotspot = false;
    if (!isVisible) {
      _cancelRevealTimer();
      return;
    }
    if (!wasHoveringHotspot && (_hideTimer != null || _peekTimer != null)) {
      return;
    }
    if (!_hoveringBar) {
      _scheduleHideIfAllowed();
    }
  }

  void onBarEnter() {
    if (_disposed) return;
    _hoveringHotspot = false;
    _hoveringBar = true;
    _cancelRevealTimer();
    _cancelHideTimer();
    _cancelPeekTimer();
  }

  void onBarExit() {
    if (_disposed) return;
    _hoveringBar = false;
    if (isVisible && !_hoveringHotspot) {
      _scheduleHideIfAllowed();
    }
  }

  void setPinned(bool value) {
    if (_disposed || _pinned == value) return;
    _pinned = value;
    if (_pinned) {
      _cancelRevealTimer();
      _cancelHideTimer();
      _cancelPeekTimer();
      _revealed = true;
    } else if (!_hoveringBar && !_hoveringHotspot) {
      _scheduleHideIfAllowed();
    }
    notifyListeners();
  }

  void togglePinned() => setPinned(!_pinned);

  void beginMenuInteraction() {
    if (_disposed) return;
    _activeMenuCount++;
    _cancelRevealTimer();
    _cancelHideTimer();
    _cancelPeekTimer();
    if (!_revealed) {
      _revealed = true;
    }
    notifyListeners();
  }

  void endMenuInteraction() {
    if (_disposed) return;
    _activeMenuCount = math.max(0, _activeMenuCount - 1);
    if (_activeMenuCount == 0 &&
        _revealed &&
        !_hoveringBar &&
        !_hoveringHotspot) {
      _scheduleHideIfAllowed();
    }
    notifyListeners();
  }

  void setDraggingTab(bool dragging) {
    if (_disposed || _isDraggingTab == dragging) return;
    _isDraggingTab = dragging;
    if (_isDraggingTab) {
      _cancelRevealTimer();
      _cancelHideTimer();
      _cancelPeekTimer();
    } else if (_revealed && !_hoveringBar && !_hoveringHotspot) {
      _scheduleHideIfAllowed();
    }
    notifyListeners();
  }

  void setPosition(FullscreenBarPosition next) {
    if (_disposed || _position == next) return;
    _position = next;
    notifyListeners();
  }

  void setHotspotVisible(bool visible) {
    if (_disposed || _hotspotVisible == visible) return;
    _hotspotVisible = visible;
    notifyListeners();
  }

  void collapseImmediately() {
    if (_disposed) return;
    _cancelRevealTimer();
    _cancelHideTimer();
    _cancelPeekTimer();
    _hoveringHotspot = false;
    _hoveringBar = false;
    if (!_pinned && _revealed) {
      _revealed = false;
      notifyListeners();
    }
  }

  void _scheduleHideIfAllowed() {
    _cancelHideTimer();
    if (_disposed ||
        !_revealed ||
        isAutoHideBlocked ||
        _hoveringBar ||
        _hoveringHotspot) {
      return;
    }
    _hideTimer = Timer(hideDelay, () {
      _hideTimer = null;
      if (_disposed || isAutoHideBlocked || _hoveringBar || _hoveringHotspot) {
        return;
      }
      if (_revealed) {
        _revealed = false;
        notifyListeners();
      }
    });
  }

  void _cancelRevealTimer() {
    _revealTimer?.cancel();
    _revealTimer = null;
  }

  void _cancelHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = null;
  }

  void _cancelPeekTimer() {
    _peekTimer?.cancel();
    _peekTimer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelRevealTimer();
    _cancelHideTimer();
    _cancelPeekTimer();
    super.dispose();
  }
}

void handleFullscreenPointerHover(
  FullscreenTopBarController controller,
  Offset localPosition, {
  required bool isMacOS,
}) {
  final pos = controller.position;
  final isVisible = controller.isVisible;
  if (pos == FullscreenBarPosition.leftDock) {
    if (localPosition.dx <= 20.0) {
      controller.onHotspotEnter();
    } else if (localPosition.dx > 56.0 && !controller.isHoveringBar) {
      controller.onHotspotExit();
    }
    return;
  }
  final enterY = isMacOS ? 26.0 : 12.0;
  final exitY = isVisible ? 56.0 : 32.0;
  if (localPosition.dy <= enterY) {
    controller.onHotspotEnter();
  } else if (localPosition.dy > exitY && !controller.isHoveringBar) {
    controller.onHotspotExit();
  }
}
