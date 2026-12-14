# Project Report: Push

## Project title

Push: Vision Guided Boundary Clearing Rover using Arduino Uno Q

## Introduction

Push is a small autonomous rover that clears foreign objects out of a marked boundary. A top down webcam watches the area and a custom object detection model finds the intruder and the rover. The Arduino Uno Q then steers the rover towards the intruder and pushes it out. A Processing sketch on a PC shows us what the rover is seeing and doing in real time.

## Problem statement

Some areas need to be kept clear of stray objects, and doing this by hand means someone has to keep watching. A camera alone can only tell us that something is there, it cannot remove it. We wanted a system that can both detect the object and physically move it out of the area.

## Objectives

- Build a rover that can find and push a foreign object out of a boundary on its own.
- Train a custom model to detect the intruder, the rover and the nose of the rover.
- Use the dual processing architecture of the Uno Q, with vision on the Linux side and motor control on the STM32.
- Visualise the detections, heading and target path on a PC.

## Components used

### Hardware components

- Microcontroller board: Arduino Uno Q (Linux processor with an STM32 microcontroller)
- Vision: top down facing USB webcam
- Locomotion: chassis kit with 2 geared DC motors and a motor driver
- Power: battery
- Casing: white outer cover with yellow and purple markings and a black triangle at the nose

### Software and tools

- Arduino Labs, with the Video Object Detection brick
- Edge Impulse for training the model
- Python for detection handling and control, and an Arduino sketch using Arduino\_RouterBridge.h for the motors
- Processing for the live visualisation

## Working principle

The webcam looks down at the boundary and the model returns a box for each of the intruder, rover and nose. The line from the rover to the nose gives the heading, and the line from the rover to the intruder gives the target direction. The rover turns until the angle between them is small enough and then drives forward, correcting itself on the way. This is repeated for every frame until the intruder is out.

## Methodology and implementation

### The physical rover unit

- Drive: two motors are controlled separately, so the rover can turn on the spot.
- Pins: ENA D5, IN1 D7, IN2 D8 for the left motor and ENB D6, IN3 D9, IN4 D10 for the right motor.
- Casing: it hides the wiring and boards and gives the model clear features to detect.

### The monitoring interface

- Data: the Python code sends a JSON packet over UDP (port 5005) with the boxes, boundary, state, heading error and motor commands.
- Display: the Processing sketch draws the boundary, detected objects, rover orientation and target path.

## Algorithm

1. Detect: pick the most confident detection of each label, with a minimum confidence of 0.4.
2. Check: stop if anything is missing, if the intruder has crossed the exit limit or if the rover has gone too far past the boundary.
3. Calculate: find the heading, smooth it between frames and compare it with the direction of the intruder.
4. Turn: if the error is more than 15°, turn on the spot at PWM 200.
5. Drive: otherwise drive forward at PWM 200 with a small steering correction.
6. Repeat: go back to step 1 for the next frame.

## Features

### Rover features

- Closed loop control: the heading is corrected using the camera on every frame.
- Safety stop: the motors stop if no command arrives for 400 ms.
- Edge protection: the rover stops if it goes more than 15 pixels past the boundary.

### Monitoring features

- Live view of the detections and the target path.
- Current state of the rover, such as turning, driving, missing detection or done.

## Applications

These are possible uses of the same idea on a larger scale.

- Keeping work areas or restricted zones clear of stray objects.
- Clearing small debris from a fixed floor area.
- Teaching computer vision and robotics.

## Advantages

- No sensors are needed on the rover, as the camera does all the sensing.
- The model runs on the Uno Q itself, so detection does not depend on the PC.
- The live view makes debugging much easier.

## Limitations

- Depends heavily on good and even lighting.
- Works only within the view of the camera.
- The boundary is fixed in the code.
- The rover cannot reverse back in on its own once it stops at the edge.
- The rover can stop slightly before the intruder is fully out.

## Future scope

- Detecting the boundary automatically.
- Adding a recovery move for when the rover goes past the edge.
- Handling more than one intruder, one after the other.
- Training on a larger dataset under different lighting.

## Conclusion

Push brings together a custom ML model and the dual processing architecture of the Uno Q in one working rover. We faced false positives, jammed motors and poor lighting along the way, and fixing these taught us that the physical setup matters as much as the model. In the end the rover was able to find the intruder, turn towards it and push it out of the boundary.
