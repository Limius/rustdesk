import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/remote_display_tab_strip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildStrip({
    required int displayCount,
    int currentDisplay = 0,
    bool supportAllDisplays = true,
    bool allowDisplaySwitch = true,
    bool chromeTabs = false,
    Axis direction = Axis.horizontal,
    ValueChanged<int>? onSelectDisplay,
    ValueChanged<int>? onDetachDisplay,
    ValueChanged<bool>? onDraggingChanged,
    VoidCallback? onMenuOpened,
    VoidCallback? onMenuClosed,
    ThemeData? theme,
    double? maxWidth,
  }) {
    final strip = RemoteDisplayTabStrip(
      displayCount: displayCount,
      currentDisplay: currentDisplay,
      supportAllDisplays: supportAllDisplays,
      allowDisplaySwitch: allowDisplaySwitch,
      chromeTabs: chromeTabs,
      roundedBottom: !chromeTabs,
      height: chromeTabs ? 31.0 : 28.0,
      direction: direction,
      onSelectDisplay: onSelectDisplay ?? (_) {},
      onDetachDisplay: onDetachDisplay,
      onDraggingChanged: onDraggingChanged,
      onMenuOpened: onMenuOpened,
      onMenuClosed: onMenuClosed,
    );
    return MaterialApp(
      theme: theme ?? ThemeData.light(),
      home: Scaffold(
        body: Center(
          child: maxWidth == null
              ? strip
              : SizedBox(width: maxWidth, child: strip),
        ),
      ),
    );
  }

  testWidgets('hides completely for single display or disallowed privacy mode',
      (tester) async {
    await tester.pumpWidget(buildStrip(displayCount: 1));
    expect(find.text('Monitor 1'), findsNothing);
    expect(find.byType(SizedBox), findsWidgets);

    await tester.pumpWidget(
      buildStrip(displayCount: 2, allowDisplaySwitch: false),
    );
    expect(find.text('Monitor 1'), findsNothing);
    expect(find.text('Monitor 2'), findsNothing);
  });

  testWidgets('renders multi-display tabs + All monitors and switches on tap',
      (tester) async {
    final selected = <int>[];
    await tester.pumpWidget(buildStrip(
      displayCount: 2,
      currentDisplay: 0,
      onSelectDisplay: selected.add,
      onDetachDisplay: (_) {},
    ));

    expect(find.text('1'), findsOneWidget);
    expect(find.text('Monitor 1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Monitor 2'), findsOneWidget);
    expect(find.text('All monitors'), findsOneWidget);

    await tester.tap(find.text('Monitor 2'));
    await tester.pump();
    await tester.tap(find.text('All monitors'));
    await tester.pump();

    expect(selected, [1, kDisplayTabAllValue]);
  });

  testWidgets('vertical drag <36px does not detach; >=36px previews & detaches',
      (tester) async {
    final detached = <int>[];
    final dragStates = <bool>[];

    await tester.pumpWidget(buildStrip(
      displayCount: 2,
      currentDisplay: 0,
      onDetachDisplay: detached.add,
      onDraggingChanged: dragStates.add,
    ));

    // Short drag (< 36px) should not show preview or detach.
    await tester.drag(find.text('Monitor 2'), const Offset(0, 20));
    await tester.pumpAndSettle();
    expect(detached, isEmpty);
    expect(dragStates, [true, false]);

    dragStates.clear();

    // Long downward drag (>= 36px) shows preview overlay during drag and detaches on release.
    final gesture =
        await tester.startGesture(tester.getCenter(find.text('Monitor 2')));
    await gesture.moveBy(const Offset(0, 48));
    await tester.pump();

    expect(find.textContaining('Open in new window'), findsOneWidget);
    expect(dragStates, [true]);

    await gesture.up();
    await tester.pumpAndSettle();

    expect(detached, [1]);
    expect(dragStates, [true, false]);
    expect(find.textContaining('Open in new window'), findsNothing);
  });

  testWidgets(
      'hovering reveals fine open_in_new_rounded via opacity without shifting layout',
      (tester) async {
    final selected = <int>[];
    final detached = <int>[];

    await tester.pumpWidget(buildStrip(
      displayCount: 2,
      currentDisplay: 0,
      onSelectDisplay: selected.add,
      onDetachDisplay: detached.add,
    ));

    // Both monitor tabs reserve their fixed detach slot so hovering never shifts tabs.
    final icons = find.byIcon(Icons.open_in_new_rounded);
    expect(icons, findsNWidgets(2));
    final monitor2RectBefore = tester.getRect(find.text('Monitor 2'));
    final allRectBefore = tester.getRect(find.text('All monitors'));

    AnimatedOpacity opacityForIcon(int index) => tester.widget<AnimatedOpacity>(
          find.ancestor(
            of: icons.at(index),
            matching: find.byType(AnimatedOpacity),
          ),
        );
    IgnorePointer ignoreForIcon(int index) => tester.widget<IgnorePointer>(
          find
              .ancestor(
                of: icons.at(index),
                matching: find.byType(IgnorePointer),
              )
              .first,
        );

    // Neither selected nor unselected tab shows detach icon when not hovered.
    expect(opacityForIcon(0).opacity, 0.0);
    expect(ignoreForIcon(0).ignoring, isTrue);
    expect(opacityForIcon(1).opacity, 0.0);
    expect(ignoreForIcon(1).ignoring, isTrue);

    // Hover Monitor 1 (selected) -> fades in detach icon cleanly.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Monitor 1')));
    await tester.pump(const Duration(milliseconds: 120));
    expect(opacityForIcon(0).opacity, 0.7);
    expect(ignoreForIcon(0).ignoring, isFalse);

    // Hover Monitor 2 -> fades in detach button with zero layout shift.
    await mouse.moveTo(tester.getCenter(find.text('Monitor 2')));
    await tester.pump(const Duration(milliseconds: 120));

    expect(opacityForIcon(0).opacity, 0.0);
    expect(ignoreForIcon(0).ignoring, isTrue);
    expect(opacityForIcon(1).opacity, 0.7);
    expect(ignoreForIcon(1).ignoring, isFalse);
    expect(tester.getRect(find.text('Monitor 2')), monitor2RectBefore);
    expect(tester.getRect(find.text('All monitors')), allRectBefore);

    await tester.tap(icons.last);
    await tester.pump();

    expect(detached, [1]);
    expect(selected, isEmpty);
  });

  testWidgets(
      'uses clean rounded card without ClipRRect or top blue eyebrow bar',
      (tester) async {
    await tester.pumpWidget(buildStrip(
      displayCount: 2,
      currentDisplay: 0,
      onDetachDisplay: (_) {},
    ));

    expect(find.byType(ClipRRect), findsNothing);

    final badgeContainer = tester.widget<Container>(
      find.ancestor(
        of: find.text('1'),
        matching: find.byType(Container),
      ).first,
    );
    final badgeDecoration = badgeContainer.decoration as BoxDecoration;
    expect(badgeDecoration.color, const Color(0xFF2563EB));
    expect(badgeDecoration.borderRadius, BorderRadius.circular(5));

    final selectedTabContainers = tester
        .widgetList<Container>(
          find.ancestor(
            of: find.text('Monitor 1'),
            matching: find.byType(Container),
          ),
        )
        .where((c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).color == Colors.white)
        .toList();
    expect(selectedTabContainers, hasLength(1));
    final tabDecoration =
        selectedTabContainers.first.decoration as BoxDecoration;
    expect(tabDecoration.borderRadius, BorderRadius.circular(8));
    expect(tabDecoration.border,
        Border.all(color: const Color(0xFFCBD5E1), width: 1));
    expect(tabDecoration.boxShadow, isNotNull);
    expect(tabDecoration.boxShadow!.first.blurRadius, 3);
  });

  testWidgets('secondary tap opens context menu and notifies menu callbacks',
      (tester) async {
    final detached = <int>[];
    var opened = 0;
    var closed = 0;

    await tester.pumpWidget(buildStrip(
      displayCount: 2,
      currentDisplay: 0,
      onDetachDisplay: detached.add,
      onMenuOpened: () => opened++,
      onMenuClosed: () => closed++,
    ));

    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await mouse.down(tester.getCenter(find.text('Monitor 2')));
    await mouse.up();
    await tester.pumpAndSettle();

    expect(opened, 1);
    expect(find.text('Open in new window'), findsOneWidget);

    await tester.tap(find.text('Open in new window'));
    await tester.pumpAndSettle();

    expect(closed, 1);
    expect(detached, [1]);
  });

  testWidgets('renders cleanly in light/dark themes and scrolls without overflow',
      (tester) async {
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await tester.pumpWidget(buildStrip(
        displayCount: 4,
        currentDisplay: 2,
        maxWidth: 260,
        theme: theme,
        onDetachDisplay: (_) {},
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Monitor 1'), findsOneWidget);
      expect(find.text('All monitors'), findsOneWidget);
    }

    // Vertical layout (leftDock) also renders without overflow.
    await tester.pumpWidget(buildStrip(
      displayCount: 3,
      currentDisplay: 1,
      direction: Axis.vertical,
      onDetachDisplay: (_) {},
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
  });

  testWidgets(
      'chromeTabs renders shoulder-curve CustomPaint for active monitor tab',
      (tester) async {
    int selected = 0;
    await tester.pumpWidget(buildStrip(
      displayCount: 2,
      currentDisplay: selected,
      chromeTabs: true,
      onSelectDisplay: (index) => selected = index,
      onDetachDisplay: (_) {},
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.text('Monitor 1'), findsOneWidget);
    expect(find.text('Monitor 2'), findsOneWidget);
    expect(find.text('All monitors'), findsOneWidget);

    await tester.tap(find.text('Monitor 2'));
    await tester.pump();
    expect(selected, 1);
  });
}
