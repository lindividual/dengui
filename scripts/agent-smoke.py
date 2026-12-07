#!/usr/bin/env python3
"""End-to-end smoke test for dengui's loopback agent bridge.

Usage:
  python3 scripts/agent-smoke.py mac-semantic todo
  python3 scripts/agent-smoke.py mac-semantic reminder
  python3 scripts/agent-smoke.py mac-canvas todo
  python3 scripts/agent-smoke.py ios-semantic todo [--udid <simulator-udid>]
  python3 scripts/agent-smoke.py ios-semantic madolumo [--udid <simulator-udid>]
  python3 scripts/agent-smoke.py ios-canvas todo [--udid <simulator-udid>]

The script expects the target app to be built already. It starts a fresh app
process, drives stable semantic test ids over the debug socket, checks model
state, and exits nonzero with the first failure.
"""

import argparse
import json
import os
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUNDLE_ID = "org.moonbit.dengui.demo"


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class AgentClient:
    def __init__(self, port, timeout=8):
        deadline = time.time() + timeout
        last_error = None
        while time.time() < deadline:
            try:
                self.sock = socket.create_connection(("127.0.0.1", port), timeout=1.5)
                self.file = self.sock.makefile("r", encoding="utf-8", newline="\n")
                return
            except OSError as e:
                last_error = e
                time.sleep(0.1)
        raise RuntimeError(f"could not connect to debug port {port}: {last_error}")

    def cmd(self, **request):
        self.sock.sendall((json.dumps(request, separators=(",", ":")) + "\n").encode())
        line = self.file.readline()
        if not line:
            raise RuntimeError(f"debug socket closed while reading {request['cmd']}")
        try:
            response = json.loads(line)
        except json.JSONDecodeError as e:
            raise RuntimeError(f"invalid response to {request}: {line[:500]}") from e
        if not response.get("ok"):
            raise RuntimeError(f"{request['cmd']} failed: {response}")
        return response

    def close(self):
        try:
            self.sock.close()
        except Exception:
            pass


def require(cond, message):
    if not cond:
        raise AssertionError(message)


def booted_simulator_udid():
    out = subprocess.check_output(
        ["xcrun", "simctl", "list", "devices", "booted", "-j"], text=True
    )
    data = json.loads(out)
    devices = []
    for runtime_devices in data.get("devices", {}).values():
        devices.extend(d for d in runtime_devices if d.get("state") == "Booted")
    if len(devices) != 1:
        names = ", ".join(d.get("name", "?") for d in devices) or "none"
        raise RuntimeError(
            f"expected exactly one booted simulator unless --udid is given; found {names}"
        )
    return devices[0]["udid"]


def mac_path(target, demo):
    if target == "mac-semantic":
        return ROOT / "dist" / "mac" / f"{demo}-semantic"
    return ROOT / "dist" / "mac" / demo


def ios_path(target, demo):
    if target == "ios-semantic":
        return ROOT / "dist" / "ios" / f"{demo}-semantic" / "dengui-demo.app"
    return ROOT / "dist" / "ios" / demo / "dengui-demo.app"


def walk_nodes(node):
    yield node
    for child in node.get("children", []):
        yield from walk_nodes(child)


def verify_agent_infrastructure(client, target, demo):
    settle = client.cmd(cmd="wait_settle", timeout_ms=1500)
    require(settle.get("settled") is True, f"app did not settle: {settle}")
    expected_scope = (
        "dirty_plus_output_ack_plus_native_geometry"
        if target.endswith("semantic")
        else "dirty_plus_output_ack"
    )
    require(
        settle.get("scope") == expected_scope,
        f"unexpected settle scope: {settle}",
    )
    if target.endswith("semantic"):
        geometry = settle.get("native_geometry", {})
        require(geometry.get("tracked") is True, f"semantic geometry untracked: {settle}")
        require(
            geometry.get("flushed_output_seq", 0) >= geometry.get("latest_output_seq", 1),
            f"native geometry flush is behind output: {settle}",
        )
    require(settle.get("pending_output") == 0, f"output still pending: {settle}")
    require("output" in settle, f"settle missing output pipeline status: {settle}")
    require(
        settle["output"].get("acknowledged", 0) >= 1,
        f"no output commit acknowledged: {settle}",
    )

    perf_response = client.cmd(cmd="perf")
    perf = perf_response.get("perf", {})
    performance = perf.get("performance", {})
    pull_stats = performance.get("frame_pull_duration", {})
    ack_stats = performance.get("output_ack_latency", {})
    require(pull_stats.get("count", 0) >= 1, f"perf has no pull samples: {perf}")
    require(ack_stats.get("count", 0) >= 1, f"perf has no ack samples: {perf}")
    require("payload_bytes" in performance, f"perf missing payload sizes: {perf}")
    require("output_items" in performance, f"perf missing output item counts: {perf}")
    require("events" not in perf_response.get("perf", {}), f"perf should stay low-token: {perf}")

    if target.endswith("semantic"):
        missing = client.cmd(cmd="ui_tree", test_id="smoke.definitely.missing")
        require(
            missing.get("ui_tree", {}).get("tree") == [],
            f"scoped ui_tree for missing id should be empty: {missing}",
        )
        shallow = client.cmd(cmd="ui_tree", depth=0)
        shallow_tree = shallow.get("ui_tree", {}).get("tree", [])
        require(shallow_tree, f"depth-scoped ui_tree is empty: {shallow}")
        require(
            all("truncated_children" in n or not n.get("children") for n in shallow_tree),
            f"depth 0 should cut or expose leaf roots only: {shallow_tree}",
        )
        first_diff = client.cmd(cmd="ui_diff")
        require(first_diff.get("ok") is True, f"ui_diff failed: {first_diff}")
        quiet_diff = client.cmd(cmd="ui_diff")
        require(
            quiet_diff.get("diff", {}).get("changes") == [],
            f"ui_diff without intervening action should be empty: {quiet_diff}",
        )

    layout_response = client.cmd(cmd="layout", width=640, height=480)
    layout = layout_response.get("layout", {})
    require(layout.get("backend") == "semantic", f"unexpected layout backend: {layout}")
    viewport = layout.get("viewport", {})
    require(
        viewport.get("width") == 640 and viewport.get("height") == 480,
        f"layout ignored requested viewport: {layout}",
    )
    roots = layout.get("tree", [])
    require(roots, f"layout tree is empty: {layout}")
    nodes = []
    for root in roots:
        nodes.extend(walk_nodes(root))
    require(
        any(n.get("test_id", "").startswith(demo + ".") for n in nodes),
        f"layout tree has no {demo} test-id geometry",
    )
    root = roots[0]
    require(
        root.get("w", 0) > 0 and root.get("h", 0) > 0,
        f"layout root has empty bounds: {root}",
    )

    if target.endswith("semantic"):
        native_response = client.cmd(cmd="native_layout")
        native = native_response.get("native_layout", {})
        require(
            native.get("coordinate_space") == "root_view_logical_points",
            f"unexpected native geometry coordinate space: {native}",
        )
        require(native.get("revision", 0) >= 1, f"native geometry never flushed: {native}")
        require(native.get("frames", []), f"native geometry has no test-id frames: {native}")

    capture_path = Path("/tmp") / f"dengui-smoke-{target}-{demo}.png"
    capture = client.cmd(cmd="screenshot", path=str(capture_path), request_id="smoke-capture")
    capture_info = capture.get("capture", {})
    require(capture.get("request_id") == "smoke-capture", f"capture lost request id: {capture}")
    require("command_seq" in capture, f"capture bypassed command ordering: {capture}")
    require(capture_path.exists() and capture_path.stat().st_size > 1000, f"capture missing or empty: {capture_info}")
    require(
        capture_info.get("width", 0) > 0 and capture_info.get("height", 0) > 0,
        f"capture has empty bounds: {capture_info}",
    )


def run_smoke(client, target, demo):
    pong = client.cmd(cmd="ping")
    require(pong.get("pong") == 1, f"bad ping response: {pong}")

    platform_response = client.cmd(cmd="platform")
    platform = platform_response.get("platform", {})
    expected_os = "macos" if target.startswith("mac") else "ios"
    expected_backend = "semantic" if target.endswith("semantic") else "canvas"
    require(platform.get("os") == expected_os, f"wrong platform os: {platform}")
    require(platform.get("backend") == expected_backend, f"wrong backend: {platform}")

    verify_agent_infrastructure(client, target, demo)

    if demo == "chat":
        run_chat_smoke(client)
        return
    if demo == "reminder":
        run_reminder_smoke(client, target)
        return
    if demo == "madolumo":
        run_madolumo_smoke(client)
        return

    tree_response = client.cmd(cmd="ui_tree")
    tree_text = json.dumps(tree_response.get("ui_tree", {}), ensure_ascii=False)
    for test_id in ("todo.composer.input", "todo.composer.add"):
        require(test_id in tree_text, f"ui_tree is missing {test_id}")

    state = client.cmd(cmd="state").get("state", {})
    require(state.get("demo") == "todo", f"unexpected initial state: {state}")
    require(state.get("items") == 3, f"expected 3 initial items: {state}")

    client.cmd(cmd="ui_input", test_id="todo.composer.input", text="agent smoke submit")
    if target.endswith("semantic"):
        typed_diff = client.cmd(cmd="ui_diff")
        changes = typed_diff.get("diff", {}).get("changes", [])
        require(
            any("agent smoke submit" in json.dumps(c) for c in changes),
            f"ui_diff did not surface the typed input: {typed_diff}",
        )
    matched = client.cmd(
        cmd="wait_for",
        test_id="todo.composer.input",
        text="agent smoke submit",
        timeout_ms=1200,
    )
    require(matched.get("matched") is True, f"composer input did not land: {matched}")
    client.cmd(cmd="ui_submit", test_id="todo.composer.input")
    added = client.cmd(cmd="wait_for", test_id="todo.item.4.toggle", timeout_ms=1500)
    require(added.get("matched") is True, f"submit did not create item 4: {added}")

    client.cmd(cmd="ui_input", test_id="todo.composer.input", text="agent smoke tap")
    client.cmd(cmd="ui_tap", test_id="todo.composer.add")
    added = client.cmd(cmd="wait_for", test_id="todo.item.5.toggle", timeout_ms=1500)
    require(added.get("matched") is True, f"button tap did not create item 5: {added}")

    state = client.cmd(cmd="state").get("state", {})
    require(state.get("items") == 5, f"expected 5 items after actions: {state}")
    require(state.get("draft_len") == 0, f"composer was not authoritatively reset: {state}")

    if target.endswith("canvas"):
        frame = client.cmd(cmd="frame").get("frame", {})
        require(len(frame.get("commands", [])) > 0, "canvas frame has no draw commands")


def run_reminder_smoke(client, target):
    tree_response = client.cmd(cmd="ui_tree")
    tree_text = json.dumps(tree_response.get("ui_tree", {}), ensure_ascii=False)
    for test_id in (
        "reminder.sidebar.today",
        "reminder.sidebar.list.work",
        "reminder.composer.input",
        "reminder.composer.add",
        "reminder.item.1.toggle",
    ):
        require(test_id in tree_text, f"ui_tree is missing {test_id}")
    tree_object = tree_response.get("ui_tree", {})
    tree_nodes = []
    for root in tree_object.get("tree", []):
        tree_nodes.extend(walk_nodes(root))
    require(
        any(node.get("role") == "button" for node in tree_nodes),
        "clickable sidebar/composer rows do not expose button roles",
    )

    state = client.cmd(cmd="state").get("state", {})
    require(state.get("demo") == "reminder", f"unexpected initial state: {state}")
    require(state.get("reminders") == 5, f"expected 5 initial reminders: {state}")
    require(state.get("selection") == "today", f"unexpected initial selection: {state}")

    if target.endswith("semantic"):
        native = client.cmd(cmd="native_layout").get("native_layout", {})
        frames = {f.get("test_id"): f for f in native.get("frames", [])}
        toggle = frames.get("reminder.item.1.toggle", {})
        title = frames.get("reminder.item.1.title", {})
        add = frames.get("reminder.composer.add", {})
        sidebar = frames.get("reminder.sidebar", {})
        require(
            abs(toggle.get("w", 0) - 22) < 1 and abs(toggle.get("h", 0) - 22) < 1,
            f"done toggle is not the expected circular hit area: {toggle}",
        )
        require(
            abs(toggle.get("w", 0) - toggle.get("h", 0)) < 0.5,
            f"done toggle is not square: {toggle}",
        )
        require(
            abs(toggle.get("y", 0) - title.get("y", 0)) < 0.75,
            f"done toggle is not aligned to the title line: {toggle} vs {title}",
        )
        require(
            title.get("x", 0) > toggle.get("x", 0) + toggle.get("w", 0),
            f"title does not start after the done toggle: {toggle} vs {title}",
        )
        require(
            abs(add.get("w", 0) - 34) < 1 and abs(add.get("h", 0) - 34) < 1,
            f"composer add button is not the expected circular hit area: {add}",
        )
        require(
            abs(sidebar.get("w", 0) - 226) < 1.5,
            f"sidebar width drifted: {sidebar}",
        )

    client.cmd(cmd="ui_input", test_id="reminder.composer.input", text="Buy coffee beans")
    matched = client.cmd(
        cmd="wait_for",
        test_id="reminder.composer.input",
        text="Buy coffee beans",
        timeout_ms=1200,
    )
    require(matched.get("matched") is True, f"reminder input did not land: {matched}")
    client.cmd(cmd="ui_submit", test_id="reminder.composer.input")
    added = client.cmd(cmd="wait_for", test_id="reminder.item.6.toggle", timeout_ms=1500)
    require(added.get("matched") is True, f"submit did not create reminder 6: {added}")

    client.cmd(cmd="ui_input", test_id="reminder.composer.input", text="Review launch checklist")
    client.cmd(cmd="ui_tap", test_id="reminder.composer.add")
    added = client.cmd(cmd="wait_for", test_id="reminder.item.7.toggle", timeout_ms=1500)
    require(added.get("matched") is True, f"add tap did not create reminder 7: {added}")

    before = client.cmd(cmd="state").get("state", {})
    client.cmd(cmd="ui_tap", test_id="reminder.item.1.toggle")
    after_toggle = client.cmd(cmd="state").get("state", {})
    require(
        after_toggle.get("done") == before.get("done", 0) + 1,
        f"toggle did not change done count: {before} -> {after_toggle}",
    )

    client.cmd(cmd="ui_tap", test_id="reminder.item.2.flag")
    after_flag = client.cmd(cmd="state").get("state", {})
    require(
        after_flag.get("flagged") == after_toggle.get("flagged", 0) + 1,
        f"flag did not change flagged count: {after_toggle} -> {after_flag}",
    )

    client.cmd(cmd="ui_tap", test_id="reminder.sidebar.list.work")
    selected = client.cmd(cmd="state").get("state", {})
    require(selected.get("selection") == "Work", f"sidebar selection did not land: {selected}")
    work_tree = json.dumps(client.cmd(cmd="ui_tree").get("ui_tree", {}), ensure_ascii=False)
    require("Send quarterly invoice" in work_tree, "work list is missing work reminder")
    require("Pick up milk" not in work_tree, "work list still shows grocery reminder")


def run_chat_smoke(client):
    tree_response = client.cmd(cmd="ui_tree")
    tree_text = json.dumps(tree_response.get("ui_tree", {}), ensure_ascii=False)
    for test_id in ("chat.composer.input", "chat.composer.send"):
        require(test_id in tree_text, f"ui_tree is missing {test_id}")

    settle = client.cmd(cmd="wait_settle", timeout_ms=1500)
    require(settle.get("settled") is True, f"app did not settle: {settle}")
    state = client.cmd(cmd="state").get("state", {})
    require(state.get("demo") == "chat", f"unexpected initial state: {state}")
    require(state.get("messages") == 2, f"expected 2 initial messages: {state}")

    client.cmd(cmd="ui_input", test_id="chat.composer.input", text="agent smoke chat")
    matched = client.cmd(
        cmd="wait_for",
        test_id="chat.composer.input",
        text="agent smoke chat",
        timeout_ms=1200,
    )
    require(matched.get("matched") is True, f"chat input did not land: {matched}")
    client.cmd(cmd="ui_submit", test_id="chat.composer.input")
    state = client.cmd(cmd="state").get("state", {})
    require(state.get("messages") == 3, f"submit did not append chat message: {state}")
    require(state.get("draft_len") == 0, f"chat composer was not reset: {state}")

    client.cmd(cmd="ui_input", test_id="chat.composer.input", text="agent smoke send tap")
    client.cmd(cmd="ui_tap", test_id="chat.composer.send")
    state = client.cmd(cmd="state").get("state", {})
    require(state.get("messages") == 4, f"send tap did not append chat message: {state}")
    require(state.get("draft_len") == 0, f"chat composer was not reset after tap: {state}")



def run_madolumo_smoke(client):
    tree_response = client.cmd(cmd="ui_tree")
    tree_text = json.dumps(tree_response.get("ui_tree", {}), ensure_ascii=False)
    require(
        "madolumo.signin.demo" in tree_text,
        "ui_tree is missing madolumo.signin.demo",
    )

    state = client.cmd(cmd="state").get("state", {})
    require(state.get("demo") == "madolumo", f"unexpected initial state: {state}")
    require(state.get("threads") == 3, f"expected 3 initial threads: {state}")
    require(state.get("messages") == 8, f"expected 8 initial messages: {state}")

    client.cmd(cmd="ui_tap", test_id="madolumo.signin.demo")
    opened = client.cmd(cmd="wait_for", test_id="madolumo.thread.bot_lumo", timeout_ms=1500)
    require(opened.get("matched") is True, f"sign in did not reach home: {opened}")

    client.cmd(cmd="ui_tap", test_id="madolumo.thread.bot_lumo")
    composer = client.cmd(cmd="wait_for", test_id="madolumo.chat.composer", timeout_ms=1500)
    require(composer.get("matched") is True, f"thread did not open composer: {composer}")

    client.cmd(cmd="ui_input", test_id="madolumo.chat.composer", text="agent smoke madolumo")
    matched = client.cmd(
        cmd="wait_for",
        test_id="madolumo.chat.composer",
        text="agent smoke madolumo",
        timeout_ms=1200,
    )
    require(matched.get("matched") is True, f"madolumo input did not land: {matched}")
    client.cmd(cmd="ui_submit", test_id="madolumo.chat.composer")
    state = client.cmd(cmd="state").get("state", {})
    require(state.get("messages") == 9, f"submit did not append message: {state}")
    require(state.get("draft_len") == 0, f"composer was not reset: {state}")

    client.cmd(cmd="ui_tap", test_id="madolumo.chat.back")
    home = client.cmd(cmd="wait_for", test_id="madolumo.thread.bot_lumo", timeout_ms=1500)
    require(home.get("matched") is True, f"back did not return home: {home}")

    client.cmd(cmd="ui_tap", test_id="madolumo.tab.me")
    profile = client.cmd(cmd="wait_for", test_id="madolumo.signout", timeout_ms=1500)
    require(profile.get("matched") is True, f"me tab did not open: {profile}")



def run_mac(target, demo, port):
    binary = mac_path(target, demo)
    if not binary.exists():
        raise RuntimeError(f"missing {binary}; build it first")
    env = os.environ.copy()
    env["DENGUI_DEBUG_PORT"] = str(port)
    env["DENGUI_TITLE"] = f"dengui {target} smoke"
    if demo == "reminder":
        env["DENGUI_WIDTH"] = "980"
        env["DENGUI_HEIGHT"] = "680"
    process = subprocess.Popen(
        [str(binary)],
        cwd=ROOT,
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    try:
        client = AgentClient(port)
        try:
            run_smoke(client, target, demo)
        finally:
            client.close()
    finally:
        process.terminate()
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=2)


def run_ios(target, demo, port, udid):
    app = ios_path(target, demo)
    if not app.exists():
        raise RuntimeError(f"missing {app}; build it first")
    udid = udid or os.environ.get("DENGUI_SIM") or booted_simulator_udid()
    subprocess.run(["xcrun", "simctl", "install", udid, str(app)], check=True)
    subprocess.run(["xcrun", "simctl", "terminate", udid, BUNDLE_ID], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    env = os.environ.copy()
    env[f"SIMCTL_CHILD_DENGUI_DEBUG_PORT"] = str(port)
    launched = subprocess.run(
        ["xcrun", "simctl", "launch", udid, BUNDLE_ID],
        check=True,
        text=True,
        capture_output=True,
        env=env,
    )
    try:
        client = AgentClient(port)
        try:
            run_smoke(client, target, demo)
        finally:
            client.close()
    finally:
        subprocess.run(["xcrun", "simctl", "terminate", udid, BUNDLE_ID], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("target", choices=["mac-semantic", "mac-canvas", "ios-semantic", "ios-canvas"])
    parser.add_argument("demo", choices=["todo", "chat", "reminder", "madolumo"])
    parser.add_argument("--udid", help="simulator UDID for iOS targets")
    parser.add_argument("--port", type=int, help="debug port; default chooses a free port")
    args = parser.parse_args()
    port = args.port or free_port()
    try:
        if args.target.startswith("mac"):
            run_mac(args.target, args.demo, port)
        else:
            run_ios(args.target, args.demo, port, args.udid)
    except Exception as e:
        print(f"agent smoke failed: {e}", file=sys.stderr)
        return 1
    print(f"agent smoke passed: {args.target} {args.demo}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
