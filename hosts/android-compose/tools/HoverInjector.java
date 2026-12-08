import android.os.SystemClock;
import android.view.InputDevice;
import android.view.InputEvent;
import android.view.MotionEvent;
import java.lang.reflect.Method;

public final class HoverInjector {
    public static void main(String[] args) throws Exception {
        if (args.length < 3) {
            System.err.println("usage: HoverInjector <enter|move|exit> <x> <y>");
            System.exit(2);
        }
        int action;
        if ("enter".equals(args[0])) {
            action = MotionEvent.ACTION_HOVER_ENTER;
        } else if ("move".equals(args[0])) {
            action = MotionEvent.ACTION_HOVER_MOVE;
        } else if ("exit".equals(args[0])) {
            action = MotionEvent.ACTION_HOVER_EXIT;
        } else {
            throw new IllegalArgumentException("unknown hover action " + args[0]);
        }
        float x = Float.parseFloat(args[1]);
        float y = Float.parseFloat(args[2]);
        inject(action, x, y);
    }

    private static void inject(int action, float x, float y) throws Exception {
        long now = SystemClock.uptimeMillis();
        MotionEvent.PointerProperties[] properties = new MotionEvent.PointerProperties[1];
        properties[0] = new MotionEvent.PointerProperties();
        properties[0].id = 0;
        properties[0].toolType = MotionEvent.TOOL_TYPE_MOUSE;
        MotionEvent.PointerCoords[] coords = new MotionEvent.PointerCoords[1];
        coords[0] = new MotionEvent.PointerCoords();
        coords[0].x = x;
        coords[0].y = y;
        coords[0].pressure = 0.0f;
        coords[0].size = 0.0f;
        MotionEvent event = MotionEvent.obtain(
            now, now, action, 1, properties, coords,
            0, 0, 1.0f, 1.0f, 0, 0, InputDevice.SOURCE_MOUSE, 0
        );
        Class<?> managerClass = Class.forName("android.hardware.input.InputManagerGlobal");
        Method getInstance = managerClass.getDeclaredMethod("getInstance");
        getInstance.setAccessible(true);
        Object manager = getInstance.invoke(null);
        Method inject = managerClass.getDeclaredMethod("injectInputEvent", InputEvent.class, int.class);
        inject.setAccessible(true);
        Object result = inject.invoke(manager, event, 2);
        event.recycle();
        if (!(result instanceof Boolean) || !((Boolean) result)) {
            throw new IllegalStateException("injectInputEvent returned " + result);
        }
    }
}
