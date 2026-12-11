import 'dart:convert';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/common/widgets/toolbar.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/desktop/pages/remote_page.dart';
import 'package:flutter_hbb/desktop/widgets/remote_display_tab_strip.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/desktop/widgets/material_mod_popup_menu.dart'
    as mod_menu;
import 'package:flutter_hbb/desktop/widgets/popup_menu.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:get/get.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:provider/provider.dart';

import '../../common/widgets/dialog.dart';
import '../../models/platform_model.dart';

class _MenuTheme {
  static const Color blueColor = MyTheme.button;
  // kMinInteractiveDimension
  static const double height = 20.0;
  static const double dividerHeight = 12.0;
}

class ConnectionTabPage extends StatefulWidget {
  final Map<String, dynamic> params;

  const ConnectionTabPage({Key? key, required this.params}) : super(key: key);

  @override
  State<ConnectionTabPage> createState() => _ConnectionTabPageState(params);
}

class _ConnectionTabPageState extends State<ConnectionTabPage> {
  final tabController =
      Get.put(DesktopTabController(tabType: DesktopTabType.remoteScreen));
  final contentKey = UniqueKey();
  static const IconData selectedIcon = Icons.desktop_windows_sharp;
  static const IconData unselectedIcon = Icons.desktop_windows_outlined;

  String? peerId;
  bool _isScreenRectSet = false;
  int? _display;

  var connectionMap = RxList<Widget>.empty(growable: true);

  _ConnectionTabPageState(Map<String, dynamic> params) {
    RemoteCountState.init();
    peerId = params['id'];
    final sessionId = params['session_id'];
    final tabWindowId = params['tab_window_id'];
    final display = params['display'];
    final displays = params['displays'];
    final screenRect = parseParamScreenRect(params);
    _isScreenRectSet = screenRect != null;
    _display = display as int?;
    tryMoveToScreenAndSetFullscreen(screenRect);
    if (peerId != null) {
      ConnectionTypeState.init(peerId!);
      tabController.onSelected = (id) {
        final remotePage = tabController.widget(id);
        if (remotePage is RemotePage) {
          final ffi = remotePage.ffi;
          bind.setCurSessionId(sessionId: ffi.sessionId);
        }
        WindowController.fromWindowId(params['windowId'])
            .setTitle(getWindowNameWithId(id));
        UnreadChatCountState.find(id).value = 0;
      };
      tabController.add(TabInfo(
        key: peerId!,
        label: peerId!,
        selectedIcon: selectedIcon,
        unselectedIcon: unselectedIcon,
        onTabCloseButton: () async {
          if (await desktopTryShowTabAuditDialogCloseCancelled(
            id: peerId!,
            tabController: tabController,
          )) {
            return;
          }
          tabController.closeBy(peerId!);
        },
        page: RemotePage(
          key: ValueKey(peerId),
          id: peerId!,
          sessionId: sessionId == null ? null : SessionID(sessionId),
          tabWindowId: tabWindowId,
          display: display,
          displays: displays?.cast<int>(),
          password: params['password'],
          loginMethod: params['loginMethod'] ?? '',
          toolbarState: ToolbarState(),
          tabController: tabController,
          switchUuid: params['switch_uuid'],
          forceRelay: params['forceRelay'],
          isSharedPassword: params['isSharedPassword'],
        ),
      ));
      _update_remote_count();
    }
    tabController.onRemoved = (_, id) => onRemoveId(id);
    rustDeskWinManager.setMethodHandler(_remoteMethodHandler);
  }

  @override
  void initState() {
    super.initState();

    if (!_isScreenRectSet) {
      Future.delayed(Duration.zero, () {
        restoreWindowPosition(
          WindowType.RemoteDesktop,
          windowId: windowId(),
          peerId: tabController.state.value.tabs.isEmpty
              ? null
              : tabController.state.value.tabs[0].key,
          display: _display,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: DesktopTab(
        controller: tabController,
        barHeight: kDesktopModernRemoteTabBarHeight,
        modernStyle: true,
        maxLabelWidth: 160,
        onWindowCloseButton: handleWindowCloseButton,
        middle: _ActiveSessionDisplayStrip(tabController: tabController),
        tail: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _ActiveSessionTailActions(tabController: tabController),
            _WindowAspectLockAndResolutionSync(tabController: tabController),
            _RelativeMouseModeHint(tabController: tabController),
          ],
        ),
        selectedBorderColor: MyTheme.accent,
        pageViewBuilder: (pageView) => pageView,
        labelGetter: DesktopTab.tablabelGetter,
        tabBuilder: (key, icon, label, themeConf) => Obx(() {
          final connectionType = ConnectionTypeState.find(key);
          if (!connectionType.isValid()) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                icon,
                label,
              ],
            );
          } else {
            bool secure =
                connectionType.secure.value == ConnectionType.strSecure;
            bool direct =
                connectionType.direct.value == ConnectionType.strDirect;
            String msgConn = getConnectionText(
                secure, direct, connectionType.stream_type.value);
            var msgFingerprint = '${translate('Fingerprint')}:\n';
            var fingerprint = FingerprintState.find(key).value;
            if (fingerprint.isEmpty) {
              fingerprint = 'N/A';
            }
            if (fingerprint.length > 5 * 8) {
              var first = fingerprint.substring(0, 39);
              var second = fingerprint.substring(40);
              msgFingerprint += '$first\n$second';
            } else {
              msgFingerprint += fingerprint;
            }

            final statusColor =
                secure ? const Color(0xFF22C55E) : const Color(0xFFF59E0B);
            final tab = Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Tooltip(
                  message: '$msgConn\n$msgFingerprint',
                  child: Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(right: 7),
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withOpacity(0.28),
                          blurRadius: 3,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
                label,
                unreadMessageCountBuilder(UnreadChatCountState.find(key))
                    .marginOnly(left: 4),
              ],
            );

            return Listener(
              onPointerDown: (e) {
                if (e.kind != ui.PointerDeviceKind.mouse) {
                  return;
                }
                final remotePage = tabController.state.value.tabs
                    .firstWhere((tab) => tab.key == key)
                    .page as RemotePage;
                if (remotePage.ffi.ffiModel.pi.isSet.isTrue && e.buttons == 2) {
                  showRightMenu(
                    (CancelFunc cancelFunc) {
                      return _tabMenuBuilder(key, cancelFunc);
                    },
                    target: e.position,
                  );
                }
              },
              child: tab,
            );
          }
        }),
      ),
    );
    final tabWidget = isLinux
        ? buildVirtualWindowFrame(context, child)
        : workaroundWindowBorder(
            context,
            Obx(() => Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                        color: MyTheme.color(context).border!,
                        width: stateGlobal.windowBorderWidth.value),
                  ),
                  child: child,
                )));
    return isMacOS || kUseCompatibleUiMode
        ? tabWidget
        : Obx(() => SubWindowDragToResizeArea(
              key: contentKey,
              child: tabWidget,
              // Specially configured for a better resize area and remote control.
              childPadding: kDragToResizeAreaPadding,
              resizeEdgeSize: stateGlobal.resizeEdgeSize.value,
              enableResizeEdges: subWindowManagerEnableResizeEdges,
              windowId: stateGlobal.windowId,
            ));
  }

  // Note: Some dup code to ../widgets/remote_toolbar
  Widget _tabMenuBuilder(String key, CancelFunc cancelFunc) {
    final List<MenuEntryBase<String>> menu = [];
    const EdgeInsets padding = EdgeInsets.only(left: 8.0, right: 5.0);
    final remotePage = tabController.state.value.tabs
        .firstWhere((tab) => tab.key == key)
        .page as RemotePage;
    final ffi = remotePage.ffi;
    final pi = ffi.ffiModel.pi;
    final perms = ffi.ffiModel.permissions;
    final sessionId = ffi.sessionId;
    final toolbarState = remotePage.toolbarState;
    menu.addAll([
      MenuEntryButton<String>(
        childBuilder: (TextStyle? style) => Obx(() => Text(
              translate(
                  toolbarState.hide.isTrue ? 'Show Toolbar' : 'Hide Toolbar'),
              style: style,
            )),
        proc: () {
          toolbarState.switchHide(sessionId);
          cancelFunc();
        },
        padding: padding,
      ),
    ]);

    if (tabController.state.value.tabs.length > 1) {
      final splitAction = MenuEntryButton<String>(
        childBuilder: (TextStyle? style) => Text(
          translate('Move tab to new window'),
          style: style,
        ),
        proc: () async {
          await DesktopMultiWindow.invokeMethod(
              kMainWindowId,
              kWindowEventMoveTabToNewWindow,
              '${windowId()},$key,$sessionId,RemoteDesktop');
          cancelFunc();
        },
        padding: padding,
      );
      menu.insert(1, splitAction);
    }

    if (perms['restart'] != false &&
        (pi.platform == kPeerPlatformLinux ||
            pi.platform == kPeerPlatformWindows ||
            pi.platform == kPeerPlatformMacOS)) {
      menu.add(MenuEntryButton<String>(
        childBuilder: (TextStyle? style) => Text(
          translate('Restart remote device'),
          style: style,
        ),
        proc: () => showRestartRemoteDevice(
            pi, peerId ?? '', sessionId, ffi.dialogManager),
        padding: padding,
        dismissOnClicked: true,
        dismissCallback: cancelFunc,
      ));
    }

    if (perms['keyboard'] != false && !ffi.ffiModel.viewOnly) {
      menu.add(RemoteMenuEntry.insertLock(sessionId, padding,
          dismissFunc: cancelFunc));

      if (pi.platform == kPeerPlatformLinux || pi.sasEnabled) {
        menu.add(RemoteMenuEntry.insertCtrlAltDel(sessionId, padding,
            dismissFunc: cancelFunc));
      }
    }

    menu.addAll([
      MenuEntryDivider<String>(),
      MenuEntryButton<String>(
        childBuilder: (TextStyle? style) => Text(
          translate('Copy Fingerprint'),
          style: style,
        ),
        proc: () => onCopyFingerprint(FingerprintState.find(key).value),
        padding: padding,
        dismissOnClicked: true,
        dismissCallback: cancelFunc,
      ),
      MenuEntryButton<String>(
        childBuilder: (TextStyle? style) => Text(
          translate('Close'),
          style: style,
        ),
        proc: () async {
          if (await desktopTryShowTabAuditDialogCloseCancelled(
            id: key,
            tabController: tabController,
          )) {
            return;
          }
          tabController.closeBy(key);
          cancelFunc();
        },
        padding: padding,
      )
    ]);

    return mod_menu.PopupMenu<String>(
      items: menu
          .map((entry) => entry.build(
              context,
              const MenuConfig(
                commonColor: _MenuTheme.blueColor,
                height: _MenuTheme.height,
                dividerHeight: _MenuTheme.dividerHeight,
              )))
          .expand((i) => i)
          .toList(),
    );
  }

  void onRemoveId(String id) async {
    if (tabController.state.value.tabs.isEmpty) {
      // Keep calling until the window status is hidden.
      //
      // Workaround for Windows:
      // If you click other buttons and close in msgbox within a very short period of time, the close may fail.
      // `await WindowController.fromWindowId(windowId()).close();`.
      Future<void> loopCloseWindow() async {
        int c = 0;
        final windowController = WindowController.fromWindowId(windowId());
        while (c < 20 &&
            tabController.state.value.tabs.isEmpty &&
            (!await windowController.isHidden())) {
          await windowController.close();
          await Future.delayed(Duration(milliseconds: 100));
          c++;
        }
      }

      loopCloseWindow();
    }
    ConnectionTypeState.delete(id);
    // Clean up relative mouse mode state for this peer.
    stateGlobal.relativeMouseModeState.remove(id);
    _update_remote_count();
  }

  int windowId() {
    return widget.params["windowId"];
  }

  Future<bool> handleWindowCloseButton() async {
    final connLength = tabController.length;
    if (connLength == 1) {
      if (await desktopTryShowTabAuditDialogCloseCancelled(
        id: tabController.state.value.tabs[0].key,
        tabController: tabController,
      )) {
        return false;
      }
    }
    if (connLength <= 1) {
      tabController.clear();
      return true;
    } else {
      final bool res;
      if (!option2bool(kOptionEnableConfirmClosingTabs,
          bind.mainGetLocalOption(key: kOptionEnableConfirmClosingTabs))) {
        res = true;
      } else {
        res = await closeConfirmDialog();
      }
      if (res) {
        tabController.clear();
      }
      return res;
    }
  }

  _update_remote_count() =>
      RemoteCountState.find().value = tabController.length;

  Future<dynamic> _remoteMethodHandler(call, fromWindowId) async {
    debugPrint(
        "[Remote Page] call ${call.method} with args ${call.arguments} from window $fromWindowId");

    dynamic returnValue;
    // for simplify, just replace connectionId
    if (call.method == kWindowEventNewRemoteDesktop) {
      final args = jsonDecode(call.arguments);
      final id = args['id'];
      final switchUuid = args['switch_uuid'];
      final sessionId = args['session_id'];
      final tabWindowId = args['tab_window_id'];
      final display = args['display'];
      final displays = args['displays'];
      final screenRect = parseParamScreenRect(args);
      final prePeerCount = tabController.length;
      Future.delayed(Duration.zero, () async {
        if (stateGlobal.fullscreen.isTrue) {
          await WindowController.fromWindowId(windowId()).setFullscreen(false);
          stateGlobal.setFullscreen(false, procWnd: false);
        }
        await setNewConnectWindowFrame(windowId(), id!, prePeerCount,
            WindowType.RemoteDesktop, display, screenRect);
        Future.delayed(Duration(milliseconds: isWindows ? 100 : 0), () async {
          await windowOnTop(windowId());
        });
      });
      ConnectionTypeState.init(id);
      tabController.add(TabInfo(
        key: id,
        label: id,
        selectedIcon: selectedIcon,
        unselectedIcon: unselectedIcon,
        onTabCloseButton: () async {
          if (await desktopTryShowTabAuditDialogCloseCancelled(
            id: id,
            tabController: tabController,
          )) {
            return;
          }
          tabController.closeBy(id);
        },
        page: RemotePage(
          key: ValueKey(id),
          id: id,
          sessionId: sessionId == null ? null : SessionID(sessionId),
          tabWindowId: tabWindowId,
          display: display,
          displays: displays?.cast<int>(),
          password: args['password'],
          loginMethod: args['loginMethod'] ?? '',
          toolbarState: ToolbarState(),
          tabController: tabController,
          switchUuid: switchUuid,
          forceRelay: args['forceRelay'],
          isSharedPassword: args['isSharedPassword'],
        ),
      ));
    } else if (call.method == kWindowDisableGrabKeyboard) {
      // ???
    } else if (call.method == "onDestroy") {
      tabController.clear();
    } else if (call.method == kWindowActionRebuild) {
      reloadCurrentWindow();
    } else if (call.method == kWindowEventActiveSession) {
      final jumpOk = tabController.jumpToByKey(call.arguments);
      if (jumpOk) {
        windowOnTop(windowId());
      }
      return jumpOk;
    } else if (call.method == kWindowEventActiveDisplaySession) {
      final args = jsonDecode(call.arguments);
      final id = args['id'];
      final display = args['display'];
      final jumpOk = tabController.jumpToByKeyAndDisplay(id, display);
      if (jumpOk) {
        windowOnTop(windowId());
      }
      return jumpOk;
    } else if (call.method == kWindowEventGetRemoteList) {
      return tabController.state.value.tabs
          .map((e) => e.key)
          .toList()
          .join(',');
    } else if (call.method == kWindowEventGetSessionIdList) {
      return tabController.state.value.tabs
          .map((e) => '${e.key},${(e.page as RemotePage).ffi.sessionId}')
          .toList()
          .join(';');
    } else if (call.method == kWindowEventGetCachedSessionData) {
      // Ready to show new window and close old tab.
      final args = jsonDecode(call.arguments);
      final id = args['id'];
      final close = args['close'];
      RemotePage? remotePage;
      try {
        remotePage = tabController.state.value.tabs
            .firstWhere((tab) => tab.key == id)
            .page as RemotePage;
        returnValue = remotePage.ffi.ffiModel.cachedPeerData.toString();
      } catch (e) {
        debugPrint('Failed to get cached session data: $e');
      }
      if (close && returnValue != null && remotePage != null) {
        remotePage.releaseMacOSInputForTabTransfer();
        closeSessionOnDispose[id] = false;
        tabController.closeBy(id);
      }
    } else if (call.method == kWindowEventRemoteWindowCoords) {
      final remotePage =
          tabController.state.value.selectedTabInfo.page as RemotePage;
      final ffi = remotePage.ffi;
      final displayRect = ffi.ffiModel.displaysRect();
      if (displayRect != null) {
        final wc = WindowController.fromWindowId(windowId());
        Rect? frame;
        try {
          frame = await wc.getFrame();
        } catch (e) {
          debugPrint(
              "Failed to get frame of window $windowId, it may be hidden");
        }
        if (frame != null) {
          ffi.cursorModel.moveLocal(0, 0);
          final coords = RemoteWindowCoords(
              frame,
              CanvasCoords.fromCanvasModel(ffi.canvasModel),
              CursorCoords.fromCursorModel(ffi.cursorModel),
              displayRect);
          returnValue = jsonEncode(coords.toJson());
        }
      }
    } else if (call.method == kWindowEventSetFullscreen) {
      stateGlobal.setFullscreen(call.arguments == 'true');
    }
    _update_remote_count();
    return returnValue;
  }
}

/// A widget that displays a hint in the tab bar when relative mouse mode is active.
/// This helps users remember how to exit relative mouse mode.
class _RelativeMouseModeHint extends StatelessWidget {
  final DesktopTabController tabController;

  const _RelativeMouseModeHint({Key? key, required this.tabController})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Check if there are any tabs
      if (tabController.state.value.tabs.isEmpty) {
        return const SizedBox.shrink();
      }

      // Get current selected tab's RemotePage
      final selectedTabInfo = tabController.state.value.selectedTabInfo;
      if (selectedTabInfo.page is! RemotePage) {
        return const SizedBox.shrink();
      }

      final remotePage = selectedTabInfo.page as RemotePage;
      final String peerId = remotePage.id;

      // Use global state to check relative mouse mode (synced from InputModel).
      // This avoids timing issues with FFI registration.
      final isRelativeMouseMode =
          stateGlobal.relativeMouseModeState[peerId] ?? false;

      if (!isRelativeMouseMode) {
        return const SizedBox.shrink();
      }

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
          color: Colors.orange.withOpacity(0.2),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: Colors.orange.withOpacity(0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mouse,
              size: 14,
              color: Colors.orange[700],
            ),
            const SizedBox(width: 4),
            Text(
              translate(
                  'rel-mouse-exit-{${isMacOS ? "Cmd+G" : "Ctrl+Alt"}}-tip'),
              style: TextStyle(
                fontSize: 11,
                color: Colors.orange[700],
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _ActiveRemoteSessionScope extends StatefulWidget {
  final DesktopTabController tabController;
  final Widget Function(BuildContext context, RemotePage remotePage, FFI ffi)
      builder;

  const _ActiveRemoteSessionScope({
    Key? key,
    required this.tabController,
    required this.builder,
  }) : super(key: key);

  @override
  State<_ActiveRemoteSessionScope> createState() =>
      _ActiveRemoteSessionScopeState();
}

class _ActiveRemoteSessionScopeState extends State<_ActiveRemoteSessionScope> {
  bool _postFrameScheduled = false;

  void _scheduleRebuildIfNeeded() {
    if (_postFrameScheduled) return;
    _postFrameScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _postFrameScheduled = false;
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final tabState = widget.tabController.state.value;
      if (tabState.tabs.isEmpty ||
          tabState.selected < 0 ||
          tabState.selected >= tabState.tabs.length) {
        return const SizedBox.shrink();
      }
      final selectedTabInfo = tabState.selectedTabInfo;
      if (selectedTabInfo.page is! RemotePage) {
        return const SizedBox.shrink();
      }
      final remotePage = selectedTabInfo.page as RemotePage;
      if (!Get.isRegistered<FFI>(tag: remotePage.id)) {
        _scheduleRebuildIfNeeded();
        return const SizedBox.shrink();
      }
      final ffi = Get.find<FFI>(tag: remotePage.id);
      return widget.builder(context, remotePage, ffi);
    });
  }
}

class _ActiveSessionDisplayStrip extends StatelessWidget {
  final DesktopTabController tabController;

  const _ActiveSessionDisplayStrip({Key? key, required this.tabController})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return _ActiveRemoteSessionScope(
      tabController: tabController,
      builder: (context, remotePage, ffi) {
        return Obx(() {
          final pi = ffi.ffiModel.pi;
          if (pi.isSet.isFalse || ffi.inputModel.relativeMouseMode.value) {
            return const SizedBox.shrink();
          }
          final privacyModeState = PrivacyModeState.find(remotePage.id);
          final allowSwitch = privacyModeState.isEmpty ||
              allowDisplaySwitchInPrivacyMode(pi, privacyModeState.value);
          final count = pi.displaysCount.value;
          if (!allowSwitch || count <= 1) {
            return const SizedBox.shrink();
          }
          final current = CurrentDisplayState.find(remotePage.id).value;
          final isLight = Theme.of(context).brightness == Brightness.light;
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                width: 1,
                height: 14,
                margin: const EdgeInsets.only(left: 4, right: 4, bottom: 9),
                color: isLight
                    ? const Color(0xFFC4CCD8)
                    : Colors.white.withOpacity(0.18),
              ),
              RemoteDisplayTabStrip(
                displayCount: count,
                currentDisplay: current,
                supportAllDisplays: !isWeb && pi.isSupportMultiDisplay,
                allowDisplaySwitch: allowSwitch,
                roundedBottom: false,
                chromeTabs: true,
                height: 31.0,
                translator: translate,
                onSelectDisplay: (index) {
                  openMonitorInTheSameTab(index, ffi, pi,
                      updateCursorPos: false);
                },
                onDetachDisplay: (index) {
                  openMonitorInNewTabOrWindow(index, ffi.id, pi);
                },
              ),
            ],
          );
        });
      },
    );
  }
}

class _ActiveSessionTailActions extends StatelessWidget {
  final DesktopTabController tabController;

  const _ActiveSessionTailActions({Key? key, required this.tabController})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return _ActiveRemoteSessionScope(
      tabController: tabController,
      builder: (context, remotePage, ffi) {
        return Obx(() {
          if (ffi.ffiModel.pi.isSet.isFalse ||
              ffi.inputModel.relativeMouseMode.value) {
            return const SizedBox.shrink();
          }
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              RemoteTopBarIconButton(
                tooltip: 'Adjust Window',
                icon: Icons.fit_screen_outlined,
                iconSize: 16,
                onTap: () {
                  ScreenAdjustor(
                    id: remotePage.id,
                    ffi: ffi,
                    cbExitFullscreen: () => stateGlobal.setFullscreen(false),
                  ).adjustWindowToFitContent(context);
                },
              ),
              const SizedBox(width: 2),
              RemoteTopBarIconButton(
                tooltip: 'Fullscreen',
                icon: Icons.fullscreen_rounded,
                iconSize: 17,
                onTap: () => stateGlobal.setFullscreen(true),
              ),
              const SizedBox(width: 2),
              MultiProvider(
                providers: [
                  ChangeNotifierProvider<FfiModel>.value(value: ffi.ffiModel),
                  ChangeNotifierProvider<RecordingModel>.value(
                      value: ffi.recordingModel),
                ],
                child: RemoteMoreActionsButton(
                  id: remotePage.id,
                  ffi: ffi,
                  state: remotePage.toolbarState,
                  setFullscreen: (v) => stateGlobal.setFullscreen(v),
                ),
              ),
              const SizedBox(width: 2),
            ],
          );
        });
      },
    );
  }
}

class _FullscreenResBackup {
  final FFI ffi;
  final SessionID sessionId;
  final int displayIndex;
  final int width;
  final int height;

  const _FullscreenResBackup({
    required this.ffi,
    required this.sessionId,
    required this.displayIndex,
    required this.width,
    required this.height,
  });
}

class _WindowAspectLockAndResolutionSync extends StatefulWidget {
  final DesktopTabController tabController;

  const _WindowAspectLockAndResolutionSync({
    Key? key,
    required this.tabController,
  }) : super(key: key);

  @override
  State<_WindowAspectLockAndResolutionSync> createState() =>
      _WindowAspectLockAndResolutionSyncState();
}

class _WindowAspectLockAndResolutionSyncState
    extends State<_WindowAspectLockAndResolutionSync> {
  final List<Worker> _globalWorkers = [];
  final List<Worker> _sessionWorkers = [];
  FFI? _boundFfi;
  bool _syncScheduled = false;
  Timer? _autoFitTimer;
  String? _lastAspectKey;
  String? _lastAutoFitKey;
  String? _attemptedFsMatchKey;
  _FullscreenResBackup? _fsBackup;

  @override
  void initState() {
    super.initState();
    _globalWorkers.addAll([
      ever(widget.tabController.state, (_) => _onStateChanged()),
      ever(stateGlobal.fullscreen, (_) => _scheduleSync()),
      ever(stateGlobal.isMaximized, (_) => _scheduleSync()),
    ]);
    _bindActiveSession();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant _WindowAspectLockAndResolutionSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabController != widget.tabController) {
      for (final w in _globalWorkers) {
        w.dispose();
      }
      _globalWorkers
        ..clear()
        ..addAll([
          ever(widget.tabController.state, (_) => _onStateChanged()),
          ever(stateGlobal.fullscreen, (_) => _scheduleSync()),
          ever(stateGlobal.isMaximized, (_) => _scheduleSync()),
        ]);
      _bindActiveSession();
      _scheduleSync();
    }
  }

  @override
  void dispose() {
    _autoFitTimer?.cancel();
    for (final w in _globalWorkers) {
      w.dispose();
    }
    _globalWorkers.clear();
    _unbindSession();
    _restoreBackupIfNeeded();
    ScreenAdjustor.syncMacOSAspectLock(enabled: false);
    super.dispose();
  }

  RemotePage? _currentRemotePage() {
    final tabState = widget.tabController.state.value;
    if (tabState.tabs.isEmpty ||
        tabState.selected < 0 ||
        tabState.selected >= tabState.tabs.length) {
      return null;
    }
    final page = tabState.tabs[tabState.selected].page;
    return page is RemotePage ? page : null;
  }

  void _onStateChanged() {
    _bindActiveSession();
    _scheduleSync();
  }

  void _bindActiveSession() {
    final page = _currentRemotePage();
    final nextFfi = page?.ffi;
    if (identical(_boundFfi, nextFfi)) {
      return;
    }
    _unbindSession();
    _boundFfi = nextFfi;
    if (nextFfi != null) {
      nextFfi.canvasModel.addListener(_scheduleSync);
      nextFfi.ffiModel.addListener(_scheduleSync);
      _sessionWorkers.addAll([
        ever(nextFfi.ffiModel.pi.isSet, (_) => _scheduleSync()),
        ever(nextFfi.inputModel.relativeMouseMode, (_) => _scheduleSync()),
      ]);
    }
  }

  void _unbindSession() {
    for (final w in _sessionWorkers) {
      w.dispose();
    }
    _sessionWorkers.clear();
    _boundFfi?.canvasModel.removeListener(_scheduleSync);
    _boundFfi?.ffiModel.removeListener(_scheduleSync);
    _boundFfi = null;
  }

  void _scheduleSync() {
    if (!mounted || _syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (mounted) {
        _syncNow();
      }
    });
  }

  Future<void> _restoreBackupIfNeeded() async {
    final backup = _fsBackup;
    if (backup == null) return;
    _fsBackup = null;
    if (backup.ffi.closed) return;
    try {
      await bind.sessionChangeResolution(
        sessionId: backup.sessionId,
        display: backup.displayIndex,
        width: backup.width,
        height: backup.height,
      );
    } catch (_) {}
  }

  Future<void> _syncNow() async {
    if (!mounted) return;
    final page = _currentRemotePage();
    final ffi = page?.ffi;

    await _syncFullscreenResolution(ffi);
    if (!mounted) return;

    final canLock = isMacOS &&
        page != null &&
        ffi != null &&
        !ffi.closed &&
        ffi.ffiModel.pi.isSet.isTrue &&
        stateGlobal.fullscreen.isFalse &&
        stateGlobal.isMaximized.isFalse &&
        !ffi.inputModel.relativeMouseMode.value &&
        ffi.canvasModel.viewStyle.style == kRemoteViewStyleAdaptive &&
        ffi.canvasModel.getDisplayWidth() > 0 &&
        ffi.canvasModel.getDisplayHeight() > 0;

    if (!canLock) {
      if (_lastAspectKey != null) {
        _lastAspectKey = null;
        await ScreenAdjustor.syncMacOSAspectLock(enabled: false);
      }
      if (ffi == null ||
          ffi.canvasModel.viewStyle.style != kRemoteViewStyleAdaptive) {
        _lastAutoFitKey = null;
      }
      return;
    }

    final dw = ffi.canvasModel.getDisplayWidth();
    final dh = ffi.canvasModel.getDisplayHeight();
    final chromeW = CanvasModel.leftToEdge + CanvasModel.rightToEdge;
    final chromeH = CanvasModel.topToEdge + CanvasModel.bottomToEdge;
    final aspectKey = '${ffi.sessionId.hashCode}:$dw:$dh:$chromeW:$chromeH';
    if (_lastAspectKey != aspectKey) {
      _lastAspectKey = aspectKey;
      await ScreenAdjustor.syncMacOSAspectLock(
        enabled: true,
        aspectWidth: dw.toDouble(),
        aspectHeight: dh.toDouble(),
        chromeWidth: chromeW,
        chromeHeight: chromeH,
      );
    }

    final autoFitKey = '${ffi.sessionId.hashCode}:$dw:$dh:adaptive';
    if (_lastAutoFitKey != autoFitKey) {
      _lastAutoFitKey = autoFitKey;
      _autoFitTimer?.cancel();
      _autoFitTimer = Timer(const Duration(milliseconds: 180), () {
        if (!mounted ||
            stateGlobal.fullscreen.isTrue ||
            stateGlobal.isMaximized.isTrue) {
          return;
        }
        final activePage = _currentRemotePage();
        final activeFfi = activePage?.ffi;
        if (activePage == null ||
            activeFfi == null ||
            activeFfi.closed ||
            activeFfi.canvasModel.viewStyle.style != kRemoteViewStyleAdaptive) {
          return;
        }
        ScreenAdjustor(
          id: activePage.id,
          ffi: activeFfi,
          cbExitFullscreen: () => stateGlobal.setFullscreen(false),
        ).adjustWindowToFitContent(context, false);
      });
    }
  }

  Future<void> _syncFullscreenResolution(FFI? ffi) async {
    if (stateGlobal.fullscreen.isFalse) {
      _attemptedFsMatchKey = null;
      await _restoreBackupIfNeeded();
      return;
    }

    if (ffi == null || ffi.closed || ffi.ffiModel.pi.isSet.isFalse) {
      return;
    }

    final pi = ffi.ffiModel.pi;
    final displayIndex = pi.currentDisplay;
    if (_fsBackup != null &&
        (_fsBackup!.sessionId != ffi.sessionId ||
            _fsBackup!.displayIndex != displayIndex)) {
      await _restoreBackupIfNeeded();
    }

    if (ffi.canvasModel.viewStyle.style != kRemoteViewStyleAdaptive) {
      await bind.sessionSetViewStyle(
        sessionId: ffi.sessionId,
        value: kRemoteViewStyleAdaptive,
      );
      await ffi.canvasModel.updateViewStyle();
    }

    if (displayIndex == kAllDisplayValue ||
        ffi.ffiModel.viewOnly ||
        ffi.ffiModel.permissions['keyboard'] == false) {
      return;
    }

    final matchKey = '${ffi.sessionId.hashCode}:$displayIndex';
    if (_attemptedFsMatchKey == matchKey) {
      return;
    }
    final display = pi.tryGetDisplayIfNotAllDisplay();
    if (display == null || display.width <= 0 || display.height <= 0) {
      return;
    }
    _attemptedFsMatchKey = matchKey;

    Size? localSize = await ScreenAdjustor.getLocalScreenPhysicalSize();
    if (!mounted) return;
    localSize ??= MediaQuery.maybeOf(context)?.size;
    if (localSize == null || localSize.width <= 0 || localSize.height <= 0) {
      return;
    }

    final best = ScreenAdjustor.pickBestMatchingResolution(
      targetAspectWidth: localSize.width,
      targetAspectHeight: localSize.height,
      currentWidth: display.width,
      currentHeight: display.height,
      supportedResolutions: pi.resolutions,
      isVirtualDisplay: ffi.ffiModel.isVirtualDisplayResolution,
    );
    if (best == null ||
        (best.width == display.width && best.height == display.height)) {
      return;
    }

    _fsBackup = _FullscreenResBackup(
      ffi: ffi,
      sessionId: ffi.sessionId,
      displayIndex: displayIndex,
      width: display.width,
      height: display.height,
    );
    try {
      await bind.sessionChangeResolution(
        sessionId: ffi.sessionId,
        display: displayIndex,
        width: best.width,
        height: best.height,
      );
    } catch (_) {
      _fsBackup = null;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
