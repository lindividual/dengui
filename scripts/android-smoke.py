#!/usr/bin/env python3
"""Android smoke probe: drive the compose shell through the debug bridge
over adb forward. Usage: python3 scripts/android-smoke.py [demo]
Requires: emulator booted, app installed and running."""
import json
import socket
import subprocess
import sys

ADB = subprocess.run(
    ["bash", "-c", "echo ~/Library/Android/sdk/platform-tools/adb"],
    capture_output=True, text=True,
).stdout.strip()
LOCAL_PORT = 45879
REMOTE_PORT = 9879


def sh(*args):
    return subprocess.run(args, capture_output=True, text=True)


def main():
    demo = sys.argv[1] if len(sys.argv) > 1 else "todo"
    sh(ADB, "forward", f"tcp:{LOCAL_PORT}", f"tcp:{REMOTE_PORT}")
    for attempt in range(30):
        try:
            s = socket.create_connection(("127.0.0.1", LOCAL_PORT), 1)
            break
        except OSError:
            import time
            time.sleep(1)
    else:
        print("FAIL: could not connect to debug bridge")
        return 1
    f = s.makefile("r")

    def cmd(**kw):
        s.sendall((json.dumps(kw) + "\n").encode())
        return json.loads(f.readline())

    platform = cmd(cmd="platform_info") if True else None
    settle = cmd(cmd="wait_settle", timeout_ms=4000)
    print("settle:", json.dumps(settle)[:200])
    if not settle.get("settled"):
        print("FAIL: never settled")
        return 1
    state = cmd(cmd="state")
    print("state:", json.dumps(state)[:200])
    tap = cmd(cmd="ui_tap", test_id=f"{demo}.item.1.toggle")
    print("tap:", json.dumps(tap)[:120])
    settle2 = cmd(cmd="wait_settle", timeout_ms=4000)
    state2 = cmd(cmd="state")
    print("state after tap:", json.dumps(state2)[:200])
    if state2 == state:
        print("FAIL: tap did not change state")
        return 1
    shot = cmd(cmd="screenshot")
    print("screenshot supported:", shot.get("ok"))
    s.close()
    print("android smoke passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
