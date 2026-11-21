"""Authenticated, TLS-pinned Story publishing companion for Distragram."""
import argparse
import base64
from getpass import getpass
import hashlib
import hmac
from http.server import BaseHTTPRequestHandler, HTTPServer
import ipaddress
import json
from pathlib import Path
import secrets
import shutil
import ssl
import subprocess
import tempfile
from uuid import UUID

LIMIT = 100 * 1024 * 1024
LAN_RANGES = tuple(ipaddress.ip_network(cidr) for cidr in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"))


def local_address(value):
    try:
        ip = ipaddress.IPv4Address(value)
        if any(ip in network for network in LAN_RANGES):
            return str(ip)
    except ValueError:
        pass
    raise argparse.ArgumentTypeError("Use the Mac’s private IPv4 address from System Settings → Wi-Fi → Details → TCP/IP.")


class StoryServer(HTTPServer):
    def __init__(self, address, account, token, publish):
        super().__init__(address, StoryHandler)
        self.account = account
        self.token = token
        self.publish = publish
        self.results = {}

    def get_request(self):
        connection, addr = super().get_request()
        connection.settimeout(30)
        return connection, addr


class StoryHandler(BaseHTTPRequestHandler):
    def log_message(self, *_args):
        pass

    def reply(self, status, **payload):
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def allowed(self, path):
        if self.path != path:
            self.reply(404, error="Unknown companion route.")
            return False
        value = self.headers.get("Authorization", "").encode()
        expected = ("Bearer " + self.server.token).encode()
        if not hmac.compare_digest(value, expected):
            self.reply(401, error="Pair with the Mac again.")
            return False
        return True

    def do_GET(self):
        if self.allowed("/account"):
            self.reply(200, account=self.server.account)

    def do_POST(self):
        if not self.allowed("/story"):
            return
        if self.headers.get("X-Story-Account") != self.server.account:
            self.reply(409, error="The account changed. Confirm the destination again.")
            return

        try:
            operation = UUID(self.headers.get("X-Story-Operation", ""))
        except ValueError:
            self.reply(400, error="Missing Story operation ID.")
            return

        media_type = self.headers.get_content_type()
        suffix = {"image/jpeg": ".jpg", "video/mp4": ".mp4"}.get(media_type)
        try:
            length = int(self.headers.get("Content-Length", ""))
        except ValueError:
            length = 0
        if self.headers.get("Transfer-Encoding") or not 0 < length <= LIMIT:
            self.reply(413, error="Choose a Story file up to 100 MB.")
            return
        if suffix is None:
            self.reply(415, error="The companion accepts JPEG or MP4.")
            return

        with tempfile.TemporaryDirectory(prefix="distragram-story-") as directory:
            path = Path(directory) / ("story" + suffix)
            remaining = length
            try:
                with path.open("wb") as output:
                    while remaining:
                        chunk = self.rfile.read(min(remaining, 64 * 1024))
                        if not chunk:
                            self.reply(400, error="The Story transfer ended early.")
                            return
                        output.write(chunk)
                        remaining -= len(chunk)
            except (TimeoutError, OSError):
                return
            previous = self.server.results.get(operation)
            if previous is not None:
                status, payload = previous
                self.reply(status, **payload)
                return

            try:
                story_id = self.server.publish(path)
                if not story_id:
                    raise ValueError("No returned Story ID.")
            except Exception as error:
                # The error body from upstream can contain session or account information.
                print(f"Story upload ended with {type(error).__name__}.", flush=True)
                result = (502, {"error": "Instagram did not confirm the upload. Check your Story before trying again."})
            else:
                result = (200, {"storyID": str(story_id)})
            self.server.results[operation] = result
        status, payload = result
        self.reply(status, **payload)


def instagram_publisher(client):
    def publish(path):
        if path.suffix == ".jpg":
            return client.photo_upload_to_story(path).pk
        thumbnail = path.with_suffix(".jpg")
        subprocess.run(
            ["ffmpeg", "-nostdin", "-v", "error", "-i", str(path), "-frames:v", "1", str(thumbnail)],
            check=True, capture_output=True, timeout=45,
        )
        return client.video_upload_to_story(path, thumbnail=thumbnail).pk
    return publish


def configure_tls(server, directory, host):
    cert = Path(directory) / "cert.pem"
    key = Path(directory) / "key.pem"
    subprocess.run(
        ["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
         "-subj", f"/CN={host}", "-keyout", str(key), "-out", str(cert)],
        check=True, capture_output=True,
    )
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.minimum_version = ssl.TLSVersion.TLSv1_2
    tls.load_cert_chain(cert, key)
    # Handshake after accept so the server can bound idle connections.
    raw_socket = server.socket
    server.socket = tls.wrap_socket(raw_socket, server_side=True, do_handshake_on_connect=False)
    return hashlib.sha256(ssl.PEM_cert_to_DER_cert(cert.read_text())).hexdigest()


def main():
    parser = argparse.ArgumentParser(description="Publish Distragram Story drafts with your Mac.")
    parser.add_argument("address", type=local_address, help="Mac private LAN IPv4 address")
    args = parser.parse_args()
    if not shutil.which("ffmpeg"):
        parser.error("Install FFmpeg before running the Story companion.")
    from instagrapi import Client

    account = input("Instagram username: ").strip().removeprefix("@")
    client = Client()
    try:
        client.login(account, getpass("Instagram password: "),
                     verification_code=getpass("Current two-factor code (Enter if disabled): "))
        account = client.account_info().username
    except Exception as error:
        raise SystemExit(f"Instagram sign-in stopped ({type(error).__name__}).") from None

    token = secrets.token_urlsafe(32)
    with (tempfile.TemporaryDirectory(prefix="distragram-pair-") as directory,
          StoryServer((args.address, 8765), account, token, instagram_publisher(client)) as server):
        fingerprint = configure_tls(server, directory, args.address)
        pairing = {"host": args.address, "pin": fingerprint, "token": token}
        code = base64.b64encode(json.dumps(pairing).encode()).decode()
        print(f"Ready to publish Stories for @{account}. Copy this pairing code into Distragram:")
        print(code, flush=True)
        print("Keep this window open while publishing. Press Control-C to stop.", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
