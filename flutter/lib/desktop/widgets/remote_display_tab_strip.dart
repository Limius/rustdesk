import 'package:flutter/material.dart';

const int kDisplayTabAllValue = -1;
const double kDisplayTabTearOffThreshold = 36.0;

String _identityTranslate(String key) => key;

class RemoteDisplayTabStrip extends StatefulWidget {
  final int displayCount;
  final int currentDisplay;
  final bool supportAllDisplays;
  final bool allowDisplaySwitch;
  final Axis direction;
  final bool allowTearOff;
  final bool roundedBottom;
  final double height;
  final ValueChanged<int> onSelectDisplay;
  final ValueChanged<int>? onDetachDisplay;
  final ValueChanged<bool>? onDraggingChanged;
  final VoidCallback? onMenuOpened;
  final VoidCallback? onMenuClosed;
  final String Function(String key) translator;

  const RemoteDisplayTabStrip({
    Key? key,
    required this.displayCount,
    required this.currentDisplay,
    required this.onSelectDisplay,
    this.onDetachDisplay,
    this.supportAllDisplays = false,
    this.allowDisplaySwitch = true,
    this.direction = Axis.horizontal,
    this.allowTearOff = true,
    this.roundedBottom = false,
    this.height = 28.0,
    this.onDraggingChanged,
    this.onMenuOpened,
    this.onMenuClosed,
    this.translator = _identityTranslate,
  }) : super(key: key);

  @override
  State<RemoteDisplayTabStrip> createState() => _RemoteDisplayTabStripState();
}

class _RemoteDisplayTabStripState extends State<RemoteDisplayTabStrip> {
  int? _hoveredIndex;
  int? _draggingIndex;
  Offset? _pointerDownGlobal;
  Offset? _dragStartGlobal;
  Offset _dragDelta = Offset.zero;
  Offset _dragGlobalPosition = Offset.zero;
  OverlayEntry? _dragOverlayEntry;

  @override
  void dispose() {
    _removeDragOverlay();
    super.dispose();
  }

  void _removeDragOverlay() {
    _dragOverlayEntry?.remove();
    _dragOverlayEntry = null;
  }

  void _updateDragOverlay(BuildContext context, int index) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    if (_dragOverlayEntry == null) {
      _dragOverlayEntry = OverlayEntry(
        builder: (ctx) => _TearOffPreviewOverlay(
          position: _dragGlobalPosition,
          displayNumber: index + 1,
          translator: widget.translator,
        ),
      );
      overlay.insert(_dragOverlayEntry!);
    } else {
      _dragOverlayEntry!.markNeedsBuild();
    }
  }

  void _finishDrag({required int index, required bool commit}) {
    final shouldDetach = commit &&
        _dragDelta.dy >= kDisplayTabTearOffThreshold &&
        _dragDelta.dy > _dragDelta.dx.abs();
    _removeDragOverlay();
    if (_draggingIndex != null) {
      setState(() {
        _draggingIndex = null;
      });
      widget.onDraggingChanged?.call(false);
    }
    _pointerDownGlobal = null;
    _dragStartGlobal = null;
    _dragDelta = Offset.zero;
    if (shouldDetach) {
      widget.onDetachDisplay?.call(index);
    }
  }

  Future<void> _showTabContextMenu(
    BuildContext context,
    int index,
    Offset globalPosition,
  ) async {
    if (index < 0 || widget.onDetachDisplay == null) return;
    if (Navigator.maybeOf(context) == null) return;
    final tr = widget.translator;
    widget.onMenuOpened?.call();
    try {
      final selected = await showMenu<String>(
        context: context,
        position: RelativeRect.fromLTRB(
          globalPosition.dx,
          globalPosition.dy,
          globalPosition.dx,
          globalPosition.dy,
        ),
        items: [
          PopupMenuItem<String>(
            value: 'select',
            height: 32,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.desktop_windows_outlined, size: 15),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${tr('Monitor')} ${index + 1}',
                    style: const TextStyle(fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'detach',
            height: 32,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.open_in_new, size: 15),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    tr('Open in new window'),
                    style: const TextStyle(fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
      if (!mounted) return;
      if (selected == 'select') {
        widget.onSelectDisplay(index);
      } else if (selected == 'detach') {
        widget.onDetachDisplay?.call(index);
      }
    } finally {
      widget.onMenuClosed?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.allowDisplaySwitch || widget.displayCount <= 1) {
      return const SizedBox.shrink();
    }

    final indices = <int>[
      for (int i = 0; i < widget.displayCount; i++) i,
      if (widget.supportAllDisplays) kDisplayTabAllValue,
    ];

    if (widget.direction == Axis.vertical) {
      return SingleChildScrollView(
        scrollDirection: Axis.vertical,
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < indices.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              _buildVerticalTab(context, indices[i]),
            ],
          ],
        ),
      );
    }

    return SizedBox(
      height: widget.height,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (int i = 0; i < indices.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              _buildHorizontalTab(context, indices[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHorizontalTab(BuildContext context, int index) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final isSelected = widget.currentDisplay == index;
    final isHovered = _hoveredIndex == index;
    final isDragging = _draggingIndex == index;
    final isAll = index == kDisplayTabAllValue;
    final tr = widget.translator;

    final accentColor = theme.colorScheme.secondary;
    final selectedBg = isLight
        ? Colors.white
        : Color.alphaBlend(Colors.white.withOpacity(0.11), theme.cardColor);
    final unselectedHoverBg = isLight
        ? const Color(0xFFE2E8F0).withOpacity(0.85)
        : Colors.white.withOpacity(0.08);
    final bgColor = isSelected
        ? selectedBg
        : (isHovered ? unselectedHoverBg : Colors.transparent);

    final textColor = isSelected
        ? (isLight ? const Color(0xFF0F172A) : Colors.white)
        : (isLight
            ? const Color(0xFF334155)
            : theme.colorScheme.onSurface.withOpacity(0.78));

    final borderColor = isSelected
        ? (isLight ? const Color(0xFFCBD5E1) : Colors.white.withOpacity(0.18))
        : Colors.transparent;

    final badgeBg = isSelected
        ? accentColor
        : (isLight
            ? const Color(0xFFE2E8F0)
            : Colors.white.withOpacity(0.14));
    final badgeTextColor = isSelected
        ? Colors.white
        : (isLight
            ? const Color(0xFF1E293B)
            : theme.colorScheme.onSurface.withOpacity(0.9));

    final borderRadius = widget.roundedBottom
        ? BorderRadius.circular(8)
        : const BorderRadius.vertical(top: Radius.circular(8));

    final labelText =
        isAll ? tr('All monitors') : '${tr('Monitor')} ${index + 1}';

    final canDetach = !isAll && widget.onDetachDisplay != null;
    final canTearOff = canDetach && widget.allowTearOff;
    final showDetachButton = canDetach && (isSelected || isHovered);

    Widget tabBody = Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: isDragging ? bgColor.withOpacity(0.65) : bgColor,
        borderRadius: borderRadius,
        border: Border.all(color: borderColor, width: 1),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isSelected)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 2,
                child: ColoredBox(color: accentColor),
              ),
            Padding(
              padding: EdgeInsets.only(
                left: 8,
                right: canDetach ? 4 : 9,
                top: isSelected ? 1 : 0,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (isAll)
                    Icon(
                      Icons.grid_view_rounded,
                      size: 13,
                      color: isSelected ? accentColor : textColor,
                    )
                  else
                    Container(
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                          color: badgeTextColor,
                        ),
                      ),
                    ),
                  const SizedBox(width: 5),
                  Text(
                    labelText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.1,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                  if (canDetach) ...[
                    const SizedBox(width: 2),
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: IgnorePointer(
                        ignoring: !showDetachButton,
                        child: AnimatedOpacity(
                          opacity: showDetachButton ? 0.85 : 0.0,
                          duration: const Duration(milliseconds: 120),
                          child: Tooltip(
                            message: showDetachButton
                                ? tr('Open in new window')
                                : '',
                            waitDuration: const Duration(milliseconds: 500),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => widget.onDetachDisplay?.call(index),
                              child: Center(
                                child: Icon(
                                  Icons.open_in_new,
                                  size: 14,
                                  color: textColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (_hoveredIndex != index) {
          setState(() => _hoveredIndex = index);
        }
      },
      onExit: (_) {
        if (_hoveredIndex == index) {
          setState(() => _hoveredIndex = null);
        }
      },
      child: Listener(
        onPointerDown: (event) => _pointerDownGlobal = event.position,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onSelectDisplay(index),
          onSecondaryTapUp: canDetach
              ? (details) =>
                  _showTabContextMenu(context, index, details.globalPosition)
              : null,
          onVerticalDragStart: canTearOff
              ? (details) {
                  _dragStartGlobal = details.globalPosition;
                  final origin = _pointerDownGlobal ?? details.globalPosition;
                  _dragDelta = details.globalPosition - origin;
                  _dragGlobalPosition = details.globalPosition;
                  setState(() => _draggingIndex = index);
                  widget.onDraggingChanged?.call(true);
                  if (_dragDelta.dy >= kDisplayTabTearOffThreshold &&
                      _dragDelta.dy > _dragDelta.dx.abs()) {
                    _updateDragOverlay(context, index);
                  }
                }
              : null,
          onVerticalDragUpdate: canTearOff
              ? (details) {
                  final origin = _pointerDownGlobal ?? _dragStartGlobal;
                  if (origin != null) {
                    _dragDelta = details.globalPosition - origin;
                  } else {
                    _dragDelta += details.delta;
                  }
                  _dragGlobalPosition = details.globalPosition;
                  final isTearOffReady =
                      _dragDelta.dy >= kDisplayTabTearOffThreshold &&
                          _dragDelta.dy > _dragDelta.dx.abs();
                  if (isTearOffReady) {
                    _updateDragOverlay(context, index);
                  } else {
                    _removeDragOverlay();
                  }
                }
              : null,
          onVerticalDragEnd: canTearOff
              ? (_) => _finishDrag(index: index, commit: true)
              : null,
          onVerticalDragCancel: canTearOff
              ? () => _finishDrag(index: index, commit: false)
              : null,
          child: tabBody,
        ),
      ),
    );
  }

  Widget _buildVerticalTab(BuildContext context, int index) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final isSelected = widget.currentDisplay == index;
    final isHovered = _hoveredIndex == index;
    final isAll = index == kDisplayTabAllValue;
    final tr = widget.translator;

    final accentColor = theme.colorScheme.secondary;
    final selectedBg = isLight
        ? Colors.white
        : Color.alphaBlend(Colors.white.withOpacity(0.11), theme.cardColor);
    final bgColor = isSelected
        ? selectedBg
        : (isHovered
            ? (isLight
                ? const Color(0xFFE2E8F0).withOpacity(0.85)
                : Colors.white.withOpacity(0.08))
            : Colors.transparent);
    final textColor = isSelected
        ? (isLight ? const Color(0xFF0F172A) : Colors.white)
        : (isLight
            ? const Color(0xFF334155)
            : theme.colorScheme.onSurface.withOpacity(0.78));
    final borderColor = isSelected
        ? accentColor.withOpacity(0.7)
        : (isLight
            ? const Color(0xFFE2E8F0)
            : Colors.white.withOpacity(0.10));

    final tooltipLabel =
        isAll ? tr('All monitors') : '${tr('Monitor')} ${index + 1}';
    final canDetach = !isAll && widget.onDetachDisplay != null;

    return Tooltip(
      message: tooltipLabel,
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          if (_hoveredIndex != index) {
            setState(() => _hoveredIndex = index);
          }
        },
        onExit: (_) {
          if (_hoveredIndex == index) {
            setState(() => _hoveredIndex = null);
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onSelectDisplay(index),
          onSecondaryTapUp: canDetach
              ? (details) =>
                  _showTabContextMenu(context, index, details.globalPosition)
              : null,
          child: Container(
            width: 34,
            height: 30,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: borderColor, width: isSelected ? 1.5 : 1),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (isAll)
                  Icon(
                    Icons.grid_view_rounded,
                    size: 16,
                    color: isSelected ? accentColor : textColor,
                  )
                else
                  Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? accentColor : textColor,
                    ),
                  ),
                if (canDetach && (isHovered || isSelected))
                  Positioned(
                    right: 1,
                    top: 1,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onDetachDisplay?.call(index),
                      child: Icon(
                        Icons.open_in_new,
                        size: 10,
                        color: textColor.withOpacity(0.8),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TearOffPreviewOverlay extends StatelessWidget {
  final Offset position;
  final int displayNumber;
  final String Function(String key) translator;

  const _TearOffPreviewOverlay({
    required this.position,
    required this.displayNumber,
    required this.translator,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final bgColor = (isLight ? Colors.white : const Color(0xFF1E293B))
        .withOpacity(0.92);
    final borderColor = theme.colorScheme.secondary.withOpacity(0.8);
    final textColor = isLight ? const Color(0xFF0F172A) : Colors.white;

    return Positioned(
      left: position.dx + 12,
      top: position.dy + 16,
      child: IgnorePointer(
        child: Material(
          color: Colors.transparent,
          elevation: 6,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.open_in_new,
                  size: 14,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(width: 6),
                Text(
                  '${translator('Monitor')} $displayNumber · ${translator('Open in new window')}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
