import urllib.request
import json
import uuid

url = "http://192.168.3.135:1234/api/v1/message/text?password=Lyh0136830594%3D"
body = {
    "chatGuid": "iMessage;-;+8613817754078",
    "message": "[Doctor] BB API test",
    "method": "apple-script",
    "tempGuid": "temp-" + str(uuid.uuid4())
}
data = json.dumps(body).encode("utf-8")
req = urllib.request.Request(url, data=data, method="POST")
req.add_header("Content-Type", "application/json")

try:
    resp = urllib.request.urlopen(req, timeout=15)
    print("Status:", resp.status)
    print("Body:", resp.read().decode()[:500])
except urllib.error.HTTPError as e:
    print("HTTP Error:", e.code)
    print("Body:", e.read().decode()[:500])
except Exception as e:
    print("Error:", e)
