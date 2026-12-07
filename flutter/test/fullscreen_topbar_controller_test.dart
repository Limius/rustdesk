import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/fullscreen_topbar_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FullscreenBarPosition serialization', () {
    test('serializes and parses all three positions', () {
      for (final pos in FullscreenBarPosition.values) {
        expect(parseFullscreenBarPosition(pos.storageValue), pos);
      }
      expect(parseFullscreenBarPosition('top_full'),
          FullscreenBarPosition.topFull);
      expect(parseFullscreenBarPosition('left-dock'),
          FullscreenBarPosition.leftDock);
      expect(parseFullscreenBarPosition('unknown'),
          FullscreenBarPosition.topCenter);
      expect(parseFullscreenBarPosition(null), FullscreenBarPosition.topCenter);
    });
  });

  group('FullscreenTopBarController state machine', () {
    testWidgets('reveals after 180ms hotspot hover and ignores <180ms brush',
        (tester) async {
      final controller = FullscreenTopBarController();
      addTearDown(controller.dispose);

      // Leave before 180ms -> must not reveal.
      controller.onHotspotEnter();
      await tester.pump(const Duration(milliseconds: 120));
      expect(controller.revealed, isFalse);
      controller.onHotspotExit();
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.revealed, isFalse);

      // Stay >= 180ms -> reveals exactly at 180ms.
      controller.onHotspotEnter();
      await tester.pump(const Duration(milliseconds: 179));
      expect(controller.revealed, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      expect(controller.revealed, isTrue);
      expect(controller.isVisible, isTrue);
      expect(controller.isHoveringHotspot, isFalse);

      // Without entering the bar, safety countdown still auto-hides after 1200ms.
      await tester.pump(const Duration(milliseconds: 1200));
      expect(controller.isVisible, isFalse);
    });

    testWidgets(
        'auto-hides 1200ms after exit and cancels hide when re-entering bar',
        (tester) async {
      final controller = FullscreenTopBarController();
      addTearDown(controller.dispose);

      controller.onHotspotEnter();
      await tester.pump(const Duration(milliseconds: 180));
      expect(controller.revealed, isTrue);

      // Move onto bar, leave hotspot -> remains visible.
      controller.onBarEnter();
      controller.onHotspotExit();
      await tester.pump(const Duration(milliseconds: 2000));
      expect(controller.revealed, isTrue);

      // Leave bar -> hidden after 1200ms, unless mouse returns before 1200ms.
      controller.onBarExit();
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.revealed, isTrue);
      controller.onBarEnter();
      await tester.pump(const Duration(milliseconds: 1500));
      expect(controller.revealed, isTrue);

      // Exit again and let full 1200ms elapse.
      controller.onBarExit();
      await tester.pump(const Duration(milliseconds: 1199));
      expect(controller.revealed, isTrue);
      await tester.pump(const Duration(milliseconds: 1));
      expect(controller.revealed, isFalse);
      expect(controller.isVisible, isFalse);
    });

    testWidgets('pin locks bar open and unpinning resumes auto-hide',
        (tester) async {
      final controller = FullscreenTopBarController();
      addTearDown(controller.dispose);

      controller.setPinned(true);
      expect(controller.pinned, isTrue);
      expect(controller.isVisible, isTrue);

      controller.onBarExit();
      await tester.pump(const Duration(milliseconds: 2000));
      expect(controller.isVisible, isTrue);

      controller.setPinned(false);
      expect(controller.pinned, isFalse);
      await tester.pump(const Duration(milliseconds: 1199));
      expect(controller.isVisible, isTrue);
      await tester.pump(const Duration(milliseconds: 1));
      expect(controller.isVisible, isFalse);
    });

    testWidgets('blocks auto-hide while menus are open or tab is dragging',
        (tester) async {
      final controller = FullscreenTopBarController();
      addTearDown(controller.dispose);

      controller.onHotspotEnter();
      await tester.pump(const Duration(milliseconds: 180));
      expect(controller.isVisible, isTrue);

      // Open nested menus, then leave bar.
      controller.beginMenuInteraction();
      controller.beginMenuInteraction();
      controller.onHotspotExit();
      await tester.pump(const Duration(milliseconds: 2000));
      expect(controller.isVisible, isTrue);

      // Closing one menu still leaves activeMenuCount == 1.
      controller.endMenuInteraction();
      await tester.pump(const Duration(milliseconds: 2000));
      expect(controller.isVisible, isTrue);

      // Start dragging tab before closing second menu.
      controller.setDraggingTab(true);
      controller.endMenuInteraction();
      expect(controller.activeMenuCount, 0);
      expect(controller.isDraggingTab, isTrue);
      await tester.pump(const Duration(milliseconds: 2000));
      expect(controller.isVisible, isTrue);

      // Finish dragging tab -> starts 1200ms hide countdown.
      controller.setDraggingTab(false);
      await tester.pump(const Duration(milliseconds: 1199));
      expect(controller.isVisible, isTrue);
      await tester.pump(const Duration(milliseconds: 1));
      expect(controller.isVisible, isFalse);
    });

    testWidgets('position, hotspot visibility, and dispose cleanup',
        (tester) async {
      final controller = FullscreenTopBarController();
      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.setPosition(FullscreenBarPosition.leftDock);
      expect(controller.position, FullscreenBarPosition.leftDock);
      controller.setHotspotVisible(false);
      expect(controller.hotspotVisible, isFalse);
      expect(notifications, 2);

      // Start both reveal/hide timers and dispose immediately -> zero pending timers.
      controller.onHotspotEnter();
      await tester.pump(const Duration(milliseconds: 50));
      controller.dispose();
      expect(controller.isDisposed, isTrue);

      // Safe no-ops after dispose.
      controller.onHotspotExit();
      controller.setPinned(true);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'hover bridge keeps bar open across 8px gap and auto-hides after exit',
        (tester) async {
      final controller = FullscreenTopBarController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final isVisible = controller.isVisible;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!isVisible)
                      Align(
                        alignment: Alignment.topCenter,
                        child: MouseRegion(
                          opaque: false,
                          onEnter: (_) => controller.onHotspotEnter(),
                          onExit: (_) => controller.onHotspotExit(),
                          child: const SizedBox(width: 360, height: 6),
                        ),
                      ),
                    Align(
                      alignment: Alignment.topCenter,
                      child: IgnorePointer(
                        ignoring: !isVisible,
                        child: AnimatedSlide(
                          offset:
                              isVisible ? Offset.zero : const Offset(0, -1.2),
                          duration: const Duration(milliseconds: 200),
                          child: MouseRegion(
                            onEnter: (_) => controller.onBarEnter(),
                            onExit: (_) => controller.onBarExit(),
                            child: const ColoredBox(
                              color: Colors.transparent,
                              child: Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: SizedBox(width: 300, height: 36),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(400, 300));
      addTearDown(mouse.removePointer);

      // Hover 8px edge hotspot at y=2 for 180ms -> bar expands, hotspot state cleared.
      await mouse.moveTo(const Offset(400, 2));
      await tester.pump(const Duration(milliseconds: 180));
      expect(controller.isVisible, isTrue);
      expect(controller.isHoveringHotspot, isFalse);

      // Finish 200ms slide-in while resting on the 8px bridge, then move onto bar (y=22).
      await tester.pump(const Duration(milliseconds: 200));
      await mouse.moveTo(const Offset(400, 22));
      await tester.pump(const Duration(milliseconds: 2000));
      expect(controller.isVisible, isTrue);

      // Leave bar to (400, 300) and wait 1200ms -> auto-hides cleanly.
      await mouse.moveTo(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(controller.isVisible, isFalse);

      // Edge case: reveal at y=2, then move straight to (400, 300) without entering bar.
      await mouse.moveTo(const Offset(400, 2));
      await tester.pump(const Duration(milliseconds: 180));
      expect(controller.isVisible, isTrue);
      await mouse.moveTo(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(controller.isVisible, isFalse);
    });

    testWidgets('collapseImmediately resets hover latches on fullscreen exit',
        (tester) async {
      final controller = FullscreenTopBarController();
      addTearDown(controller.dispose);

      controller.onHotspotEnter();
      await tester.pump(const Duration(milliseconds: 180));
      controller.onBarEnter();
      expect(controller.isVisible, isTrue);
      expect(controller.isHoveringBar, isTrue);

      controller.collapseImmediately();
      expect(controller.isVisible, isFalse);
      expect(controller.isHoveringBar, isFalse);
      expect(controller.isHoveringHotspot, isFalse);
    });

    testWidgets(
        'peekOnEnterFullscreen shows bar for 2.4s then auto-hides unless hovered or pinned',
        (tester) async {
      final controller = FullscreenTopBarController();
      addTearDown(controller.dispose);

      // Enters fullscreen -> reveals immediately for 2400ms.
      controller.peekOnEnterFullscreen();
      expect(controller.isVisible, isTrue);
      expect(controller.revealed, isTrue);

      // Unrelated pointer exit while peeking must not cut the 2.4s peek short.
      controller.onHotspotExit();
      await tester.pump(const Duration(milliseconds: 2399));
      expect(controller.isVisible, isTrue);

      await tester.pump(const Duration(milliseconds: 1));
      expect(controller.isVisible, isFalse);

      // Hovering bar during peek cancels peek timer and uses normal hide delay after exit.
      controller.peekOnEnterFullscreen();
      expect(controller.isVisible, isTrue);
      await tester.pump(const Duration(milliseconds: 1000));
      controller.onBarEnter();
      await tester.pump(const Duration(milliseconds: 3000));
      expect(controller.isVisible, isTrue);
      controller.onBarExit();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(controller.isVisible, isFalse);

      // Pinning during peek locks bar open.
      controller.peekOnEnterFullscreen();
      controller.setPinned(true);
      await tester.pump(const Duration(milliseconds: 3000));
      expect(controller.isVisible, isTrue);
    });

    testWidgets(
        'handleFullscreenPointerHover reveals on dy <= 26 (macOS) and hides after leaving',
        (tester) async {
      final controller = FullscreenTopBarController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerHover: (event) => handleFullscreenPointerHover(
                controller,
                event.localPosition,
                isMacOS: true,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(400, 300));
      addTearDown(mouse.removePointer);

      // Move inside macOS top 26px zone (e.g. y=24, below native menu bar) and jiggle slightly.
      await mouse.moveTo(const Offset(400, 24));
      await tester.pump(const Duration(milliseconds: 100));
      await mouse.moveTo(const Offset(405, 26));
      await tester.pump(const Duration(milliseconds: 80));
      expect(controller.isVisible, isTrue);

      // Move out below exit threshold (y=100) and keep moving in remote canvas.
      await mouse.moveTo(const Offset(405, 100));
      await tester.pump(const Duration(milliseconds: 600));
      await mouse.moveTo(const Offset(420, 220));
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.isVisible, isFalse);
    });
  });
}
