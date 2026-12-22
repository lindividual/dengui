package org.dengui.gesturetest;
import android.app.Instrumentation;
import android.os.*;
import android.view.*;
import android.content.Intent;

// Portrait 1080 x 2400 emulator. Only send touches to the instrumented demo.
public class Probe extends Instrumentation {
  public void onCreate(Bundle args) { super.onCreate(args); start(); }
  void gesture(float scale, float turn) {
    long start = SystemClock.uptimeMillis();
    for (int i=-2; i<=21; i++) {
      float f = Math.min(1,Math.max(0,i/19f));
      float r = 140*(1+(scale-1)*f);
      int count = i==-2 || i==21 ? 1 : 2;
      int action = i==-2 ? 0 : i==-1 ? 261 : i==20 ? 262 : i==21 ? 1 : 2;
      MotionEvent.PointerCoords[] coords = new MotionEvent.PointerCoords[count];
      for (int j=0; j<count; j++) {
        MotionEvent.PointerCoords p = coords[j] = new MotionEvent.PointerCoords();
        p.x = 540+(2*j-1)*r*(float)Math.cos(turn*f);
        p.y = 870+(2*j-1)*r*(float)Math.sin(turn*f);
        p.pressure=1; p.size=1;
      }
      MotionEvent e=MotionEvent.obtain(start,SystemClock.uptimeMillis(),action,count,new int[]{0,1},coords,0,1,1,0,0,InputDevice.SOURCE_TOUCHSCREEN,0);
      sendPointerSync(e);
      e.recycle();
      SystemClock.sleep(24);
    }
    SystemClock.sleep(900);
  }
  public void onStart() {
    Intent i = getTargetContext().getPackageManager().getLaunchIntentForPackage("org.dengui.gesturelab");
    startActivitySync(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
    SystemClock.sleep(2200);
    getUiAutomation().executeShellCommand("input swipe 900 1250 120 1250 330");
    SystemClock.sleep(1800);
    gesture(1.6f,0);
    gesture(1,0.85f);
    SystemClock.sleep(4500);
    finish(0,new Bundle());
  }
}
