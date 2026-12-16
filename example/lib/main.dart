import 'dart:async';

import 'package:typed_fcm_config/typed_fcm_config.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:typed_flavor_config/typed_flavor_config.dart';

import 'config/app_fcm_config.dart';
import 'config/app_firebase_adapters.dart';
import 'navigation/app_navigator.dart';

/// Top-level background message handler required by Firebase Messaging.
///
/// Must remain top-level and annotated with `@pragma('vm:entry-point')`.
/// Never access UI, `BuildContext`, or navigation from this isolate.
@pragma('vm:entry-point')
Future<void> fcmBackgroundMessageHandler(RemoteMessage remoteMessage) async {
  await BackgroundMessageSupport.ensureFirebaseInitializedInBackground();
  final parsed = BackgroundMessageSupport.parseBackgroundMessage(remoteMessage);
  // Perform background-safe work only (e.g. local cache update or analytics).
  assert(parsed.id >= 0);
}

/// Whether to launch in simulated Demo Mode instead of live Firebase.
///
/// Defaults to `false` (live Firebase mode) so real killed-app / background /
/// foreground FCM notifications work immediately on configured devices.
/// Override with `--dart-define=DEMO_MODE=true` when running without Firebase.
const bool kDefaultDemoMode = bool.fromEnvironment(
  'DEMO_MODE',
  defaultValue: false,
);

/// Shared flavor bootstrapper invoked by `main.dart`, `main_dev.dart`,
/// `main_staging.dart`, `main_uat.dart`, and `main_prod.dart`.
Future<void> bootstrapExampleApp(Flavor flavor) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kDefaultDemoMode && !kIsWeb) {
    // Register background isolate handler as early as possible in main().
    BackgroundMessageSupport.registerHandler(fcmBackgroundMessageHandler);
  }
  final config = await loadAppFlavorConfig(flavor);
  FlavorConfig.initialize(config, allowOverride: true);
  runApp(
    FcmConfigExampleApp(
      initialFlavorConfig: config,
      initialDemoMode: kDefaultDemoMode,
    ),
  );
}

Future<void> main() async {
  final flavor = resolveAppFlavor(
    const String.fromEnvironment('FLAVOR', defaultValue: 'dev'),
  );
  await bootstrapExampleApp(flavor);
}

/// Complete Material 3 example application for `fcm_config` integrated with
/// `typed_flavor_config`.
class FcmConfigExampleApp extends StatefulWidget {
  const FcmConfigExampleApp({
    this.initialFlavorConfig,
    this.initialDemoMode = kDefaultDemoMode,
    this.simulatedInitialMessage,
    super.key,
  });

  final FlavorConfig? initialFlavorConfig;
  final bool initialDemoMode;
  final RemoteMessage? simulatedInitialMessage;

  @override
  State<FcmConfigExampleApp> createState() => _FcmConfigExampleAppState();
}

class _FcmConfigExampleAppState extends State<FcmConfigExampleApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final activeTitle =
        widget.initialFlavorConfig?.appName ??
        (FlavorConfig.isInitialized
            ? FlavorConfig.instance.appName
            : 'fcm_config Example');

    return MaterialApp(
      title: activeTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
      ),
      navigatorKey: _navigatorKey,
      home: FcmDashboardScreen(
        navigatorKey: _navigatorKey,
        initialFlavorConfig: widget.initialFlavorConfig,
        initialDemoMode: widget.initialDemoMode,
        simulatedInitialMessage: widget.simulatedInitialMessage,
      ),
    );
  }
}

/// Interactive dashboard demonstrating all `fcm_config` capabilities paired with
/// `typed_flavor_config` (`FlavorConfig`, `JsonLoader`, and `FlavorBanner`).
class FcmDashboardScreen extends StatefulWidget {
  const FcmDashboardScreen({
    required this.navigatorKey,
    this.initialFlavorConfig,
    this.initialDemoMode = kDefaultDemoMode,
    this.simulatedInitialMessage,
    super.key,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final FlavorConfig? initialFlavorConfig;
  final bool initialDemoMode;
  final RemoteMessage? simulatedInitialMessage;

  @override
  State<FcmDashboardScreen> createState() => _FcmDashboardScreenState();
}

class _FcmDashboardScreenState extends State<FcmDashboardScreen> {
  late bool _useDemoMode;
  RemoteMessage? _pendingSimulatedInitialMessage;
  late Flavor _activeFlavor;
  FlavorConfig? _flavorConfig;
  bool _isInitializing = false;
  String _selectedChannelId = AppChannels.general.id;

  AppFirebaseMessagingAdapter? _demoMessaging;
  AppLocalNotificationAdapter? _demoLocal;
  FCMConfig? _fcm;

  NotificationPermissionResult? _permissionResult;
  String? _currentToken;
  final List<String> _tokenRefreshLog = <String>[];
  final List<FcmNotificationMessage> _history = <FcmNotificationMessage>[];
  final List<String> _eventLog = <String>[];
  final Set<String> _selectedBatchTopics = <String>{
    'promotions',
    'announcements',
  };
  final TextEditingController _customTopicController = TextEditingController();
  final TextEditingController _customRouteController = TextEditingController(
    text: '/details/order-42',
  );

  StreamSubscription<FcmNotificationMessage>? _messageSub;
  StreamSubscription<FcmNotificationMessage>? _openedSub;
  StreamSubscription<String>? _tokenRefreshSub;

  static const LogRedactor _redactor = LogRedactor();

  @override
  void initState() {
    super.initState();
    _useDemoMode = widget.initialDemoMode;
    _pendingSimulatedInitialMessage = widget.simulatedInitialMessage;
    _flavorConfig =
        widget.initialFlavorConfig ??
        (FlavorConfig.isInitialized ? FlavorConfig.instance : null);
    _activeFlavor =
        _flavorConfig?.flavor ??
        resolveAppFlavor(
          const String.fromEnvironment('FLAVOR', defaultValue: 'dev'),
        );
    unawaited(_initializeFcm());
  }

  @override
  void dispose() {
    _customTopicController.dispose();
    _customRouteController.dispose();
    unawaited(_teardown());
    super.dispose();
  }

  Future<void> _teardown() async {
    await _messageSub?.cancel();
    await _openedSub?.cancel();
    await _tokenRefreshSub?.cancel();
    await _fcm?.dispose(closeStreams: true);
    await _demoMessaging?.close();
  }

  Future<void> _initializeFcm() async {
    if (_isInitializing) {
      return;
    }
    setState(() => _isInitializing = true);

    try {
      await _teardown();

      // Load and publish the typed FlavorConfig for the selected flavor.
      final loadedFlavorConfig =
          _flavorConfig != null && _flavorConfig!.flavor == _activeFlavor
          ? _flavorConfig!
          : await loadAppFlavorConfig(_activeFlavor);
      FlavorConfig.initialize(loadedFlavorConfig, allowOverride: true);

      final demoMessaging = AppFirebaseMessagingAdapter(
        initialMessage: _pendingSimulatedInitialMessage,
      );
      _pendingSimulatedInitialMessage = null;
      final demoLocal = AppLocalNotificationAdapter();
      final fcm = _useDemoMode
          ? FCMConfig(
              coreAdapter: AppFirebaseCoreAdapter(),
              messagingAdapter: demoMessaging,
              localNotificationAdapter: demoLocal,
              platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
            )
          : FCMConfig();

      // Attach listeners BEFORE initializeFromFlavor() so cold-start
      // getInitialMessage() events are also captured in history and logs.
      _messageSub = fcm.onMessage.listen((FcmNotificationMessage msg) {
        if (!mounted) {
          return;
        }
        setState(() => _history.insert(0, msg));
        _addLog('Foreground message: ${msg.title ?? msg.id}');
      });

      _openedSub = fcm.onNotificationOpened.listen((
        FcmNotificationMessage msg,
      ) {
        if (!mounted) {
          return;
        }
        setState(() => _history.insert(0, msg));
        _addLog(
          'Opened notification (${msg.source.name}): '
          'route=${msg.route ?? 'fallback:/details/${msg.messageId ?? msg.id}'}',
        );
      });

      _tokenRefreshSub = fcm.tokens.onTokenRefresh.listen((String newToken) {
        if (!mounted) {
          return;
        }
        setState(() {
          _currentToken = newToken;
          _tokenRefreshLog.insert(
            0,
            '${TimeOfDay.now().format(context)} — ${_redactor.redactToken(newToken)}',
          );
        });
        _addLog('Token refreshed (${_redactor.redactToken(newToken)})');
      });

      final flavorProvider = AppFlavorFcmProvider(
        flavorConfig: loadedFlavorConfig,
        useNativeFirebaseConfig: !_useDemoMode && !kIsWeb,
        tokenSyncAdapterFactory: (String apiBaseUrl) =>
            CallbackTokenSyncAdapter(
              onSync:
                  (
                    String token, {
                    String? userId,
                    Map<String, Object?>? metadata,
                  }) async {
                    _addLog(
                      'POST $apiBaseUrl/devices/token '
                      '${_redactor.redactToken(token)} '
                      '(user=${userId ?? 'anonymous'})',
                    );
                  },
              onRemove: (String token, {String? userId}) async {
                _addLog(
                  'DELETE $apiBaseUrl/devices/token '
                  '${_redactor.redactToken(token)}',
                );
              },
            ),
      );

      await fcm.initializeFromFlavor(
        flavorProvider: flavorProvider,
        navigator: ConfigRouterNotificationNavigator(widget.navigatorKey),
        routeResolver: (FcmNotificationMessage message) {
          if (message.route != null && message.route!.trim().isNotEmpty) {
            return message.route;
          }
          // Safe internal fallback when a push notification does not include
          // an explicit `data.route` key (still validated by RouteAllowlist).
          return '/details/${message.messageId ?? message.id}';
        },
        onBackgroundMessage: _useDemoMode ? null : fcmBackgroundMessageHandler,
      );

      // Flush any cold-start terminated notification navigation once Navigator
      // is guaranteed mounted.
      if (widget.navigatorKey.currentState != null) {
        await fcm.navigation.markReady();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(fcm.navigation.markReady());
          }
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      }
      final status = await fcm.permissions.getStatus();

      if (!mounted) {
        return;
      }
      setState(() {
        _flavorConfig = loadedFlavorConfig;
        _demoMessaging = _useDemoMode ? demoMessaging : null;
        _demoLocal = _useDemoMode ? demoLocal : null;
        _fcm = fcm;
        _permissionResult = status;
        _currentToken = null;
      });
      _addLog(
        'Initialized (${_useDemoMode ? 'Demo' : 'Firebase'} | '
        '${loadedFlavorConfig.flavor.name} | '
        '${loadedFlavorConfig.applicationId ?? 'N/A'})',
      );
    } on FcmConfigException catch (error) {
      _showError(error.toString());
    } catch (error) {
      _showError('Initialization error: $error');
    } finally {
      if (mounted) {
        setState(() => _isInitializing = false);
      }
    }
  }

  Future<void> _requestPermission() async {
    final fcm = _fcm;
    if (fcm == null) {
      return;
    }
    try {
      final result = await fcm.permissions.requestPermission();
      setState(() => _permissionResult = result);
      _addLog('Permission status: ${result.status.name}');
    } on FcmConfigException catch (error) {
      _showError(error.toString());
    }
  }

  Future<void> _fetchToken() async {
    final fcm = _fcm;
    if (fcm == null) {
      return;
    }
    try {
      final token = await fcm.tokens.getToken(syncWithBackend: true);
      setState(() => _currentToken = token);
      _addLog('Fetched token ${_redactor.redactToken(token)}');
      if (kDebugMode) {
        print('FMC Token: $token');
      }
    } on FcmConfigException catch (error) {
      _showError(error.toString());
    }
  }

  Future<void> _deleteToken() async {
    final fcm = _fcm;
    if (fcm == null) {
      return;
    }
    try {
      await fcm.tokens.deleteToken();
      setState(() => _currentToken = null);
      _addLog('Deleted FCM token');
    } on FcmConfigException catch (error) {
      _showError(error.toString());
    }
  }

  Future<void> _toggleTopic(String topic, bool subscribe) async {
    final fcm = _fcm;
    if (fcm == null) {
      return;
    }
    try {
      if (subscribe) {
        final resolved = await fcm.topics.subscribe(topic);
        _addLog('Subscribed to $resolved');
      } else {
        final resolved = await fcm.topics.unsubscribe(topic);
        _addLog('Unsubscribed from $resolved');
      }
      setState(() {});
    } on FcmConfigException catch (error) {
      _showError(error.toString());
    }
  }

  Future<void> _subscribeSelectedBatch() async {
    final fcm = _fcm;
    if (fcm == null || _selectedBatchTopics.isEmpty) {
      return;
    }
    final result = await fcm.topics.subscribeAll(_selectedBatchTopics);
    setState(() {});
    _addLog(
      'Batch subscribe: ${result.succeeded.length} succeeded, '
      '${result.failures.length} failed',
    );
    if (result.hasFailures) {
      _showError(result.failures.first.error.toString());
    }
  }

  Future<void> _subscribeCustomTopic() async {
    final raw = _customTopicController.text.trim();
    if (raw.isEmpty) {
      return;
    }
    await _toggleTopic(raw, true);
    _customTopicController.clear();
  }

  Future<void> _triggerLocalNotification() async {
    final fcm = _fcm;
    if (fcm == null) {
      return;
    }
    try {
      final msg = FcmNotificationMessage(
        id: DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF,
        messageId: 'local-${DateTime.now().millisecondsSinceEpoch}',
        title: 'Local Alert ($_selectedChannelId)',
        body: 'Triggered via fcm_config LocalNotificationService.',
        channelId: _selectedChannelId,
        route: _customRouteController.text.trim(),
        type: NotificationType.announcement,
        sentTime: DateTime.now().toUtc(),
        source: NotificationSource.local,
      );
      await fcm.localNotifications.show(msg);
      setState(() => _history.insert(0, msg));
      _addLog('Displayed local notification id=${msg.id}');
    } on FcmConfigException catch (error) {
      _showError(error.toString());
    }
  }

  void _addLog(String entry) {
    if (!mounted) {
      return;
    }
    setState(() {
      _eventLog.insert(0, entry);
      if (_eventLog.length > 40) {
        _eventLog.removeLast();
      }
    });
  }

  void _showError(String message) {
    _addLog('ERROR: $message');
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fcm = _fcm;
    final topicState = fcm?.topics.state;
    final flavorConfig = _flavorConfig;

    return FlavorBanner(
      config: flavorConfig,
      color: bannerColorForFlavor(_activeFlavor),
      child: Scaffold(
        appBar: AppBar(
          title: Text(flavorConfig?.appName ?? 'fcm_config Example'),
          actions: <Widget>[
            IconButton(
              tooltip: 'Re-initialize',
              onPressed: _isInitializing ? null : _initializeFcm,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final isWide = constraints.maxWidth >= 860;
            final cards = <Widget>[
              _buildEnvironmentCard(fcm, flavorConfig),
              _buildPermissionAndTokenCard(),
              _buildTopicsCard(fcm, topicState),
              _buildNotificationsAndNavigationCard(fcm),
              _buildHistoryCard(),
              _buildEventLogCard(),
            ];

            if (isWide) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: cards
                      .map(
                        (Widget card) => SizedBox(
                          width: (constraints.maxWidth - 56) / 2,
                          child: card,
                        ),
                      )
                      .toList(),
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: cards.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, int index) => cards[index],
            );
          },
        ),
      ),
    );
  }

  Widget _buildEnvironmentCard(
    FCMConfig? fcm,
    FlavorConfig? flavorConfig,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '1. Initialization & Flavor (typed_flavor_config)',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilterChip(
                label: const Text('Demo Mode (No Credentials)'),
                selected: _useDemoMode,
                onSelected: (bool value) {
                  setState(() => _useDemoMode = value);
                  unawaited(_initializeFcm());
                },
              ),
              SegmentedButton<Flavor>(
                segments: const <ButtonSegment<Flavor>>[
                  ButtonSegment<Flavor>(value: Flavor.dev, label: Text('Dev')),
                  ButtonSegment<Flavor>(
                    value: Flavor.staging,
                    label: Text('Staging'),
                  ),
                  ButtonSegment<Flavor>(value: Flavor.uat, label: Text('UAT')),
                  ButtonSegment<Flavor>(
                    value: Flavor.prod,
                    label: Text('Prod'),
                  ),
                ],
                selected: <Flavor>{_activeFlavor},
                onSelectionChanged: (Set<Flavor> selection) {
                  setState(() {
                    _activeFlavor = selection.first;
                    _flavorConfig = null;
                  });
                  unawaited(_initializeFcm());
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Status: ${fcm?.state.status.name ?? 'uninitialized'}'),
          Text(
            'Flavor: ${flavorConfig?.flavor.name ?? _activeFlavor.name} '
            '(isProduction: ${flavorConfig?.isProduction ?? _activeFlavor.isProduction})',
          ),
          Text(
            'Application / Bundle ID: ${flavorConfig?.applicationId ?? 'loading...'}',
          ),
          Text('API Base URL: ${flavorConfig?.baseUrl ?? 'loading...'}'),
          Text(
            'Logging enabled: ${fcm?.config.enableLogging ?? false} | '
            'debugTools: ${flavorConfig?.isFeatureEnabled('debugTools') ?? false}',
          ),
        ],
      ),
    ),
  );

  Widget _buildPermissionAndTokenCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '2. Permissions & FCM Token',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text('Permission: ${_permissionResult?.status.name ?? 'unknown'}'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.tonal(
                onPressed: _requestPermission,
                child: const Text('Request Permission'),
              ),
              FilledButton(
                onPressed: _fetchToken,
                child: const Text('Get & Sync Token'),
              ),
              OutlinedButton(
                onPressed: _deleteToken,
                child: const Text('Delete Token'),
              ),
              if (_demoMessaging != null)
                OutlinedButton(
                  onPressed: () => _demoMessaging?.simulateTokenRefresh(),
                  child: const Text('Simulate Refresh'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_currentToken != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Current Token (Redacted Display)'),
              subtitle: Text(_redactor.redactToken(_currentToken)),
              trailing: IconButton(
                tooltip: 'Copy full token',
                icon: const Icon(Icons.copy),
                onPressed: () {
                  unawaited(
                    Clipboard.setData(ClipboardData(text: _currentToken!)),
                  );
                  _addLog('Copied token to clipboard');
                },
              ),
            ),
          if (_tokenRefreshLog.isNotEmpty) ...<Widget>[
            const Divider(),
            Text(
              'Token Refresh Events (${_tokenRefreshLog.length}):',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            ..._tokenRefreshLog.take(3).map(Text.new),
          ],
        ],
      ),
    ),
  );

  Widget _buildTopicsCard(FCMConfig? fcm, TopicSubscriptionState? state) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '3. Topic Subscriptions',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kAppPresetTopics.map((String topic) {
                  final resolved = fcm?.topics.resolveTopicName(topic) ?? topic;
                  final isConfirmed =
                      state?.confirmedTopics.contains(resolved) ?? false;
                  return FilterChip(
                    label: Text(topic),
                    selected: isConfirmed,
                    onSelected: (bool selected) =>
                        unawaited(_toggleTopic(topic, selected)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _customTopicController,
                      decoration: const InputDecoration(
                        labelText: 'Custom topic (try "bad topic!" for error)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _subscribeCustomTopic,
                    child: const Text('Subscribe'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.tonal(
                    onPressed: _subscribeSelectedBatch,
                    child: const Text(
                      'Batch Subscribe (promotions, announcements)',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      final result = await fcm?.topics.syncDesiredTopics();
                      if (result != null) {
                        _addLog(
                          'Synced ${result.succeeded.length} desired topics',
                        );
                        setState(() {});
                      }
                    },
                    child: const Text('Sync Desired'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Desired: ${state?.desiredTopics.length ?? 0} | '
                'Server-confirmed: ${state?.confirmedTopics.length ?? 0}',
              ),
            ],
          ),
        ),
      );

  Widget _buildNotificationsAndNavigationCard(FCMConfig? fcm) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '4. Channels, Local & Navigation',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _selectedChannelId,
            decoration: const InputDecoration(
              labelText: 'Android Notification Channel',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: AppChannels.all
                .map(
                  (NotificationChannelConfig ch) => DropdownMenuItem<String>(
                    value: ch.id,
                    child: Text('${ch.name} (${ch.importance.name})'),
                  ),
                )
                .toList(),
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _selectedChannelId = value);
              }
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _customRouteController,
            decoration: const InputDecoration(
              labelText:
                  'Target route (try "/details/42" or "https://evil.test")',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton(
                onPressed: _triggerLocalNotification,
                child: const Text('Show Local Notification'),
              ),
              if (_demoMessaging != null)
                FilledButton.tonal(
                  onPressed: () => _demoMessaging?.simulateForegroundMessage(
                    title: 'Foreground Push',
                    body: 'Arrived on channel $_selectedChannelId',
                    channelId: _selectedChannelId,
                    route: _customRouteController.text.trim(),
                    type: 'news',
                  ),
                  child: const Text('Simulate Foreground FCM'),
                ),
              if (_demoMessaging != null)
                OutlinedButton(
                  onPressed: () => _demoMessaging?.simulateBackgroundTap(
                    title: 'Tapped Push',
                    body: 'Navigates if route passes allowlist',
                    route: _customRouteController.text.trim(),
                  ),
                  child: const Text('Simulate Notification Tap'),
                ),
              OutlinedButton(
                onPressed: () async {
                  await fcm?.localNotifications.cancelAll();
                  _addLog('Cancelled all local notifications');
                },
                child: const Text('Cancel All Local'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildHistoryCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '5. Notification History (${_history.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (_history.isEmpty)
            const Text('No notifications received yet.')
          else
            ..._history
                .take(6)
                .map(
                  (FcmNotificationMessage item) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.title ?? '(No title)'),
                    subtitle: Text(
                      '${item.body ?? ''} • ${item.source.name} • route=${item.route ?? '-'}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Open notification',
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => _demoLocal?.simulateTap(item),
                    ),
                  ),
                ),
        ],
      ),
    ),
  );

  Widget _buildEventLogCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '6. Activity & Error Log',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (_eventLog.isEmpty)
            const Text('No events logged yet.')
          else
            ..._eventLog
                .take(8)
                .map(
                  (String line) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(line, style: const TextStyle(fontSize: 12)),
                  ),
                ),
        ],
      ),
    ),
  );
}
