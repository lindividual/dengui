#!/usr/bin/env python3
"""Drive a deterministic agent-visible workload and report frame health.

This is the end-to-end counterpart to bench-core: it uses the real macOS host,
the loopback debug bridge, semantic test-id actions, dirty-pull rendering, and
host acknowledgements. Output is one machine-readable JSON object.
"""

import argparse
import json
import os
import socket
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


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
        response = json.loads(line)
        if not response.get("ok"):
            raise RuntimeError(f"{request['cmd']} failed: {response}")
        return response

    def close(self):
        try:
            self.sock.close()
        except Exception:
            pass


def mac_path(target, demo):
    if target == "mac-semantic":
        return ROOT / "dist" / "mac" / f"{demo}-semantic"
    return ROOT / "dist" / "mac" / demo


def action_for(demo, index):
    if demo == "todo":
        return {"cmd": "ui_tap", "test_id": "todo.item.1.toggle"}
    if demo == "reminder":
        return {"cmd": "ui_tap", "test_id": "reminder.item.1.toggle"}
    if demo == "chat":
        return {
            "cmd": "ui_input",
            "test_id": "chat.composer.input",
            "text": f"perf draft {index}",
        }
    raise ValueError(f"unsupported demo {demo}")


def run_perf(client, demo, actions, burst):
    initial = client.cmd(cmd="wait_settle", timeout_ms=3000, interval_ms=2)
    if not initial.get("settled"):
        raise RuntimeError(f"app did not initially settle: {initial}")
    client.cmd(cmd="paint_reset")

    started = time.perf_counter()
    for index in range(actions):
        client.cmd(**action_for(demo, index))
        if not burst:
            settled = client.cmd(cmd="wait_settle", timeout_ms=1500, interval_ms=2)
            if not settled.get("settled"):
                raise RuntimeError(f"app did not settle after action {index}: {settled}")
    final = client.cmd(cmd="wait_settle", timeout_ms=3000, interval_ms=2)
    wall_ms = (time.perf_counter() - started) * 1000
    if not final.get("settled"):
        raise RuntimeError(f"app did not finally settle: {final}")
    perf = client.cmd(cmd="perf").get("perf", {})
    return {
        "type": "dengui_agent_perf",
        "version": 1,
        "demo": demo,
        "actions": actions,
        "burst": burst,
        "wall_ms": wall_ms,
        "actions_per_second": actions / (wall_ms / 1000.0) if wall_ms > 0 else 0,
        "settle_scope": final.get("scope"),
        "perf": perf,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("target", choices=["mac-semantic", "mac-canvas"])
    parser.add_argument("demo", choices=["todo", "chat", "reminder"])
    parser.add_argument("--actions", type=int, default=20)
    parser.add_argument("--burst", action="store_true", help="do not wait for settle between actions")
    parser.add_argument("--port", type=int, help="debug port; default chooses a free port")
    parser.add_argument("--out", type=Path, help="append the result JSON to this file")
    args = parser.parse_args()

    binary = mac_path(args.target, args.demo)
    if not binary.exists():
        raise RuntimeError(f"missing {binary}; build it first")
    port = args.port or free_port()
    env = os.environ.copy()
    env["DENGUI_DEBUG_PORT"] = str(port)
    env["DENGUI_TITLE"] = f"dengui {args.target} {args.demo} perf"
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
            result = run_perf(client, args.demo, args.actions, args.burst)
        finally:
            client.close()
    finally:
        process.terminate()
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=2)

    result["target"] = args.target
    line = json.dumps(result, separators=(",", ":"))
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        with args.out.open("a") as fh:
            fh.write(line + "\n")
    print(line)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:
        print(f"agent perf failed: {e}", file=sys.stderr)
        sys.exit(1)
