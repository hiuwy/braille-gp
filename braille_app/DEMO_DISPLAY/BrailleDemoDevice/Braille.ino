#include <Arduino.h>

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

#include <atomic>

const int DOT_1_PIN = 13;
const int DOT_2_PIN = 14;
const int DOT_3_PIN = 27;
const int DOT_4_PIN = 26;
const int DOT_5_PIN = 33;
const int DOT_6_PIN = 32;

const int RESET_PIN = 18;
const int SUBMIT_PIN = 19;

#define SERVICE_UUID "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define MASK_CHARACTERISTIC_UUID "beb5483e-36e1-4688-b7f5-ea07361b26a8"
#define CONTROL_CHARACTERISTIC_UUID "a0c14c2b-ce60-4e5e-9a25-946aa608cb37"
#define STATE_CHARACTERISTIC_UUID "22af8bd0-a53c-4bcc-a108-02e73d8b8bd5"

BLECharacteristic* maskCharacteristic = nullptr;
BLECharacteristic* controlCharacteristic = nullptr;
BLECharacteristic* stateCharacteristic = nullptr;

std::atomic<bool> deviceConnected{false};
std::atomic<uint8_t> receivedCommand{0x00};

std::atomic<bool> disconnectRequested{false};
std::atomic<bool> advertisingRestartRequested{false};
std::atomic<bool> connectedEvent{false};

unsigned long lastAdvertisingCheck = 0;
const unsigned long ADVERTISING_CHECK_INTERVAL = 10000;

const int NUM_DOTS = 6;

const int dotPins[NUM_DOTS] = {
    DOT_1_PIN, DOT_2_PIN, DOT_3_PIN, DOT_4_PIN, DOT_5_PIN, DOT_6_PIN};

const int DOT_ACTIVE = HIGH;
const int BUTTON_PRESSED = LOW;

const unsigned long DEBOUNCE_MS = 30;

const uint8_t ANSWER_CORRECT = 0x01;
const uint8_t ANSWER_INCORRECT = 0x02;
const uint8_t READY_STATE_MSG = 0x03;
const uint8_t RESET_STATE_MSG = 0x04;

struct DebouncedPin {
  int pin;
  int stableState;
  int lastRaw;
  unsigned long lastChangeMs;
};

DebouncedPin dots[NUM_DOTS];
DebouncedPin submitButton;
DebouncedPin resetButton;

void initPin(DebouncedPin& p, int pin) {
  pinMode(pin, INPUT_PULLUP);

  p.pin = pin;
  p.stableState = digitalRead(pin);
  p.lastRaw = p.stableState;
  p.lastChangeMs = 0;
}

bool updatePin(DebouncedPin& p, unsigned long now) {
  int raw = digitalRead(p.pin);

  if (raw != p.lastRaw) {
    p.lastRaw = raw;
    p.lastChangeMs = now;
  }

  if (raw != p.stableState && (now - p.lastChangeMs) >= DEBOUNCE_MS) {
    p.stableState = raw;
    return true;
  }

  return false;
}

enum DeviceState {
  READY,
  WAITING_ANSWER,
  WAITING_DOTS_DOWN,
};

DeviceState state = READY;
DeviceState previousState = READY;

uint8_t readMask() {
  uint8_t mask = 0;

  for (int i = 0; i < NUM_DOTS; i++) {
    if (dots[i].stableState == DOT_ACTIVE) {
      mask |= (1 << i);
    }
  }

  return mask;
}

void printDots(uint8_t mask) {
  Serial.print("dots up: ");

  bool any = false;

  for (int i = 0; i < NUM_DOTS; i++) {
    if (mask & (1 << i)) {
      Serial.print(i + 1);
      Serial.print(' ');
      any = true;
    }
  }

  if (!any) {
    Serial.print("none ");
  }
}

class BrailleServiceCallbacks : public BLEServerCallbacks {
 public:
  void onConnect(BLEServer* pServer) override {
    deviceConnected.store(true);
    connectedEvent.store(true);
  }

  void onDisconnect(BLEServer* pServer) override {
    deviceConnected.store(false);

    disconnectRequested.store(true);
    advertisingRestartRequested.store(true);
  }
};

class BrailleCharacteristicCallbacks : public BLECharacteristicCallbacks {
 public:
  void onWrite(BLECharacteristic* pCharacteristic) override {
    String value = pCharacteristic->getValue();

    if (value.length() == 1) {
      uint8_t command = static_cast<uint8_t>(value[0]);

      if (command == ANSWER_CORRECT) {
        receivedCommand.store(ANSWER_CORRECT);
      } else if (command == ANSWER_INCORRECT) {
        receivedCommand.store(ANSWER_INCORRECT);
      }
    }
  }
};

void setup() {
  Serial.begin(115200);

  BLEDevice::init("BrailleLearner");
  BLEServer* pServer = BLEDevice::createServer();
  BLEService* pService = pServer->createService(SERVICE_UUID);
  maskCharacteristic = pService->createCharacteristic(
      MASK_CHARACTERISTIC_UUID, BLECharacteristic::PROPERTY_NOTIFY);
  maskCharacteristic->addDescriptor(new BLE2902());
  controlCharacteristic = pService->createCharacteristic(
      CONTROL_CHARACTERISTIC_UUID, BLECharacteristic::PROPERTY_WRITE);
  controlCharacteristic->setCallbacks(new BrailleCharacteristicCallbacks());
  stateCharacteristic = pService->createCharacteristic(
      STATE_CHARACTERISTIC_UUID,
      BLECharacteristic::PROPERTY_NOTIFY | BLECharacteristic::PROPERTY_READ);
  stateCharacteristic->addDescriptor(new BLE2902());
  pServer->setCallbacks(new BrailleServiceCallbacks());
  pService->start();

  // BLE advertising
  BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();

  pAdvertising->addServiceUUID(SERVICE_UUID);
  pAdvertising->setScanResponse(true);
  pAdvertising->setMinPreferred(0x06);
  pAdvertising->setMaxPreferred(0x12);

  BLEDevice::startAdvertising();

  lastAdvertisingCheck = millis();

  Serial.println("BLE advertising started!");

  for (int i = 0; i < NUM_DOTS; i++) {
    initPin(dots[i], dotPins[i]);
  }

  initPin(submitButton, SUBMIT_PIN);
  initPin(resetButton, RESET_PIN);

  Serial.println("Step 2: braille letter test");

  if (readMask() != 0) {
    state = WAITING_DOTS_DOWN;

    Serial.println("Some dots are up. Push all dots down to start.");
  } else {
    Serial.println("READY: raise dots for a letter, then press V.");
  }

  if (state == READY) {
    stateCharacteristic->setValue(&READY_STATE_MSG, 1);
  } else if (state == WAITING_DOTS_DOWN) {
    stateCharacteristic->setValue(&RESET_STATE_MSG, 1);
  }
}

void loop() {
  unsigned long now = millis();

  if (connectedEvent.exchange(false)) {
    Serial.println("BLE Connected!");
  }

  if (disconnectRequested.exchange(false)) {
    Serial.println("BLE disconnected!");

    receivedCommand.store(0x00);

    if (state == WAITING_ANSWER) {
      state = WAITING_DOTS_DOWN;
    }
  }

  if (advertisingRestartRequested.exchange(false)) {
    if (!deviceConnected.load()) {
      BLEDevice::startAdvertising();

      lastAdvertisingCheck = now;

      Serial.println("BLE advertising restarted after disconnect!");
    }
  }

  if (!deviceConnected.load()) {
    if (now - lastAdvertisingCheck >= ADVERTISING_CHECK_INTERVAL) {
      lastAdvertisingCheck = now;

      BLEDevice::startAdvertising();

      Serial.println("BLE watchdog: advertising restart requested");
    }
  }

  for (int i = 0; i < NUM_DOTS; i++) {
    if (updatePin(dots[i], now)) {
      Serial.print("Dot ");
      Serial.print(i + 1);

      Serial.println(dots[i].stableState == DOT_ACTIVE ? " UP (active)"
                                                       : " DOWN (default)");
    }
  }

  // Only the press edge counts. updatePin() also reports the release, which
  // would otherwise fire a second Reset (a second Backspace in the app).
  bool submitPressed = updatePin(submitButton, now) &&
                       submitButton.stableState == BUTTON_PRESSED;
  bool resetPressed = updatePin(resetButton, now) &&
                      resetButton.stableState == BUTTON_PRESSED;

  switch (state) {
    case READY: {
      if (resetPressed) {
        Serial.println("RESET: letter cancelled (nothing sent). "
                       "Push all dots down to continue.");

        state = WAITING_DOTS_DOWN;
        break;
      }

      if (submitPressed) {
        Serial.println("SubmitPressed");

        uint8_t mask = readMask();

        if (deviceConnected.load()) {
          receivedCommand.store(0x00);

          maskCharacteristic->setValue(&mask, 1);
          maskCharacteristic->notify();

          state = WAITING_ANSWER;
        } else {
          Serial.println("BLE not connected!");
        }
      }

      break;
    }

    case WAITING_ANSWER: {
      uint8_t command = receivedCommand.exchange(0x00);

      if (command == ANSWER_CORRECT) {
        Serial.println("Correct!");
      } else if (command == ANSWER_INCORRECT) {
        Serial.println("Incorrect!");
      }

      if (command == ANSWER_CORRECT || command == ANSWER_INCORRECT) {
        state = WAITING_DOTS_DOWN;
      }

      break;
    }

    case WAITING_DOTS_DOWN: {
      if (submitPressed || resetPressed) {
        Serial.println("Ignored: push all dots down first.");
      }

      if (readMask() == 0) {
        Serial.println("All dots down. READY for the next letter.");

        state = READY;
      }

      break;
    }
  }

  if (previousState != state) {
    if (state == WAITING_DOTS_DOWN) {
      stateCharacteristic->setValue(&RESET_STATE_MSG, 1);

      if (deviceConnected.load()) {
        stateCharacteristic->notify();
      }
    } else if (state == READY) {
      stateCharacteristic->setValue(&READY_STATE_MSG, 1);

      if (deviceConnected.load()) {
        stateCharacteristic->notify();
      }
    }

    previousState = state;
  }
}
