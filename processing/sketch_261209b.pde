import java.net.*;
import java.util.concurrent.ConcurrentLinkedQueue;

// ================= CONFIG =================
final int   PORT     = 5005;
final int   FRAME_W  = 480;    // detection coordinate space (see note below)
final int   FRAME_H  = 411;
final float SCALE    = 1.8;    // display zoom
final int   MAX_PATH = 4000;
final int   STALE_MS = 600;    // no packet for this long = data is stale
final int   HIST_N   = 200;    // detection-history strip length (packets)
final int   HUD_H    = 130;
// ==========================================

DatagramSocket sock;
ConcurrentLinkedQueue<String> inbox = new ConcurrentLinkedQueue<String>();
volatile boolean running = true;

float[] rover, nose, intruder;       // {x1, y1, x2, y2, conf} or null
float[] boundary = null;             // {x0, y0, x1, y1}
String state = "waiting for data...";
float err = Float.NaN;
int cmdL = 0, cmdR = 0;
int lastPacketMs = -100000;
long totalPackets = 0;

ArrayList<PVector> roverPath = new ArrayList<PVector>();
ArrayList<PVector> intruderPath = new ArrayList<PVector>();
ArrayList<Integer> stamps = new ArrayList<Integer>();

byte[][] hist = new byte[3][HIST_N];  // 0 = no data, 1 = detected, 2 = missing
int histPos = 0;
boolean showBoxes = true;

color C_ROVER    = color(60, 220, 90);
color C_NOSE     = color(255, 70, 110);
color C_INTRUDER = color(255, 215, 0);
color C_TARGET   = color(80, 200, 255);

void settings() {
  size(int(FRAME_W * SCALE), int(FRAME_H * SCALE) + HUD_H);
}

void setup() {
  textFont(createFont("Monospaced", 12));
  try {
    sock = new DatagramSocket(PORT);
    sock.setSoTimeout(500);
  } catch (Exception e) {
    println("Could not open UDP port " + PORT + ": " + e);
  }
  Thread rx = new Thread(new Runnable() {
    public void run() {
      byte[] buf = new byte[4096];
      while (running && sock != null) {
        try {
          DatagramPacket p = new DatagramPacket(buf, buf.length);
          sock.receive(p);
          inbox.add(new String(p.getData(), 0, p.getLength(), "UTF-8"));
        } catch (SocketTimeoutException e) {
          // just loop
        } catch (Exception e) {
          if (!running) break;
        }
      }
    }
  });
  rx.setDaemon(true);
  rx.start();
}

void draw() {
  String s;
  while ((s = inbox.poll()) != null) handlePacket(s);

  boolean stale = (millis() - lastPacketMs) > STALE_MS;
  background(18);

  drawArena();
  drawBoundary();
 // drawPath(intruderPath, C_INTRUDER, 1);
  //drawPath(roverPath, C_ROVER, 2);

  float a = stale ? 80 : 255;
  if (intruder != null) drawDet(intruder, C_INTRUDER, "intruder", a);
  if (rover != null)    drawDet(rover, C_ROVER, "rover", a);
  if (nose != null)     drawDet(nose, C_NOSE, "nose", a);

  drawVectors(a);
  drawHUD(stale);
}

// ---------- drawing ----------
void drawArena() {
  noStroke();
  fill(30);
  rect(0, 0, FRAME_W * SCALE, FRAME_H * SCALE);
  stroke(48);
  strokeWeight(1);
  fill(90);
  textAlign(LEFT, TOP);
  for (int x = 0; x <= FRAME_W; x += 50) {
    line(x * SCALE, 0, x * SCALE, FRAME_H * SCALE);
    text(x, x * SCALE + 2, 2);
  }
  for (int y = 0; y <= FRAME_H; y += 50) {
    line(0, y * SCALE, FRAME_W * SCALE, y * SCALE);
    text(y, 2, y * SCALE + 2);
  }
}

void drawBoundary() {
  if (boundary == null) return;
  noFill();
  stroke(255);
  strokeWeight(3);
  rect(boundary[0] * SCALE, boundary[1] * SCALE,
       (boundary[2] - boundary[0]) * SCALE, (boundary[3] - boundary[1]) * SCALE);
}

//void drawPath(ArrayList<PVector> p, color c, float w) {
//  strokeWeight(w);
//  noFill();
//  int n = p.size();
//  for (int i = 1; i < n; i++) {
 //   stroke(red(c), green(c), blue(c), map(i, 0, n, 40, 255));
  //  line(p.get(i - 1).x * SCALE, p.get(i - 1).y * SCALE, p.get(i).x * SCALE, p.get(i).y * SCALE);
 // }
//}

PVector ctr(float[] d) {
  return new PVector((d[0] + d[2]) / 2.0, (d[1] + d[3]) / 2.0);
}

void drawDet(float[] d, color c, String label, float alpha) {
  PVector p = ctr(d);
  if (showBoxes) {
    noFill();
    stroke(red(c), green(c), blue(c), alpha);
    strokeWeight(1.5);
    rect(d[0] * SCALE, d[1] * SCALE, (d[2] - d[0]) * SCALE, (d[3] - d[1]) * SCALE);
  }
  noStroke();
  fill(red(c), green(c), blue(c), alpha);
  ellipse(p.x * SCALE, p.y * SCALE, 10, 10);
  textAlign(LEFT, BOTTOM);
  text(label + " " + nf(d[4], 1, 2), d[0] * SCALE, d[1] * SCALE - 2);
}

void drawVectors(float alpha) {
  if (rover == null) return;
  PVector rc = ctr(rover);
  if (nose != null) {
    PVector nc = ctr(nose);
    stroke(255, alpha);
    strokeWeight(2);
    line(rc.x * SCALE, rc.y * SCALE, nc.x * SCALE, nc.y * SCALE);
    // extended heading ray
    stroke(255, alpha * 0.35);
    strokeWeight(1);
    line(nc.x * SCALE, nc.y * SCALE,
         (rc.x + (nc.x - rc.x) * 5) * SCALE, (rc.y + (nc.y - rc.y) * 5) * SCALE);
  }
  if (intruder != null) {
    PVector ic = ctr(intruder);
    stroke(red(C_TARGET), green(C_TARGET), blue(C_TARGET), alpha);
    strokeWeight(1);
    line(rc.x * SCALE, rc.y * SCALE, ic.x * SCALE, ic.y * SCALE);
  }
}

void drawHUD(boolean stale) {
  float y0 = FRAME_H * SCALE;
  noStroke();
  fill(0);
  rect(0, y0, width, HUD_H);

  // status text
  textAlign(LEFT, TOP);
  color sc = color(200);
  if (state.startsWith("MISSING")) sc = color(255, 150, 40);
  else if (state.startsWith("DONE")) sc = color(60, 220, 90);
  else if (state.startsWith("TURN") || state.startsWith("DRIV")) sc = C_TARGET;
  else if (state.startsWith("ROVER NEAR")) sc = color(255, 70, 70);
  fill(sc);
  textSize(16);
  text(state, 10, y0 + 8);
  textSize(12);
  fill(220);
  text("heading error : " + (Float.isNaN(err) ? "--" : nf(err, 1, 1) + " deg"), 10, y0 + 34);
  text("motor L / R   : " + cmdL + " / " + cmdR, 10, y0 + 50);
  text("packets/sec   : " + stamps.size() + "   total " + totalPackets, 10, y0 + 66);
  fill(stale ? color(255, 80, 80) : color(150));
  text(stale ? "NO DATA (stale)" : "live", 10, y0 + 82);
  fill(150);
  if (mouseX < FRAME_W * SCALE && mouseY < FRAME_H * SCALE) {
    text("mouse px: " + int(mouseX / SCALE) + ", " + int(mouseY / SCALE) + "  (click = print)", 10, y0 + 98);
  }
  text("keys: c clear paths | b toggle boxes | s save png", 10, y0 + 114);

  // presence history strip
  String[] names = {"rover", "nose", "intr"};
  color[] cols = {C_ROVER, C_NOSE, C_INTRUDER};
  float x0 = width - HIST_N * 2 - 10;
  for (int k = 0; k < 3; k++) {
    float yy = y0 + 20 + k * 26;
    fill(cols[k]);
    text(names[k], x0 - 48, yy);
    for (int i = 0; i < HIST_N; i++) {
      byte v = hist[k][(histPos + i) % HIST_N];
      if (v == 1) fill(60, 200, 90);
      else if (v == 2) fill(220, 60, 60);
      else fill(40);
      rect(x0 + i * 2, yy, 2, 16);
    }
  }
  fill(150);
  text("detection history (red = missing)", x0, y0 + 8);
}

// ---------- data ----------
float[] readDet(JSONObject j, String key) {
  if (j.isNull(key)) return null;
  JSONArray a = j.getJSONArray(key);
  return new float[] {a.getFloat(0), a.getFloat(1), a.getFloat(2), a.getFloat(3), a.getFloat(4)};
}

void handlePacket(String s) {
  JSONObject j = null;
  try { j = parseJSONObject(s); } catch (Exception e) {}
  if (j == null) return;

  rover = readDet(j, "rover");
  nose = readDet(j, "nose");
  intruder = readDet(j, "intruder");

  if (!j.isNull("boundary")) {
    JSONArray b = j.getJSONArray("boundary");
    boundary = new float[] {b.getFloat(0), b.getFloat(1), b.getFloat(2), b.getFloat(3)};
  }
  state = j.isNull("state") ? "" : j.getString("state");
  err = j.isNull("err") ? Float.NaN : j.getFloat("err");
  if (!j.isNull("cmd")) {
    JSONArray c = j.getJSONArray("cmd");
    cmdL = c.getInt(0);
    cmdR = c.getInt(1);
  }

  addPoint(roverPath, rover);
  addPoint(intruderPath, intruder);

  float[][] dets = {rover, nose, intruder};
  for (int k = 0; k < 3; k++) hist[k][histPos % HIST_N] = (byte)(dets[k] != null ? 1 : 2);
  histPos++;

  int now = millis();
  lastPacketMs = now;
  totalPackets++;
  stamps.add(now);
  while (stamps.size() > 0 && now - stamps.get(0) > 1000) stamps.remove(0);
}

void addPoint(ArrayList<PVector> path, float[] d) {
  if (d == null) return;
  PVector p = ctr(d);
  if (path.isEmpty() || PVector.dist(p, path.get(path.size() - 1)) > 2) {
    path.add(p);
    if (path.size() > MAX_PATH) path.remove(0);
  }
}

// ---------- input ----------
void keyPressed() {
  if (key == 'c') { roverPath.clear(); intruderPath.clear(); }
  if (key == 'b') showBoxes = !showBoxes;
  if (key == 's') saveFrame("rover-####.png");
}

void mousePressed() {
  if (mouseX < FRAME_W * SCALE && mouseY < FRAME_H * SCALE) {
    println("frame px: " + int(mouseX / SCALE) + ", " + int(mouseY / SCALE));
  }
}
