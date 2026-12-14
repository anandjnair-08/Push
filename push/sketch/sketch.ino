#include <Arduino_RouterBridge.h>

// ---- Motor driver pins (EDIT to match your wiring) ----
const int ENA = 5;   // left motor PWM
const int IN1 = 7;
const int IN2 = 8;
const int ENB = 6;   // right motor PWM
const int IN3 = 9;
const int IN4 = 10;

const unsigned long WATCHDOG_MS = 400;
unsigned long lastCmd = 0;

void setMotor(int en, int inA, int inB, int speed) {
  speed = constrain(speed, -255, 255);
  if (speed > 0) {
    digitalWrite(inA, HIGH);
    digitalWrite(inB, LOW);
  } else if (speed < 0) {
    digitalWrite(inA, LOW);
    digitalWrite(inB, HIGH);
  } else {
    digitalWrite(inA, LOW);
    digitalWrite(inB, LOW);
  }
  analogWrite(en, abs(speed));
}

void stopMotors() {
  setMotor(ENA, IN1, IN2, 0);
  setMotor(ENB, IN3, IN4, 0);
}

// Called from Python: Bridge.call("drive", left, right)
// left/right range: -255..255
void drive(int left, int right) {
  setMotor(ENA, IN1, IN2, left);
  setMotor(ENB, IN3, IN4, right);
  lastCmd = millis();
}

void setup() {
  pinMode(ENA, OUTPUT); pinMode(IN1, OUTPUT); pinMode(IN2, OUTPUT);
  pinMode(ENB, OUTPUT); pinMode(IN3, OUTPUT); pinMode(IN4, OUTPUT);
  stopMotors();

  Bridge.begin();
  Bridge.provide("drive", drive);
  lastCmd = millis();
}

void loop() {
  // Safety: stop if Python stops sending commands
  if (millis() - lastCmd > WATCHDOG_MS) {
    stopMotors();
  }
  delay(10);
}