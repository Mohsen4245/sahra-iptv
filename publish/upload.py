"""Upload a signed AAB to one Google Play testing track (never production)."""
import hashlib, json, os, sys, urllib.request, urllib.error

req = json.load(open("publish/request.json", encoding="utf-8"))
aab, token = sys.argv[1], os.environ["PLAY_TOKEN"]
track = req["track"]
if track == "production":
    sys.exit("refusing: production is not allowed here")
data = open(aab, "rb").read()
if hashlib.sha256(data).hexdigest() != req["sha256"]:
    sys.exit("refusing: AAB does not match the approved sha256")
BASE = "https://androidpublisher.googleapis.com"
APP = f"/androidpublisher/v3/applications/{req['package']}"

def call(method, path, body=None, ctype="application/json"):
    if body is not None and not isinstance(body, bytes):
        body = json.dumps(body).encode()
    r = urllib.request.Request(BASE + path, data=body if body is not None else (b"" if method == "POST" else None),
        method=method, headers={"Authorization": f"Bearer {token}", "Content-Type": ctype})
    try:
        with urllib.request.urlopen(r, timeout=600) as f:
            return json.loads(f.read() or b"{}")
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {path} -> HTTP {e.code}\n{e.read().decode()}")

edit = call("POST", APP + "/edits", {})["id"]
tracks = call("GET", f"{APP}/edits/{edit}/tracks").get("tracks", [])
for t in tracks:
    print("before:", t["track"], [(r.get("status"), r.get("versionCodes")) for r in t.get("releases", [])])
if track not in [t["track"] for t in tracks]:
    sys.exit(f"track {track} not found")
b = call("POST", f"/upload{APP}/edits/{edit}/bundles?uploadType=media", data, "application/octet-stream")
print("uploaded versionCode", b["versionCode"])
if b["versionCode"] != req["versionCode"]:
    sys.exit("unexpected versionCode")
call("PUT", f"{APP}/edits/{edit}/tracks/{track}", {"track": track, "releases": [{
    "name": req["name"], "versionCodes": [str(b["versionCode"])], "status": "completed",
    "releaseNotes": [{"language": k, "text": v} for k, v in req["notes"].items()]}]})
call("POST", f"{APP}/edits/{edit}:validate")
print("validated")
print("committed", call("POST", f"{APP}/edits/{edit}:commit"))
