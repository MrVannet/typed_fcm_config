import 'dart:async';

import 'package:typed_fcm_config/typed_fcm_config.dart';
import 'package:flutter/material.dart';

import 'config_router.dart';

/// Example [NotificationNavigator] wired to [ConfigRouter] using
/// `page_transition` animations instead of named `MaterialPageRoute`s.
class ConfigRouterNotificationNavigator implements NotificationNavigator {
  ConfigRouterNotificationNavigator(this.navigatorKey);

  final GlobalKey<NavigatorState> navigatorKey;

  @override
  Future<void> navigate(String route, FcmNotificationMessage message) async {
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) {
      return;
    }

    final page = _buildDestinationPage(route, message);

    // Do not await navigation: Navigator.push only resolves when the pushed
    // page is popped, which would block navigation.markReady() on cold start.
    if (message.action == 'dialog') {
      unawaited(ConfigRouter.pushPageDialog<void>(context, page));
    } else {
      unawaited(ConfigRouter.pushPageAnimation<void>(context, page));
    }
  }

  Widget _buildDestinationPage(String route, FcmNotificationMessage message) {
    if (route.startsWith('/details/')) {
      return NotificationDetailScreen(route: route, message: message);
    }
    return NotificationDetailScreen(route: route, message: message);
  }
}

/// Destination screen displayed when navigating from a notification tap.
class NotificationDetailScreen extends StatelessWidget {
  const NotificationDetailScreen({
    required this.route,
    this.message,
    super.key,
  });

  final String route;
  final FcmNotificationMessage? message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('Destination: $route')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Chip(
                  avatar: Icon(
                    Icons.verified_user_outlined,
                    color: colorScheme.primary,
                  ),
                  label: const Text('Route verified by RouteAllowlist'),
                ),
                const SizedBox(height: 16),
                Text(
                  message?.title ?? 'Notification Target',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(message?.body ?? 'Opened route $route'),
                const SizedBox(height: 16),
                Text('Route: $route'),
                Text('Message ID: ${message?.messageId ?? 'N/A'}'),
                Text('Type: ${message?.type.value ?? 'unknown'}'),
                Text('Channel: ${message?.channelId ?? 'default'}'),
                Text('Source: ${message?.source.name ?? 'unknown'}'),
                if (message != null && message!.data.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    'Custom Data:',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  ...message!.data.entries.map(
                    (MapEntry<String, dynamic> e) =>
                        Text('${e.key}: ${e.value}'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
