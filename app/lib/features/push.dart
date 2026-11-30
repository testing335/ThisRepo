import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../core/session.dart';
import 'messages.dart';

const firebaseOptions = FirebaseOptions(
  apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
  appId: String.fromEnvironment('FIREBASE_APP_ID'),
  messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
  projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
);
bool pushReady = false;
StreamSubscription<String>? tokenSubscription;
StreamSubscription<RemoteMessage>? messageSubscription, openedSubscription;
Future<void> initializePush(AppController c) async {
  if (firebaseOptions.appId.isEmpty ||
      firebaseOptions.apiKey.isEmpty ||
      firebaseOptions.projectId.isEmpty)
    return;
  try {
    await Firebase.initializeApp(options: firebaseOptions);
    pushReady = true;
    c.onSessionReady = () => restorePush(c);
    c.beforeLogout = () => disablePush(c);
    tokenSubscription = FirebaseMessaging.instance.onTokenRefresh.listen((
      token,
    ) async {
      if (c.signedIn && c.profile['push_enabled'] == true) {
        try {
          await c.api.command('register_device', {'token': token});
        } catch (_) {
          /* Registration will retry on the next opt-in/session refresh. */
        }
      }
    });
    messageSubscription = FirebaseMessaging.onMessage.listen((message) {
      if (c.signedIn) {
        c.changed();
        c.tell(message.notification?.title ?? 'You have a new notification.');
      }
    });
    openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => openNotification(c, message),
    );
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) openNotification(c, initial);
    await restorePush(c);
  } catch (_) {
    pushReady = false; /* The durable in-app inbox remains available. */
  }
}

Future<void> restorePush(AppController c) async {
  if (!pushReady || !c.signedIn || c.profile['push_enabled'] != true) return;
  final settings = await FirebaseMessaging.instance.getNotificationSettings();
  if (settings.authorizationStatus == AuthorizationStatus.authorized)
    await registerPush(c);
}

Future<void> registerPush(AppController c) async {
  final token = await FirebaseMessaging.instance.getToken();
  if (token != null && c.signedIn)
    await c.api.command('register_device', {'token': token});
}

Future<void> enablePush(AppController c) async {
  if (!pushReady)
    throw const FormatException(
      'Push delivery is not configured for this build. Your in-app inbox remains available.',
    );
  final settings = await FirebaseMessaging.instance.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );
  if (settings.authorizationStatus != AuthorizationStatus.authorized)
    throw const FormatException(
      'Notification permission was declined. Enable it in Android settings to opt in.',
    );
  await registerPush(c);
}

Future<void> disablePush(AppController c) async {
  if (!pushReady) return;
  final token = await FirebaseMessaging.instance.getToken();
  if (token != null && c.signedIn)
    await c.api.command('remove_device', {'token': token});
  await FirebaseMessaging.instance.deleteToken();
}

void openNotification(AppController c, RemoteMessage message) {
  if (!c.signedIn) return;
  final context = c.navigatorKey.currentContext;
  if (context == null) return;
  final type = message.data['entity_type'], id = message.data['entity_id'];
  if (id is! String || id.isEmpty || type is! String) return;
  unawaited(openNotice(context, type, id));
}
