import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:braille_app/core/crash_log.dart';

/// What the ESP32 reports on its State characteristic.
enum DeviceReadiness {
  /// Not connected yet, or the State value has not been read.
  unknown,

  /// `0x03`: the device accepts another submission.
  ready,

  /// `0x04`: the user must lower all six physical dots first.
  resetRequired,
}

/// Talks to the "BrailleLearner" ESP32 over BLE.
///
/// Implements the contract in `DEMO_DISPLAY/Filip_To_Jozef_Handof.md`:
///
/// * Mask (notify): one byte, bit 0 = dot 1 ... bit 5 = dot 6, sent on Submit.
/// * Control (write): `0x01` correct, `0x02` incorrect (binary, not ASCII).
/// * State (read + notify): `0x03` READY, `0x04` RESET REQUIRED.
///
/// Because the State value can still read `0x03` while the ESP32 is waiting
/// for an answer, this class keeps its own answer-pending state and only
/// accepts a new submission once the device has reported READY again after
/// the previous answer.
class BrailleDevice extends ChangeNotifier {
  final FlutterReactiveBle _ble = FlutterReactiveBle();

  static const _deviceName = 'BrailleLearner';

  static final _serviceUuid = Uuid.parse(
    '4fafc201-1fb5-459e-8fcc-c5c9c331914b',
  );

  /// Mask characteristic: ESP32 -> app, notify.
  static final _maskUuid = Uuid.parse('beb5483e-36e1-4688-b7f5-ea07361b26a8');

  /// Control characteristic: app -> ESP32, write.
  static final _controlUuid = Uuid.parse(
    'a0c14c2b-ce60-4e5e-9a25-946aa608cb37',
  );

  /// State characteristic: ESP32 -> app, read + notify.
  static final _stateUuid = Uuid.parse('22af8bd0-a53c-4bcc-a108-02e73d8b8bd5');

  static const int _controlCorrect = 0x01;
  static const int _controlIncorrect = 0x02;
  static const int _stateReady = 0x03;
  static const int _stateResetRequired = 0x04;

  /// If no screen answers a submission in this time (for example because no
  /// exercise is open), the device is told "incorrect" so it does not stay
  /// stuck waiting for an answer.
  static const Duration _answerTimeout = Duration(seconds: 4);

  static const Duration _reconnectDelay = Duration(seconds: 2);

  String? _deviceId;
  bool _disposed = false;

  bool _isConnected = false;
  bool get isConnected => _isConnected;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

  DeviceReadiness _readiness = DeviceReadiness.unknown;
  DeviceReadiness get readiness => _readiness;

  /// A Mask arrived and no Control answer has been written yet.
  bool _awaitingAnswer = false;

  /// An answer was written; waiting for the device to report READY again.
  bool _answered = false;

  /// True while the app is still handling the last physical submission.
  bool get answerPending => _awaitingAnswer || _answered;

  /// Whether the physical device can take another submission right now.
  bool get canSubmit =>
      _isConnected && _readiness == DeviceReadiness.ready && !answerPending;

  /// The user has to lower all six physical dots before continuing.
  bool get needsDotsLowered =>
      _isConnected && _readiness == DeviceReadiness.resetRequired;

  /// Short status for the UI and screen readers.
  String get statusText {
    if (!_isConnected) {
      return _isScanning ? 'searching for device' : 'Not connected';
    }
    if (_awaitingAnswer) return 'connected, checking answer';
    switch (_readiness) {
      case DeviceReadiness.ready:
        return _answered ? 'connected, waiting for device' : 'connected, ready';
      case DeviceReadiness.resetRequired:
        return 'connected, lower all six dots';
      case DeviceReadiness.unknown:
        return 'connected';
    }
  }

  StreamSubscription<BleStatus>? _statusSub;
  StreamSubscription<DiscoveredDevice>? _scanSubscription;
  StreamSubscription<ConnectionStateUpdate>? _connectionSubscription;
  StreamSubscription<List<int>>? _maskSubscription;
  StreamSubscription<List<int>>? _stateSubscription;
  Timer? _answerTimer;
  Timer? _reconnectTimer;

  final _pressController = StreamController<int>.broadcast();
  final _backspaceController = StreamController<void>.broadcast();

  /// Dot masks submitted on the physical device. Whoever handles one must
  /// call [sendBrailleResult] with the verdict.
  Stream<int> get onPress => _pressController.stream;

  /// The Reset button was pressed while the device was READY and no answer
  /// was pending. Screens treat this like Backspace (go back one letter).
  ///
  /// The firmware has no dedicated byte for this: Reset in READY moves it to
  /// WAITING_DOTS_DOWN, so it reports `0x04` straight after `0x03` without a
  /// Mask in between. That transition only happens on a Reset press.
  Stream<void> get onBackspace => _backspaceController.stream;

  void start() {
    if (_disposed) return;
    _statusSub?.cancel();
    _statusSub = _ble.statusStream.listen((status) {
      CrashLog.log('BLE', 'BLE status: $status');
      if (status == BleStatus.ready && !_isConnected) {
        scanForBrailleDevice();
      }
    });
  }

  // 1. Scan for the BrailleLearner peripheral.
  Future<void> scanForBrailleDevice() async {
    if (_disposed || _isConnected) return;

    if (defaultTargetPlatform == TargetPlatform.android) {
      final permissions = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
      ].request();

      if (!permissions[Permission.bluetoothScan]!.isGranted ||
          !permissions[Permission.bluetoothConnect]!.isGranted) {
        debugPrint('bluetooth permissions not granted');
        return;
      }
    }

    // The permission dialog can outlive the app's root widget.
    if (_disposed || _isConnected) return;

    if (_ble.status != BleStatus.ready) {
      debugPrint('bluetooth status: ${_ble.status}');
      return;
    }

    debugPrint('looking for Braille device service');

    await _scanSubscription?.cancel();
    _setScanning(true);

    _scanSubscription = _ble
        .scanForDevices(
          withServices: [],
          scanMode: ScanMode.lowLatency,
        )
        .listen(
          (device) {
            if (_disposed) return;
            if (device.name != _deviceName &&
                !device.serviceUuids.contains(_serviceUuid)) {
              return;
            }

            debugPrint(
              'found BLE device ${device.name} (${device.id}) '
              'with the Braille service or device name',
            );
            _scanSubscription?.cancel();
            _scanSubscription = null;
            _setScanning(false);
            _deviceId = device.id;

            connectToBrailleDevice();
          },
          onError: (error, stack) {
            _setScanning(false);
            CrashLog.error('BLE', 'scanning error: $error', stack);
          },
        );
  }

  // 2-3. Connect and discover the service with all three characteristics.
  void connectToBrailleDevice() {
    if (_deviceId == null || _disposed) return;

    debugPrint('connecting...');

    _reconnectTimer?.cancel();
    _connectionSubscription?.cancel();

    _connectionSubscription = _ble
        .connectToDevice(
          id: _deviceId!,
          servicesWithCharacteristicsToDiscover: {
            _serviceUuid: [_maskUuid, _controlUuid, _stateUuid],
          },
          connectionTimeout: const Duration(seconds: 10),
        )
        .listen(
          (update) {
            if (_disposed) return;
            CrashLog.log(
              'BLE',
              'Connection state: ${update.connectionState}'
                  '${update.failure != null ? ' (reason: ${update.failure})' : ''}',
            );

            switch (update.connectionState) {
              case DeviceConnectionState.connected:
                _onConnected();
              case DeviceConnectionState.disconnected:
                _onDisconnected();
              case DeviceConnectionState.connecting:
              case DeviceConnectionState.disconnecting:
                break;
            }
          },
          onError: (error, stack) {
            if (_disposed) return;
            CrashLog.error('BLE', 'Connection error: $error', stack);
            _onDisconnected();
          },
        );
  }

  Future<void> _onConnected() async {
    if (_disposed) return;
    _isConnected = true;
    _resetProtocolState();
    notifyListeners();

    // 4. Subscribe to Mask and State notifications.
    listenForBraille();
    _listenForState();

    // 5-6. Read the current State so the UI starts from the right status.
    await _readState();
  }

  void _onDisconnected() {
    if (_disposed) return;
    final wasConnected = _isConnected;

    _maskSubscription?.cancel();
    _maskSubscription = null;
    _stateSubscription?.cancel();
    _stateSubscription = null;

    _isConnected = false;
    _resetProtocolState();
    notifyListeners();

    if (wasConnected) {
      CrashLog.log('BLE', 'Connection lost, will reconnect');
    }
    _scheduleReconnect();
  }

  /// The ESP32 advertises again after a disconnection, so keep trying to
  /// connect. Notifications are set up again in [_onConnected].
  void _scheduleReconnect() {
    if (_disposed || _deviceId == null) return;

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(_reconnectDelay, () {
      if (!_disposed && !_isConnected) connectToBrailleDevice();
    });
  }

  void _resetProtocolState() {
    _answerTimer?.cancel();
    _answerTimer = null;
    _awaitingAnswer = false;
    _answered = false;
    _readiness = DeviceReadiness.unknown;
  }

  QualifiedCharacteristic _characteristic(Uuid id) {
    return QualifiedCharacteristic(
      serviceId: _serviceUuid,
      characteristicId: id,
      deviceId: _deviceId!,
    );
  }

  /// Mask notifications: one byte with the raised dots.
  void listenForBraille() {
    if (_deviceId == null) return;

    _maskSubscription?.cancel();
    _maskSubscription = _ble
        .subscribeToCharacteristic(_characteristic(_maskUuid))
        .listen(
          (data) {
            if (data.length != 1) {
              CrashLog.log('BLE', 'Ignored mask of ${data.length} bytes');
              return;
            }
            _onMask(data[0] & 0x3F);
          },
          onError: (error, stack) {
            CrashLog.error('BLE', 'Mask subscription error: $error', stack);
          },
        );
  }

  void _onMask(int mask) {
    if (_disposed || !_isConnected) return;
    CrashLog.log('BLE', 'Received mask: $mask');

    // Never process a second submission before the device is ready again.
    if (answerPending) {
      CrashLog.log('BLE', 'Ignored mask $mask: previous answer still pending');
      return;
    }

    _awaitingAnswer = true;
    notifyListeners();

    _answerTimer?.cancel();
    _answerTimer = Timer(_answerTimeout, () {
      if (!_disposed && _awaitingAnswer) {
        CrashLog.log('BLE', 'No screen answered mask $mask, sending incorrect');
        sendBrailleResult(false);
      }
    });

    if (!_pressController.isClosed) _pressController.add(mask);
  }

  /// State notifications: READY or RESET REQUIRED.
  void _listenForState() {
    if (_deviceId == null) return;

    _stateSubscription?.cancel();
    _stateSubscription = _ble
        .subscribeToCharacteristic(_characteristic(_stateUuid))
        .listen(
          _onState,
          onError: (error, stack) {
            CrashLog.error('BLE', 'State subscription error: $error', stack);
          },
        );
  }

  Future<void> _readState() async {
    if (_deviceId == null || !_isConnected) return;

    try {
      final data = await _ble.readCharacteristic(_characteristic(_stateUuid));
      if (_disposed || !_isConnected) return;
      _onState(data);
    } catch (error, stack) {
      if (_disposed) return;
      CrashLog.error('BLE', 'Could not read state: $error', stack);
    }
  }

  void _onState(List<int> data) {
    if (_disposed || !_isConnected || data.length != 1) return;

    final value = data[0];
    final previous = _readiness;
    final wasPending = answerPending;

    final DeviceReadiness next;
    switch (value) {
      case _stateReady:
        next = DeviceReadiness.ready;
      case _stateResetRequired:
        next = DeviceReadiness.resetRequired;
      default:
        CrashLog.log('BLE', 'Unknown state byte: $value');
        return;
    }

    // Only a READY after our answer finishes the previous submission.
    // A stale READY while an answer is still being worked out does not.
    if (next == DeviceReadiness.ready) _answered = false;

    // The initial read and a notification can deliver the same byte twice;
    // only rebuild listeners when something actually changed.
    final changed = next != previous || wasPending != answerPending;
    if (!changed) return;

    CrashLog.log('BLE', 'Device state: $value');
    _readiness = next;

    // READY -> RESET REQUIRED with nothing submitted: Reset was pressed.
    if (previous == DeviceReadiness.ready &&
        next == DeviceReadiness.resetRequired &&
        !wasPending &&
        !_backspaceController.isClosed) {
      CrashLog.log('BLE', 'Reset pressed while ready: backspace');
      _backspaceController.add(null);
    }

    notifyListeners();
  }

  /// Writes the verdict for the last submitted mask: `0x01` or `0x02`.
  ///
  /// Only the first answer to a submission is sent; later calls are ignored.
  Future<void> sendBrailleResult(bool isCorrect) async {
    final deviceId = _deviceId;
    if (deviceId == null || !_isConnected) return;

    if (!_awaitingAnswer) {
      CrashLog.log('BLE', 'No submission waiting for an answer, not sending');
      return;
    }

    _answerTimer?.cancel();
    _answerTimer = null;
    _awaitingAnswer = false;
    _answered = true;
    notifyListeners();

    final command = isCorrect ? _controlCorrect : _controlIncorrect;

    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        await _ble.writeCharacteristicWithResponse(
          _characteristic(_controlUuid),
          value: [command],
        );
        if (_disposed) return;

        CrashLog.log('BLE', 'Sent result: $isCorrect ($command)');
        return;
      } catch (error, stack) {
        if (_disposed || !_isConnected) return;
        CrashLog.error(
          'BLE',
          'Failed to send result (attempt $attempt): $error',
          stack,
        );
      }
    }

    // The device never got the answer; let the user submit again rather than
    // blocking forever.
    _answered = false;
    notifyListeners();
  }

  void _setScanning(bool value) {
    if (_disposed || _isScanning == value) return;
    _isScanning = value;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _answerTimer?.cancel();
    _reconnectTimer?.cancel();
    _statusSub?.cancel();
    _scanSubscription?.cancel();
    _connectionSubscription?.cancel();
    _maskSubscription?.cancel();
    _stateSubscription?.cancel();
    _pressController.close();
    _backspaceController.close();
    super.dispose();
  }
}
