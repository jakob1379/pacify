import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

const trackingNotificationId = 1000;
const stopTrackingCommand = 'stopTracking';
const _pendingStopTrackingKey = 'pendingStopTracking';
const _trackingNotificationChannel = MethodChannel(
  'com.jgalabs.pacify/tracking',
);

void initializeForegroundService() {
  FlutterForegroundTask.initCommunicationPort();
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'notification_channel_id',
      channelName: 'Pace tracking',
      channelDescription: 'Shows whether Pacify is tracking your pace.',
      channelImportance: NotificationChannelImportance.LOW,
      priority: NotificationPriority.LOW,
      onlyAlertOnce: true,
    ),
    iosNotificationOptions: const IOSNotificationOptions(
      showNotification: true,
      playSound: false,
    ),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.once(),
      autoRunOnBoot: false,
      allowWakeLock: true,
      allowWifiLock: false,
    ),
  );
}

@pragma('vm:entry-point')
void startTrackingNotificationCallback() {
  FlutterForegroundTask.setTaskHandler(_TrackingNotificationHandler());
}

class _TrackingNotificationHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onNotificationPressed() {
    unawaited(_queueStopTrackingCommand());
  }
}

Future<void> _queueStopTrackingCommand() async {
  try {
    await FlutterForegroundTask.saveData(
      key: _pendingStopTrackingKey,
      value: true,
    );
  } catch (_) {
    // The live command can still stop tracking in the current process.
  }
  FlutterForegroundTask.sendDataToMain(stopTrackingCommand);
}

class TrackingServiceController {
  const TrackingServiceController();

  void addStopTrackingCallback(void Function(Object data) callback) {
    FlutterForegroundTask.addTaskDataCallback(callback);
  }

  void removeStopTrackingCallback(void Function(Object data) callback) {
    FlutterForegroundTask.removeTaskDataCallback(callback);
  }

  void setStartHandler(void Function() handler) {
    setStartTrackingHandler(handler);
  }

  void clearStartHandler() {
    clearStartTrackingHandler();
  }

  Future<bool> hasPendingStop() async {
    try {
      return await FlutterForegroundTask.getData<bool>(
            key: _pendingStopTrackingKey,
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> clearPendingStop() async {
    try {
      await FlutterForegroundTask.removeData(key: _pendingStopTrackingKey);
    } catch (_) {
      // A duplicate stop command remains harmless.
    }
  }

  Future<void> startTracking() async {
    final notificationPermission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notificationPermission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    await clearStoppedTrackingNotification();
    final result = await FlutterForegroundTask.isRunningService
        ? await FlutterForegroundTask.updateService(
            notificationTitle: 'Pace tracking active',
            notificationText: 'Tap to stop pace tracking',
            callback: startTrackingNotificationCallback,
          )
        : await FlutterForegroundTask.startService(
            serviceId: trackingNotificationId,
            serviceTypes: const [ForegroundServiceTypes.health],
            notificationTitle: 'Pace tracking active',
            notificationText: 'Tap to stop pace tracking',
            callback: startTrackingNotificationCallback,
          );
    if (result case ServiceRequestFailure(:final error)) {
      throw error;
    }
  }

  Future<bool> stopTracking() async {
    final result = await FlutterForegroundTask.stopService();
    if (result is ServiceRequestSuccess) return true;

    try {
      return !await FlutterForegroundTask.isRunningService;
    } catch (_) {
      return false;
    }
  }

  Future<void> showStoppedNotification() {
    return showStoppedTrackingNotification();
  }

  Future<void> clearStoppedNotification() {
    return clearStoppedTrackingNotification();
  }
}

void setStartTrackingHandler(void Function() handler) {
  unawaited(_setStartTrackingHandler(handler));
}

void clearStartTrackingHandler() {
  _trackingNotificationChannel.setMethodCallHandler(null);
  unawaited(_setStartTrackingHandlerReady(false));
}

Future<void> _setStartTrackingHandler(void Function() handler) async {
  _trackingNotificationChannel.setMethodCallHandler((call) async {
    if (call.method == 'startTracking') handler();
  });
  await _setStartTrackingHandlerReady(true);
}

Future<void> _setStartTrackingHandlerReady(bool isReady) async {
  try {
    await _trackingNotificationChannel.invokeMethod<void>(
      isReady ? 'startTrackingHandlerReady' : 'startTrackingHandlerCleared',
    );
  } on MissingPluginException {
    // Notification controls are Android-only.
  } on PlatformException {
    // A later handler registration or notification tap can retry delivery.
  }
}

Future<void> clearStoppedTrackingNotification() async {
  await _updateStoppedTrackingNotification('clearStoppedNotification');
}

Future<void> showStoppedTrackingNotification() async {
  await _updateStoppedTrackingNotification('showStoppedNotification');
}

Future<void> _updateStoppedTrackingNotification(String method) async {
  try {
    await _trackingNotificationChannel.invokeMethod<void>(method);
  } on MissingPluginException {
    // Notification controls are Android-only.
  } on PlatformException {
    // Tracking remains usable from the app if the notification cannot update.
  }
}
