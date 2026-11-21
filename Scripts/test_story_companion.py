from http import client
import hashlib
import json
import ssl
import tempfile
from threading import Thread
import unittest
from uuid import uuid4

from story_companion import StoryServer, configure_tls


class StoryCompanionTest(unittest.TestCase):
    def setUp(self):
        self.published = []
        self.folder = tempfile.TemporaryDirectory()
        self.server = StoryServer(("127.0.0.1", 0), "draft.account", "test-token", self.publish)
        self.pin = configure_tls(self.server, self.folder.name, "127.0.0.1")
        self.thread = Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()
        self.folder.cleanup()

    def publish(self, media):
        self.published.append((media.suffix, media.read_bytes()))
        return "story-42"

    def request(self, method, path, token="test-token", media=None, account="draft.account", media_type="image/jpeg", operation=None):
        # Check the exact leaf before sending the test bearer token, as the iPhone does.
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        context.check_hostname = False
        context.verify_mode = ssl.CERT_NONE
        connection = client.HTTPSConnection("127.0.0.1", self.server.server_port, context=context, timeout=5)
        try:
            connection.connect()
            self.assertEqual(hashlib.sha256(connection.sock.getpeercert(binary_form=True)).hexdigest(), self.pin)
            headers = {"Authorization": f"Bearer {token}", "X-Story-Account": account, "Content-Type": media_type,
                       "X-Story-Operation": str(operation or uuid4())}
            connection.request(method, path, body=media, headers=headers)
            response = connection.getresponse()
            return response.status, json.load(response)
        finally:
            connection.close()

    def test_confirms_destination_before_sending_media(self):
        self.assertEqual(self.request("GET", "/account"), (200, {"account": "draft.account"}))
        self.assertEqual(self.published, [])
        self.assertEqual(self.request("POST", "/story", account="other", media=b"image")[0], 409)
        self.assertEqual(self.published, [])
        self.assertEqual(self.request("POST", "/story", media=b"image"), (200, {"storyID": "story-42"}))
        self.assertEqual(self.published, [(".jpg", b"image")])

    def test_repeated_request_returns_the_same_story(self):
        operation = uuid4()
        for _ in range(2):
            self.assertEqual(self.request("POST", "/story", media=b"same story", operation=operation),
                             (200, {"storyID": "story-42"}))
        self.assertEqual(self.published, [(".jpg", b"same story")])

    def test_requires_pairing_and_supported_media(self):
        self.assertEqual(self.request("POST", "/story", token="wrong", media=b"image")[0], 401)
        self.assertEqual(self.request("POST", "/story", media=b"", media_type="image/jpeg")[0], 413)
        self.assertEqual(self.request("POST", "/story", media=b"image", media_type="image/png")[0], 415)
        self.assertEqual(self.published, [])
        self.assertEqual(self.request("POST", "/story", media=b"video", media_type="video/mp4")[0], 200)
        self.assertEqual(self.published, [(".mp4", b"video")])


if __name__ == "__main__":
    unittest.main()
