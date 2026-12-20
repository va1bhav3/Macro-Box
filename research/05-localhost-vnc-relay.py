#!/usr/bin/env python3
"""Localhost-only TCP relay: 127.0.0.1:5901 -> 127.0.0.1:5900 (macOS Screen Sharing).

Screen Sharing.app refuses to connect to this Mac's own port 5900, so we give it 5901.
Listens on 127.0.0.1 only (not reachable from the network). No sudo needed.

Start:  python3 -I 05-localhost-vnc-relay.py &      (logs to localhost-relay.log next to this script)
Stop:   kill $(cat localhost-relay.pid)          (run from this script's folder)
"""
import os, socket, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
LOG = os.path.join(HERE, "localhost-relay.log")
PIDFILE = os.path.join(HERE, "localhost-relay.pid")
LISTEN = ("127.0.0.1", 5901)
TARGET = ("127.0.0.1", 5900)


def log(msg):
    with open(LOG, "a") as f:
        f.write(time.strftime("%Y-%m-%d %H:%M:%S ") + msg + "\n")


def pipe(src, dst):
    try:
        while True:
            data = src.recv(65536)
            if not data:
                break
            dst.sendall(data)
    except OSError:
        pass
    finally:
        for s in (src, dst):
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass


def handle(client, addr):
    try:
        upstream = socket.create_connection(TARGET, timeout=10)
        upstream.settimeout(None)
    except OSError as e:
        log(f"connect to {TARGET} failed for {addr}: {e}")
        client.close()
        return
    log(f"connection from {addr} relayed to {TARGET}")
    threading.Thread(target=pipe, args=(client, upstream), daemon=True).start()
    pipe(upstream, client)
    client.close(); upstream.close()
    log(f"connection from {addr} closed")


def main():
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(LISTEN)
    srv.listen(8)
    with open(PIDFILE, "w") as f:
        f.write(str(os.getpid()))
    log(f"relay pid {os.getpid()} listening on {LISTEN} -> {TARGET}")
    while True:
        c, a = srv.accept()
        threading.Thread(target=handle, args=(c, a), daemon=True).start()


if __name__ == "__main__":
    main()
