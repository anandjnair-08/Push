import json
import math
import socket
import time
from arduino.app_utils import *
from arduino.app_bricks.video_objectdetection import VideoObjectDetection

# ================== CONFIG ==================
PC_IP = "192.168.18.30"   # <-- your PC running Processing
PC_PORT = 5005

BOUNDARY = (90, 72, 410, 275)   # x_min, y_min, x_max, y_max (detection pixel space)
EXIT_MARGIN = 5

ALIGN_TOL_DEG = 15
TURN_PWM = 200
FWD_PWM = 200
STEER_GAIN = 1.2
MAX_PWM = 255

TURN_SIGN = 1
SMOOTH = 0.5
DEBUG = False            # printing every frame slows things down; use Processing instead
# ============================================

_smooth_heading = None
_last_cmd = (0, 0)
_sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def get_det(detections, label):
    """Return {'c': (cx, cy), 'box': [x1, y1, x2, y2, conf]} or None."""
    d = detections.get(label)
    if d is None:
        return None
    if isinstance(d, list):
        if not d:
            return None
        d = max(d, key=lambda x: x.get("confidence", 0))
    box = d.get("bounding_box_xyxy")
    if not box:
        return None
    x1, y1, x2, y2 = box
    conf = d.get("confidence", 0)
    return {
        "c": ((x1 + x2) / 2.0, (y1 + y2) / 2.0),
        "box": [round(x1, 1), round(y1, 1), round(x2, 1), round(y2, 1), round(conf, 2)],
    }


def inside_boundary(p, margin=0):
    x, y = p
    x0, y0, x1, y1 = BOUNDARY
    return (x0 - margin) <= x <= (x1 + margin) and (y0 - margin) <= y <= (y1 + margin)


def send(left, right):
    global _last_cmd
    _last_cmd = (int(left), int(right))
    try:
        Bridge.call("drive", int(left), int(right))
    except Exception as e:
        print("Bridge error:", e)


def stop():
    send(0, 0)


def report(r, n, i, state, err=None):
    """Send one telemetry packet to Processing."""
    pkt = {
        "t": round(time.time(), 3),
        "rover": r["box"] if r else None,
        "nose": n["box"] if n else None,
        "intruder": i["box"] if i else None,
        "boundary": list(BOUNDARY),
        "state": state,
        "err": None if err is None else round(err, 1),
        "cmd": list(_last_cmd),
    }
    try:
        _sock.sendto(json.dumps(pkt).encode("utf-8"), (PC_IP, PC_PORT))
    except Exception:
        pass


def on_detections(detections: dict):
    global _smooth_heading

    if DEBUG:
        print(detections)

    r = get_det(detections, "rover")
    n = get_det(detections, "nose")
    i = get_det(detections, "intruder")

    if r is None or n is None or i is None:
        stop()
        missing = [name for name, v in (("rover", r), ("nose", n), ("intruder", i)) if v is None]
        report(r, n, i, "MISSING " + ",".join(missing))
        return

    rover, nose, intruder = r["c"], n["c"], i["c"]

    if not inside_boundary(intruder, margin=-EXIT_MARGIN):
        stop()
        report(r, n, i, "DONE (intruder out)")
        return

    if not inside_boundary(rover, margin=15):
        stop()
        report(r, n, i, "ROVER NEAR EDGE")
        return

    hx, hy = nose[0] - rover[0], nose[1] - rover[1]
    tx, ty = intruder[0] - rover[0], intruder[1] - rover[1]
    if math.hypot(hx, hy) < 1 or math.hypot(tx, ty) < 1:
        stop()
        report(r, n, i, "DEGENERATE (points overlap)")
        return

    heading = math.atan2(hy, hx)
    if _smooth_heading is not None:
        sx = SMOOTH * math.cos(heading) + (1 - SMOOTH) * math.cos(_smooth_heading)
        sy = SMOOTH * math.sin(heading) + (1 - SMOOTH) * math.sin(_smooth_heading)
        heading = math.atan2(sy, sx)
    _smooth_heading = heading

    target = math.atan2(ty, tx)
    err = math.degrees((target - heading + math.pi) % (2 * math.pi) - math.pi)
    err *= TURN_SIGN

    if abs(err) > ALIGN_TOL_DEG:
        if err > 0:
            send(TURN_PWM, -TURN_PWM)
        else:
            send(-TURN_PWM, TURN_PWM)
        state = "TURNING"
    else:
        corr = STEER_GAIN * err
        send(clamp(FWD_PWM + corr, 0, MAX_PWM), clamp(FWD_PWM - corr, 0, MAX_PWM))
        state = "DRIVING"

    report(r, n, i, state, err)


detector = VideoObjectDetection(confidence=0.4, debounce_sec=0.0)
detector.on_detect_all(on_detections)

App.run()