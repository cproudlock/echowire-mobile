import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:dynamic_app_icon_flutter_plus/dynamic_app_icon_flutter_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxer_app/core/account_sessions/visibility.dart';
import 'package:fluxer_app/core/api/fluxer_client_provider.dart';
import 'package:fluxer_app/core/app_lock/app_lock_controller.dart';
import 'package:fluxer_app/core/audio/app_media_audio_session.dart';
import 'package:fluxer_app/core/desktop/window/main_window.dart';
import 'package:fluxer_app/core/platform/fluxer_platform.dart';
import 'package:fluxer_app/core/providers/app/local_day_provider.dart';
import 'package:fluxer_app/core/providers/app/memory_trim.dart';
import 'package:fluxer_app/core/providers/gateway/connection_provider.dart';
import 'package:fluxer_app/core/providers/instance/well_known_provider.dart';
import 'package:fluxer_app/features/profile/providers/user_settings_status_provider.dart';
import 'package:fluxer_app/l10n/app_locale_provider.dart';
import 'package:fluxer_app/shared/external_links/external_url_launcher.dart';
import 'package:fluxer_dart/gateway.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ui_lifecycle_provider.g.dart';

bool isAppUiForegroundLifecycle(
  AppLifecycleState state, {
  required bool wasForeground,
}) {
  return switch (state) {
    AppLifecycleState.resumed => true,
    AppLifecycleState.inactive => wasForeground || !_isMobileTarget,
    _ => false,
  };
}

bool get _isMobileTarget =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.android;

bool shouldCloseInAppBrowserOnLifecycleResume({
  required bool wasForeground,
  required AppLifecycleState state,
}) {
  return !wasForeground && state == AppLifecycleState.resumed;
}

@Riverpod(keepAlive: true)
class AppUiForeground extends _$AppUiForeground {
  @override
  bool build() {
    ref.listen<SessionVisibility>(sessionVisibilityProvider, (
      SessionVisibility? previous,
      SessionVisibility next,
    ) {
      if (next != SessionVisibility.active) {
        setResumed(false);
      } else if (previous != SessionVisibility.active) {
        setResumed(_appIsForeground(wasForeground: true));
      }
    });
    return isActiveSession(ref) && _appIsForeground(wasForeground: false);
  }

  static bool _appIsForeground({required bool wasForeground}) {
    final AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
    return state != null &&
        isAppUiForegroundLifecycle(state, wasForeground: wasForeground);
  }

  // Keep the notifier API stable for tests and lifecycle call sites.
  void setResumed(bool value) {
    if (state == value) {
      return;
    }
    state = value;
  }
}

class AppUiLifecycleObserver extends ConsumerStatefulWidget {
  const AppUiLifecycleObserver({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppUiLifecycleObserver> createState() =>
      _AppUiLifecycleObserverState();
}

class _AppUiLifecycleObserverState extends ConsumerState<AppUiLifecycleObserver>
    with WidgetsBindingObserver {
  Timer? _localDayTimer;
  Timer? _backgroundTrimTimer;
  bool _desktopWindowHidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (isFluxerDesktopOs) {
      _desktopWindowHidden = isDesktopMainWindowHidden();
      desktopMainWindow.addListener(_onDesktopWindowChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _syncLifecycle(WidgetsBinding.instance.lifecycleState);
    });
  }

  @override
  void dispose() {
    _localDayTimer?.cancel();
    _backgroundTrimTimer?.cancel();
    if (isFluxerDesktopOs) {
      desktopMainWindow.removeListener(_onDesktopWindowChanged);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    ref.read(appLockControllerProvider.notifier).onLifecycleChanged(state);
    _syncLifecycle(state);
  }

  @override
  void didHaveMemoryPressure() {
    super.didHaveMemoryPressure();
    if (!mounted) {
      return;
    }
    trimFluxerAppMemory(ref, aggressive: true);
  }

  void _onDesktopWindowChanged() {
    final bool hidden = isDesktopMainWindowHidden();
    if (hidden == _desktopWindowHidden) {
      return;
    }
    _desktopWindowHidden = hidden;
    if (hidden && mounted) {
      trimFluxerAppMemory(ref, aggressive: true);
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    super.didChangeLocales(locales);
    ref.read(systemLocalesProvider.notifier).updateFromPlatform(locales);
  }

  void _syncLifecycle(AppLifecycleState? state) {
    if (!mounted || state == null) {
      return;
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      pauseFluxerAppMedia();
      _backgroundTrimTimer ??= Timer(kBackgroundMemoryTrimDelay, () {
        _backgroundTrimTimer = null;
        if (mounted) {
          trimFluxerAppMemory(ref, aggressive: false);
        }
      });
      if (Platform.isAndroid) {
        unawaited(DynamicAppIconFlutterPlus.applyPendingIcon());
      }
    }
    final bool wasForeground = ref.read(appUiForegroundProvider);
    final bool isForeground = isAppUiForegroundLifecycle(
      state,
      wasForeground: wasForeground,
    );
    if (shouldCloseInAppBrowserOnLifecycleResume(
      wasForeground: wasForeground,
      state: state,
    )) {
      unawaited(closeInAppBrowserIfOpen());
    }
    ref.read(appUiForegroundProvider.notifier).setResumed(isForeground);
    _syncAfkPresence(state);
    if (isForeground) {
      _backgroundTrimTimer?.cancel();
      _backgroundTrimTimer = null;
      _syncLocalDay();
    } else {
      _localDayTimer?.cancel();
      _localDayTimer = null;
    }
    if (!wasForeground && isForeground) {
      unawaited(ref.read(wellKnownProvider.notifier).refresh());
    }
    unawaited(
      AppMediaAudioSession.instance.setForeground(foreground: isForeground),
    );
    if (isForeground) {
      unawaited(AppMediaAudioSession.instance.syncForegroundSession());
    }
  }

  /// Marks the gateway session AFK while the app is backgrounded.
  ///
  /// The gateway BUFFERS (does not send) push notifications for a message while
  /// the recipient has a connected, non-AFK session — `is_push_eligible` in
  /// presence_update.erl requires `all_sessions_afk`. A backgrounded mobile app
  /// stays connected but never marked AFK, so DM pushes are buffered; when the
  /// user reopens the app and reads the message, the ack CLEARS the buffered
  /// push (maybe_ack_push_buffer) and it never fires. Sending `afk=true` on
  /// background makes the session push-eligible so the gateway sends the FCM
  /// immediately. `updatePresence` also stores the presence, so it re-sends on
  /// the next identify/reconnect. (Fully-offline delivery is handled separately
  /// by the gateway's handle_offline_dispatch.)
  void _syncAfkPresence(AppLifecycleState state) {
    final bool afk;
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        afk = true;
      case AppLifecycleState.resumed:
        afk = false;
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        return; // transient/terminal — don't toggle presence
    }
    // No live gateway connection without an auth token (reading the provider
    // would throw); nothing to update until the user is signed in.
    if (ref.read(fluxerAuthTokenProvider) == null) {
      return;
    }
    final GatewayConnection connection = ref.read(gatewayConnectionProvider);
    final String status =
        ref.read(userSettingsStatusProvider)?.status ?? 'online';
    connection.updatePresence(
      GatewayPresence(status: status, afk: afk, mobile: true),
    );
  }

  void _syncLocalDay() {
    _localDayTimer?.cancel();
    if (!mounted) {
      _localDayTimer = null;
      return;
    }
    ref.read(localDayProvider.notifier).sync();
    ref.read(relativeTimeTickProvider.notifier).tick();
    _localDayTimer = Timer(nextLocalDayCheckDelay(clock.now()), _syncLocalDay);
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
