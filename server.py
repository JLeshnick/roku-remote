#!/usr/bin/env python3
"""
Roku Remote — lightweight local proxy server with SSDP auto-discovery.
Uses only the Python standard library so it runs on any Mac out of the box.
"""

import ipaddress
import json
import os
import re
import socket
import sys
import threading
import time
import urllib.error
import urllib.request
import webbrowser
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor, as_completed
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PORT = int(os.environ.get("ROKU_REMOTE_PORT", "8765"))
BIND_HOST = os.environ.get("ROKU_REMOTE_HOST", "0.0.0.0")
HERE = os.path.dirname(os.path.abspath(__file__))
LOCAL_CONFIG_PATH = os.path.join(HERE, "config.local.json")

SSDP_ADDR = "239.255.255.250"
SSDP_PORT = 1900
SSDP_ST = "roku:ecp"

IPV4_RE = re.compile(r"^\d{1,3}(?:\.\d{1,3}){3}$")

STATIC_TYPES = {
    ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".svg": "image/svg+xml",
    ".png": "image/png",
    ".woff2": "font/woff2",
    ".webmanifest": "application/manifest+json",
    ".json": "application/json; charset=utf-8",
    ".ico": "image/x-icon",
}


def safe_static_file(url_path):
    """Return an on-disk path for a public static asset, or None."""
    rel = url_path.lstrip("/")
    if not rel or ".." in rel.split("/"):
        return None
    allowed = rel == "manifest.webmanifest" or rel.startswith("assets/")
    if not allowed:
        return None
    full = os.path.normpath(os.path.join(HERE, rel))
    if not full.startswith(HERE + os.sep) and full != HERE:
        return None
    if not os.path.isfile(full):
        return None
    return full


def load_local_config():
    """Load optional gitignored config.local.json with defaultIp and tvs list."""
    default_ip = os.environ.get("ROKU_DEFAULT_IP", "").strip()
    tvs = []
    if os.path.exists(LOCAL_CONFIG_PATH):
        try:
            with open(LOCAL_CONFIG_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                if not default_ip and isinstance(data.get("defaultIp"), str):
                    default_ip = data["defaultIp"].strip()
                raw_tvs = data.get("tvs")
                if isinstance(raw_tvs, list):
                    for item in raw_tvs:
                        if isinstance(item, dict) and isinstance(item.get("ip"), str):
                            ip = item["ip"].strip()
                            if is_allowed_tv_ip(ip):
                                tvs.append({
                                    "name": str(item.get("name") or ip).strip(),
                                    "ip": ip,
                                })
        except Exception:
            pass
    if not default_ip and tvs:
        default_ip = tvs[0]["ip"]
    return {"defaultIp": default_ip, "tvs": tvs}


def get_lan_ip():
    """Return this machine's primary LAN IPv4 address."""
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("8.8.8.8", 80))
            return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"


def is_allowed_tv_ip(ip_str):
    """Only allow valid private/link-local IPv4 addresses for the proxy target."""
    if not ip_str or not IPV4_RE.match(ip_str):
        return False
    try:
        addr = ipaddress.IPv4Address(ip_str)
        return addr.is_private or addr.is_loopback or addr.is_link_local
    except ipaddress.AddressValueError:
        return False


def fetch_device_info(ip, timeout=1.5):
    """Query a Roku device's basic info XML."""
    url = f"http://{ip}:8060/query/device-info"
    try:
        with urllib.request.urlopen(url, timeout=timeout) as resp:
            if resp.status != 200:
                return None
            root = ET.fromstring(resp.read())
    except Exception:
        return None

    def txt(tag):
        el = root.find(tag)
        return el.text.strip() if el is not None and el.text else ""

    name = txt("user-device-name") or txt("friendly-device-name") or txt("model-name") or "Roku TV"
    return {
        "ip": ip,
        "name": name,
        "model": txt("model-name"),
        "vendor": txt("vendor-name"),
        "os": f"{txt('software-version')}.{txt('software-build')}".strip("."),
        "power": txt("power-mode"),
        "serial": txt("serial-number"),
    }


def discover_rokus(timeout=2.0):
    """Discover Roku devices on the local network via SSDP multicast + local config."""
    cfg = load_local_config()
    found_ips = set()
    msg = "\r\n".join([
        "M-SEARCH * HTTP/1.1",
        f"HOST: {SSDP_ADDR}:{SSDP_PORT}",
        'MAN: "ssdp:discover"',
        f"ST: {SSDP_ST}",
        "MX: 1",
        "",
        "",
    ]).encode("utf-8")

    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        sock.settimeout(0.4)
        sock.sendto(msg, (SSDP_ADDR, SSDP_PORT))
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            try:
                data, addr = sock.recvfrom(4096)
            except socket.timeout:
                continue
            except OSError:
                break
            text = data.decode("utf-8", errors="ignore")
            m = re.search(r"LOCATION:\s*http://([^:/\s]+)", text, re.IGNORECASE)
            ip = m.group(1) if m else addr[0]
            if is_allowed_tv_ip(ip):
                found_ips.add(ip)
    except OSError:
        pass
    finally:
        try:
            sock.close()
        except Exception:
            pass

    # Include any configured TVs in case multicast is blocked.
    if is_allowed_tv_ip(cfg["defaultIp"]):
        found_ips.add(cfg["defaultIp"])
    for tv in cfg["tvs"]:
        if is_allowed_tv_ip(tv["ip"]):
            found_ips.add(tv["ip"])

    devices = []
    if found_ips:
        with ThreadPoolExecutor(max_workers=min(8, len(found_ips))) as pool:
            futures = {pool.submit(fetch_device_info, ip, 1.5): ip for ip in found_ips}
            for fut in as_completed(futures):
                info = fut.result()
                if info:
                    devices.append(info)

    devices.sort(key=lambda d: (d["name"].lower(), d["ip"]))
    return devices


class RokuProxyHandler(BaseHTTPRequestHandler):
    def _send(self, code, body, content_type="text/plain; charset=utf-8"):
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _send_json(self, code, payload):
        self._send(code, json.dumps(payload).encode("utf-8"), "application/json; charset=utf-8")

    def _proxy(self, method):
        cfg = load_local_config()
        parsed = urlparse(self.path)
        qs = parse_qs(parsed.query)
        tv_ip = qs.get("ip", [cfg["defaultIp"]])[0].strip()

        if not is_allowed_tv_ip(tv_ip):
            self._send_json(400, {"error": "Invalid or disallowed TV IP address"})
            return

        roku_path = parsed.path[len("/roku"):]
        if not roku_path.startswith("/"):
            roku_path = "/" + roku_path

        # Forward any extra query params (e.g. ch=5.1 for /launch/tvinput.dtv) except our own "ip"
        extra_params = []
        for k, vals in qs.items():
            if k == "ip":
                continue
            for v in vals:
                extra_params.append((k, v))
        if extra_params:
            from urllib.parse import urlencode
            roku_path = f"{roku_path}?{urlencode(extra_params)}"

        target = f"http://{tv_ip}:8060{roku_path}"
        req = urllib.request.Request(target, method=method)
        try:
            with urllib.request.urlopen(req, timeout=3) as resp:
                data = resp.read()
                ctype = resp.headers.get("Content-Type", "application/octet-stream")
                self._send(resp.status, data, ctype)
        except urllib.error.HTTPError as e:
            self._send(e.code, e.read(), "text/plain; charset=utf-8")
        except Exception as e:
            self._send(502, str(e).encode("utf-8"), "text/plain; charset=utf-8")

    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path

        if path in ("/", "/index.html"):
            index_path = os.path.join(HERE, "index.html")
            with open(index_path, "rb") as f:
                self._send(200, f.read(), "text/html; charset=utf-8")
        elif safe_static_file(path):
            static_path = safe_static_file(path)
            ext = os.path.splitext(static_path)[1].lower()
            with open(static_path, "rb") as f:
                self._send(200, f.read(), STATIC_TYPES.get(ext, "application/octet-stream"))
        elif path.startswith("/roku/"):
            self._proxy("GET")
        elif path == "/config":
            cfg = load_local_config()
            lan_ip = get_lan_ip()
            self._send_json(200, {
                "defaultIp": cfg["defaultIp"],
                "tvs": cfg["tvs"],
                "port": PORT,
                "lanUrl": f"http://{lan_ip}:{PORT}" if lan_ip != "127.0.0.1" else None,
            })
        elif path == "/discover":
            devices = discover_rokus(timeout=2.0)
            self._send_json(200, {"devices": devices})
        elif path == "/health":
            self._send_json(200, {"ok": True})
        else:
            self._send(404, b"Not found")

    def do_POST(self):
        parsed = urlparse(self.path)
        if parsed.path.startswith("/roku/"):
            self._proxy("POST")
        else:
            self._send(404, b"Not found")

    def log_message(self, format, *args):
        pass  # Keep terminal output clean


def main():
    cfg = load_local_config()
    open_browser = "--open" in sys.argv
    lan_ip = get_lan_ip()
    local_url = f"http://localhost:{PORT}"
    lan_url = f"http://{lan_ip}:{PORT}"

    try:
        server = ThreadingHTTPServer((BIND_HOST, PORT), RokuProxyHandler)
    except OSError as e:
        if e.errno in (48, 98):  # Address already in use (macOS / Linux)
            print(f"Port {PORT} is already in use — Roku Remote may already be running at {local_url}.")
            print(f"Or run with another port: ROKU_REMOTE_PORT=8766 python3 server.py --open")
            if open_browser:
                webbrowser.open(local_url)
            return
        raise
    print(f"Roku Remote running at {local_url}")
    if BIND_HOST == "0.0.0.0" and lan_ip != "127.0.0.1":
        print(f"Share on your Wi-Fi:   {lan_url}")
    if cfg["tvs"]:
        print(f"Configured TVs:        {len(cfg['tvs'])}")
    elif cfg["defaultIp"]:
        print(f"Default TV IP:         {cfg['defaultIp']}")
    print("Press Ctrl+C to stop.")

    if open_browser:
        threading.Timer(0.3, lambda: webbrowser.open(local_url)).start()

    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping Roku Remote...")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
