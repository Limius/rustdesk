import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart' show SessionID, checkUpdate;
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/fullscreen_topbar_controller.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';
import 'package:visibility_detector/visibility_detector.dart';

class _TestBinding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool isOutgoingOnly({dynamic hint}) => false;

  @override
  String getLocalFlutterOption({required String k, dynamic hint}) => '';

  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';

  @override
  Future<void> mainSetLocalOption(
          {required String key, required String value, dynamic hint}) async {}

  @override
  String mainGetBuildinOption({required String key, dynamic hint}) => '';

  @override
  String mainGetUserDefaultOption({required String key, dynamic hint}) => '';

  @override
  String mainGetPeerOptionSync(
          {required String id, required String key, dynamic hint}) =>
      '';

  @override
  bool mainCurrentIsWayland({dynamic hint}) => false;

  @override
  String mainGetMainDisplay({dynamic hint}) => '{"w":1920,"h":1080}';

  @override
  String mainGetDisplays({dynamic hint}) => '[{"x":0,"y":0,"w":1920,"h":1080}]';

  @override
  String mainSupportedInputSource({dynamic hint}) => '';

  @override
  String mainGetInputSource({dynamic hint}) => '';

  @override
  bool isDisableAccount({dynamic hint}) => false;

  @override
  bool isDisableAb({dynamic hint}) => false;

  @override
  bool isDisableGroupPanel({dynamic hint}) => false;

  @override
  int versionToNumber({required String v, dynamic hint}) => 10400;

  @override
  int peerGetSessionsCount(
          {required String id, required int connType, dynamic hint}) =>
      1;

  @override
  String? sessionGetCommonSync(
          {required SessionID sessionId,
          required String key,
          required String param,
          dynamic hint}) =>
      null;

  @override
  Future<String?> sessionGetViewStyle(
          {required SessionID sessionId, dynamic hint}) async =>
      kRemoteViewStyleAdaptive;

  @override
  Future<String?> sessionGetScrollStyle(
          {required SessionID sessionId, dynamic hint}) async =>
      kRemoteScrollStyleAuto;

  @override
  Future<int> sessionGetEdgeScrollEdgeThickness(
          {required SessionID sessionId, dynamic hint}) async =>
      100;

  @override
  Future<String?> sessionGetImageQuality(
          {required SessionID sessionId, dynamic hint}) async =>
      kRemoteImageQualityBalanced;

  @override
  Future<bool?> sessionGetToggleOption(
          {required SessionID sessionId,
          required String arg,
          dynamic hint}) async =>
      false;

  @override
  bool sessionGetToggleOptionSync(
          {required SessionID sessionId, required String arg, dynamic hint}) =>
      false;

  @override
  Future<String?> sessionGetOption(
          {required SessionID sessionId,
          required String arg,
          dynamic hint}) async =>
      '';

  @override
  Future<String?> sessionGetKeyboardMode(
          {required SessionID sessionId, dynamic hint}) async =>
      kKeyMapMode;

  @override
  bool sessionIsKeyboardModeSupported(
          {required SessionID sessionId,
          required String mode,
          dynamic hint}) =>
      true;

  @override
  String? sessionGetReverseMouseWheelSync(
          {required SessionID sessionId, dynamic hint}) =>
      'N';

  @override
  Future<String> sessionAlternativeCodecs(
          {required SessionID sessionId, dynamic hint}) async =>
      '{"vp8":true,"av1":false,"h264":true,"h265":false}';

  @override
  bool sessionIsMultiUiSession(
          {required SessionID sessionId, dynamic hint}) =>
      false;

  @override
  bool mainHasFileClipboard({dynamic hint}) => false;

  @override
  String sessionGetDisplaysAsIndividualWindows(
          {required SessionID sessionId, dynamic hint}) =>
      'N';

  @override
  String sessionGetUseAllMyDisplaysForTheRemoteSession(
          {required SessionID sessionId, dynamic hint}) =>
      'N';

  @override
  Future<void> sessionPeerOption(
      {required SessionID sessionId,
      required String name,
      required String value,
      dynamic hint}) async {}

  @override
  Future<void> sessionToggleOption(
      {required SessionID sessionId,
      required String value,
      dynamic hint}) async {}

  @override
  Future<void> sessionSetViewStyle(
      {required SessionID sessionId,
      required String value,
      dynamic hint}) async {}

  @override
  Future<void> sessionRequestVoiceCall(
      {required SessionID sessionId, dynamic hint}) async {}
}

class _TestSession extends Fake implements FFI {
  @override
  bool closed = false;
  @override
  String id;
  @override
  final SessionID sessionId = const Uuid().v4obj();
  @override
  ConnType connType = ConnType.defaultConn;
  @override
  late final FfiModel ffiModel = FfiModel(WeakReference(this));
  @override
  late final InputModel inputModel = InputModel(WeakReference(this));
  @override
  late final RecordingModel recordingModel = RecordingModel(WeakReference(this));
  @override
  late final ChatModel chatModel = ChatModel(WeakReference(this));
  @override
  late final CanvasModel canvasModel = CanvasModel(WeakReference(this));
  @override
  late final CursorModel cursorModel = CursorModel(WeakReference(this));
  @override
  late final ShortcutModel shortcutModel = ShortcutModel(WeakReference(this));
  @override
  late final ElevationModel elevationModel =
      ElevationModel(WeakReference(this));
  @override
  late final QualityMonitorModel qualityMonitorModel =
      QualityMonitorModel(WeakReference(this));

  _TestSession(this.id) {
    PrivacyModeState.init(id);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _TestBinding binding;

  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    binding = _TestBinding();
    platformFFI.setBindingForTesting(binding);
    stateGlobal.setFullscreen(false, procWnd: false);
    stateGlobal.showTabBar.value = true;
    stateGlobal.setTabBarHeight(kDesktopRemoteTabBarHeight);
  });

  tearDown(() {
    Get.reset();
    stateGlobal.setFullscreen(false, procWnd: false);
    stateGlobal.showTabBar.value = true;
    stateGlobal.setTabBarHeight(kDesktopRemoteTabBarHeight);
  });

  testWidgets(
      'DesktopTab(modernStyle: true, barHeight: 38.0) uses integrated capsule tabs and syncs tabBarHeight',
      (tester) async {
    final tabController =
        DesktopTabController(tabType: DesktopTabType.remoteScreen);
    tabController.add(TabInfo(
      key: 'peer-1',
      label: 'Peer 1',
      selectedIcon: Icons.desktop_windows_sharp,
      unselectedIcon: Icons.desktop_windows_outlined,
      page: const SizedBox.expand(),
    ));
    tabController.add(TabInfo(
      key: 'peer-2',
      label: 'Peer 2',
      selectedIcon: Icons.desktop_windows_sharp,
      unselectedIcon: Icons.desktop_windows_outlined,
      page: const SizedBox.expand(),
    ));

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: DesktopTab(
            controller: tabController,
            barHeight: kDesktopModernRemoteTabBarHeight,
            modernStyle: true,
            selectedBorderColor: Colors.blue,
            tail: const AddButton(modernStyle: true),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(stateGlobal.tabBarHeight, 38.0);
    expect(stateGlobal.restoredTabBarHeight, 38.0);

    final barContainer = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(DesktopTab),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(barContainer.constraints?.maxHeight, 38.0);
    expect(barContainer.color, const Color(0xFFDFE4EC));

    final bridgeFinder = find.descendant(
      of: find.byType(DesktopTab),
      matching: find.byWidgetPredicate(
        (w) => w is Container && w.color == const Color(0xFFF8FAFC),
      ),
    );
    expect(bridgeFinder, findsOneWidget);

    final borderFinder = find.descendant(
      of: find.byType(DesktopTab),
      matching: find.byWidgetPredicate(
        (w) => w is Container && w.color == const Color(0xFFD0D7E2),
      ),
    );
    expect(borderFinder, findsOneWidget);

    // Selected remote host badge uses quiet rounded capsule without heavy blue underline.
    final selectedCapsules = tester
        .widgetList<Container>(
          find.ancestor(
            of: find.text('Peer 2'),
            matching: find.byType(Container),
          ),
        )
        .where((c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).color ==
                Colors.white.withOpacity(0.68) &&
            (c.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(7))
        .toList();
    expect(selectedCapsules, hasLength(1));

    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets(
      'RemoteMoreActionsButton opens complete submenu tree without Provider errors',
      (tester) async {
    final ffi = _TestSession('123456');
    ffi.ffiModel.pi.platform = kPeerPlatformAndroid;
    ffi.ffiModel.pi.version = '1.4.5';
    ffi.ffiModel.pi.isSet.value = true;
    final toolbarState = ToolbarState();
    final fsController = FullscreenTopBarController();
    addTearDown(fsController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: Center(
            child: RemoteMoreActionsButton(
              id: '123456',
              ffi: ffi,
              state: toolbarState,
              fullscreenController: fsController,
              onSelectFullscreenPosition: fsController.setPosition,
              onToggleFullscreenHotspotVisible: fsController.setHotspotVisible,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Control Actions'), findsOneWidget);
    expect(find.text('Display Settings'), findsOneWidget);
    expect(find.text('Keyboard Settings'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Start session recording'), findsOneWidget);
    expect(find.text('Mobile Actions'), findsOneWidget);
    expect(find.text('Toolbar Position'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Open Display Settings submenu -> shows view style & quality options.
    await tester.tap(find.text('Display Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Scale adaptive'), findsOneWidget);
    expect(find.text('Scale original'), findsOneWidget);
    expect(find.text('Scale custom'), findsOneWidget);
    expect(find.text('Image Quality'), findsOneWidget);
  });

  testWidgets(
      'RemoteToolbar hides unconditionally in windowed mode when showTabBar is true',
      (tester) async {
    final ffi = _TestSession('999');
    final toolbarState = ToolbarState()
      ..initialized.value = true
      ..hide.value = false
      ..collapse.value = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RemoteToolbar(
            id: '999',
            ffi: ffi,
            state: toolbarState,
            onEnterOrLeaveImageSetter: (_, __) {},
            onEnterOrLeaveImageCleaner: (_) {},
            setRemoteState: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(MenuBar), findsNothing);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    expect(find.byIcon(Icons.fullscreen), findsNothing);
  });

  test('ScreenAdjustor.computeFittedWindowFrame fits aspect ratio and clamps to screen',
      () {
    // 16:9 remote inside 1280px wide window with 38px top tab bar.
    final fitted = ScreenAdjustor.computeFittedWindowFrame(
      wndRect: const Rect.fromLTWH(100, 100, 1280, 900),
      visibleFrame: const Rect.fromLTWH(0, 25, 1920, 1055),
      displayWidth: 1920,
      displayHeight: 1080,
      scale: 1.0,
      magicWidth: 0,
      magicHeight: 0,
      horizontalEdges: 0,
      verticalEdges: 38.0,
    );
    expect(fitted, isNotNull);
    expect(fitted!.width, closeTo(1280, 0.01));
    expect(fitted.height, closeTo(720 + 38.0, 0.01));

    // Tall remote (9:16) whose width-based height would exceed visibleFrame -> clamps height and recalculates width.
    final clamped = ScreenAdjustor.computeFittedWindowFrame(
      wndRect: const Rect.fromLTWH(50, 50, 1000, 800),
      visibleFrame: const Rect.fromLTWH(0, 0, 1440, 900),
      displayWidth: 900,
      displayHeight: 1600,
      scale: 1.0,
      magicWidth: 0,
      magicHeight: 0,
      horizontalEdges: 0,
      verticalEdges: 38.0,
    );
    expect(clamped, isNotNull);
    expect(clamped!.height, closeTo(900, 0.01));
    expect(clamped.width, closeTo((900 - 38.0) * 900 / 1600, 0.01));
  });

  test('ScreenAdjustor.pickBestMatchingResolution selects highest 16:10 mode for MBP fullscreen',
      () {
    final supported = [
      Resolution(2560, 1440),
      Resolution(1920, 1080),
      Resolution(1680, 1050),
      Resolution(1920, 1200),
      Resolution(1600, 900),
    ];

    final picked = ScreenAdjustor.pickBestMatchingResolution(
      targetAspectWidth: 2880,
      targetAspectHeight: 1800,
      currentWidth: 2560,
      currentHeight: 1440,
      supportedResolutions: supported,
    );
    expect(picked, isNotNull);
    expect(picked!.width, 1920);
    expect(picked.height, 1200);

    // Already matching 16:10 -> returns null.
    final alreadyMatched = ScreenAdjustor.pickBestMatchingResolution(
      targetAspectWidth: 2880,
      targetAspectHeight: 1800,
      currentWidth: 1920,
      currentHeight: 1200,
      supportedResolutions: supported,
    );
    expect(alreadyMatched, isNull);

    // Virtual display uses exact target resolution.
    final virtualRes = ScreenAdjustor.pickBestMatchingResolution(
      targetAspectWidth: 2560,
      targetAspectHeight: 1600,
      currentWidth: 2560,
      currentHeight: 1440,
      supportedResolutions: const [],
      isVirtualDisplay: true,
    );
    expect(virtualRes, isNotNull);
    expect(virtualRes!.width, 2560);
    expect(virtualRes.height, 1600);
  });

  test('checkUpdate disables software update checks and clears updateUrl', () {
    stateGlobal.updateUrl.value = 'https://example.com/update';
    checkUpdate();
    expect(kSoftwareUpdateCheckEnabled, isFalse);
    expect(stateGlobal.updateUrl.value, isEmpty);
  });
}
