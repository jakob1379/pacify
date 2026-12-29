import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';

const trackingNotificationId = 1000;
const stopTrackingCommand = 'stopTracking';
const _pendingStopTrackingKey = 'pendingStopTracking';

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
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    if (starter != TaskStarter.system) return;
    // Android restarts this service without the app after killing the process.
    await FlutterForegroundTask.updateService(
      notificationTitle: 'Pace tracking stopped',
      notificationText: 'Android closed Pacify. Open it to start again.',
    );
  }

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

  Future<bool?> canRunInBackground() async {
    try {
      return await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    } catch (_) {
      return null;
    }
  }

  Future<void> requestBackgroundUse() async {
    try {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    } catch (_) {
      // Some phones have no such dialog; tracking still works without it.
    }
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
}
