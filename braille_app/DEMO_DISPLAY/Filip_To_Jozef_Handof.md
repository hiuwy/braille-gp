# Braille Learner — BLE Communication Handoff

**For:** Jozef — Flutter Application Development  
**Component:** ESP32 Braille Device  
**Communication technology:** Bluetooth Low Energy (BLE)  
**Protocol:** GATT (Generic Attribute Profile)

## 1. Overview

The ESP32 acts as a **BLE Peripheral and GATT Server**, while the Flutter application acts as the **BLE Central and GATT Client**.

The device reads six physical Braille dots and sends their current combination to Flutter when Submit is activated.

Flutter is responsible for evaluating the submitted answer and sending the result back to the ESP32.

The ESP32 also communicates its current readiness status so Flutter knows when the user can proceed to another question.

## 2. BLE Configuration

**Advertised device name:** `BrailleLearner`

**Service UUID:**
```text
4fafc201-1fb5-459e-8fcc-c5c9c331914b
```

The service contains three custom characteristics:

| Characteristic | UUID | Properties |
|---|---|---|
| Mask | `beb5483e-36e1-4688-b7f5-ea07361b26a8` | Notify |
| Control | `a0c14c2b-ce60-4e5e-9a25-946aa608cb37` | Write |
| State | `22af8bd0-a53c-4bcc-a108-02e73d8b8bd5` | Read + Notify |

All data is transferred using single-byte binary values.

## 3. Mask Characteristic — ESP32 to Flutter

**Property:** Notify

The ESP32 sends a one-byte unsigned integer (`uint8_t`) representing the six physical Braille dots.

Each bit corresponds to a dot:

| Braille dot | Bit | Decimal value |
|---|---|---|
| Dot 1 | 0 | 1 |
| Dot 2 | 1 | 2 |
| Dot 3 | 2 | 4 |
| Dot 4 | 3 | 8 |
| Dot 5 | 4 | 16 |
| Dot 6 | 5 | 32 |

For example, the Braille letter C uses dots 1 and 4.

Its mask is `0x09` (decimal 9).

The ESP32 sends the raw byte `0x09` when the user activates Submit.

**Flutter responsibilities:**

- Subscribe to the Mask characteristic.
- Receive and decode the one-byte mask.
- Compare the mask against the expected Braille answer.
- Determine whether the answer is correct or incorrect.

The ESP32 does not evaluate whether the submitted pattern matches the current quiz question. This is handled by Flutter.

## 4. Control Characteristic — Flutter to ESP32

**Property:** Write

After evaluating a submitted Braille pattern, Flutter sends a one-byte response.

| Byte | Meaning |
|---|---|
| `0x01` | Correct answer |
| `0x02` | Incorrect answer |

**Important:** These are binary bytes, not ASCII characters.

For example, Flutter must send `0x01`, not the UTF-8/ASCII character `"1"` (`0x31`).

When a valid response arrives, the ESP32 enters its `WAITING_DOTS_DOWN` state.

This means the user must lower all six physical Braille dots before making another submission.

The device does not accept additional submissions while waiting for Flutter's response.

## 5. State Characteristic — ESP32 to Flutter

**Properties:** Read + Notify

The State characteristic provides information about whether the physical Braille device is ready for another submission.

| Byte | Meaning | Flutter behavior |
|---|---|---|
| `0x03` | READY | Device is ready for another submission |
| `0x04` | RESET REQUIRED | Tell the user to lower all six physical dots |

The ESP32 updates the State characteristic when transitioning into either of these states.

Flutter can receive these changes through notifications.

The Read property also allows Flutter to retrieve the stored status when establishing a connection.

### Important limitation

The internal ESP32 firmware has three states:

- `READY`
- `WAITING_ANSWER`
- `WAITING_DOTS_DOWN`

However, only two status values are exposed through the State characteristic.

While the ESP32 is in `WAITING_ANSWER`, the stored characteristic value may still be `0x03` from the previous READY state.

Therefore, Flutter should also maintain its own **answer-pending state** after receiving a Mask notification. It should not allow another quiz submission merely because the last State value is `0x03`.

No additional status byte is currently planned.

## 6. Connection Procedure

Flutter should follow this sequence:

1. Scan for the `BrailleLearner` peripheral.
2. Connect to the ESP32.
3. Discover the custom BLE service and its three characteristics.
4. Subscribe to notifications on both the Mask and State characteristics.
5. Read the current value of the State characteristic.
6. Update the application interface based on that value.
7. Begin accepting Braille submissions.

The ESP32 advertises again after a disconnection. Flutter is responsible for detecting the lost connection, reconnecting, rediscovering the characteristics if necessary, and enabling notifications again.

## 7. Expected Communication Sequence

**Example: User enters Braille C when Flutter expects Braille A.**

| Step | ESP32 | Flutter |
|---|---|---|
| 1 | Device is READY | Displays question A |
| 2 | User raises dots 1 and 4 | Waits for submission |
| 3 | Submit activated; sends Mask `0x09` | Receives `0x09` |
| 4 | Waits for response | Determines that answer is incorrect |
| 5 | Receives Control `0x02` | Writes `0x02` |
| 6 | Enters `WAITING_DOTS_DOWN`; sends State `0x04` | Instructs user to lower all dots |
| 7 | User lowers all six dots | Waits for READY |
| 8 | Enters READY; sends State `0x03` | Can proceed to the next question |

**Recommended behavior:** Do not advance to the next exercise until the ESP32 reports READY and there is no pending answer.

## 8. Flutter Implementation Checklist

- [x] Scan for and connect to `BrailleLearner`.
- [x] Discover the custom service.
- [x] Subscribe to Mask notifications.
- [x] Subscribe to State notifications.
- [x] Read the State characteristic after connection.
- [x] Decode incoming Mask values as one-byte integers.
- [x] Compare received masks with the expected quiz answers.
- [x] Write `0x01` for correct or `0x02` for incorrect.
- [x] Handle `0x04` by requesting that the user lower all dots.
- [x] Handle `0x03` by allowing the next exercise when appropriate.
- [x] Prevent duplicate answer processing while waiting for the ESP32 to become ready.
- [x] Handle Bluetooth disconnection and reconnection.
- [x] Restore notification subscriptions after reconnecting.

## 9. Current Implementation Status

The ESP32 firmware includes all three GATT characteristics, physical Braille input processing, command reception, device-state transitions, and automatic re-advertising after disconnection.

The earlier two-characteristic BLE prototype was successfully tested with nRF Connect.

**The complete three-characteristic protocol, including the new State Read and Notify functionality, still requires final hardware testing.**

Flutter integration and end-to-end testing are also pending.

The UUIDs and one-byte values documented above should be treated as the current communication contract between the ESP32 firmware and Flutter application.

### Flutter side (implemented in `lib/core/bluetooth.dart`)

- Connects to `BrailleLearner`, discovers all three characteristics, subscribes to Mask and State, then reads State once.
- Keeps its own answer-pending state: a Mask is only accepted when the last State was READY *and* the previous answer has been followed by a new READY. Duplicate Masks are ignored and logged.
- Writes `0x01` / `0x02` once per submission (one retry on a write error). If no exercise screen answers within 4 seconds (for example no game is open), `0x02` is sent so the device does not stay stuck in `WAITING_ANSWER`.
- On `0x04` the Learn and Alphabet screens show "Lower all six dots on the device to continue" and the spoken feedback says "Lower all dots".
- On disconnection the app clears the protocol state and reconnects every 2 seconds; notifications and the State read are set up again on each connection.
- End-to-end testing with the real hardware is still pending.
