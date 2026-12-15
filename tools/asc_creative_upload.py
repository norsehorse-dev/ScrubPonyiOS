#!/usr/bin/env python3
"""Upload ScrubPony's App Store "Header and Search Results" creative assets.

Reads fastlane/creative/<ascLocale>/header.png and search.png (made by
tools/creative_assets.py) and, for each locale of the editable App Store
version, uploads both to the app's asset library and places them as
PRODUCT_PAGE_HEADER_ASSET and APP_STORE_SEARCH_RESULTS_ASSET. Any existing
placement of the same type on that localization is replaced.

No third-party packages: the API token is signed with the system openssl.
Credentials come from .env in the repo root (ASC_KEY_ID, ASC_ISSUER_ID,
ASC_KEY_FILEPATH), the same file fastlane uses.

    python3 tools/asc_creative_upload.py --dry-run
    python3 tools/asc_creative_upload.py --only en-US
    python3 tools/asc_creative_upload.py
"""
import argparse, base64, json, os, re, subprocess, sys, time, urllib.error, urllib.request

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "com.norsehorse.scrubpony"
LOCALES = ["en-US", "de-DE", "es-ES", "fr-FR", "ja", "pt-BR", "ru", "zh-Hans"]
TYPES = {"header.png": "PRODUCT_PAGE_HEADER_ASSET", "search.png": "APP_STORE_SEARCH_RESULTS_ASSET"}
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def die(msg):
    print("error: " + msg, file=sys.stderr)
    sys.exit(1)


def load_env():
    env = {}
    path = os.path.join(ROOT, ".env")
    if os.path.exists(path):
        for line in open(path):
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                env[k.strip()] = v.strip().strip('"').strip("'")
    env.update({k: v for k, v in os.environ.items() if k.startswith("ASC_")})
    for k in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_FILEPATH"):
        if not env.get(k):
            die("%s missing (expected in .env)" % k)
    env["ASC_KEY_FILEPATH"] = os.path.expanduser(env["ASC_KEY_FILEPATH"])
    return env


def b64u(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def der_to_raw(der):
    # ECDSA DER (SEQUENCE of two INTEGERs) -> 64-byte r||s for ES256.
    if der[0] != 0x30:
        die("unexpected signature format from openssl")
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    out = b""
    for _ in range(2):
        if der[i] != 0x02:
            die("unexpected signature format from openssl")
        n = der[i + 1]
        v = der[i + 2:i + 2 + n].lstrip(b"\x00")
        out += v.rjust(32, b"\x00")
        i += 2 + n
    return out


_token = {"value": None, "exp": 0}


def token(env):
    now = int(time.time())
    if _token["value"] and now < _token["exp"] - 60:
        return _token["value"]
    header = {"alg": "ES256", "kid": env["ASC_KEY_ID"], "typ": "JWT"}
    payload = {"iss": env["ASC_ISSUER_ID"], "iat": now, "exp": now + 1080, "aud": "appstoreconnect-v1"}
    signing_input = (b64u(json.dumps(header, separators=(",", ":")).encode()) + "." +
                     b64u(json.dumps(payload, separators=(",", ":")).encode())).encode()
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", env["ASC_KEY_FILEPATH"]],
                         input=signing_input, capture_output=True, check=True).stdout
    _token["value"] = signing_input.decode() + "." + b64u(der_to_raw(der))
    _token["exp"] = now + 1080
    return _token["value"]


def call(env, method, path, body=None, ok=(200, 201, 204)):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + token(env))
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")
        die("%s %s -> %s\n%s" % (method, path, e.code, detail[:2000]))


def get_all(env, path):
    out, url = [], path
    while url:
        r = call(env, "GET", url)
        out += r.get("data", [])
        url = (r.get("links") or {}).get("next")
    return out


def marketing_version():
    # project.yml is the source of truth; the Xcode project is generated from it.
    yml = open(os.path.join(ROOT, "project.yml")).read()
    vs = re.findall(r'MARKETING_VERSION: "?([\d.]+)"?', yml)
    return max(vs, key=lambda v: [int(x) for x in v.split(".")])


def find_groups(env, dry):
    """Return {placementType: placementGroup or None} read from reference data."""
    r = call(env, "GET", "/v1/appAssetLibraryRefData")
    data = r.get("data")
    datum = data[0] if isinstance(data, list) else data
    attrs = datum.get("attributes", {})
    result = {}
    for ptype in TYPES.values():
        entry = next((p for p in attrs.get("placementTypes", [])
                      if ptype in (p.get("placementType"), p.get("id"), p.get("type"), p.get("name"))), None)
        if dry:
            print("refdata placementTypes entry for %s:\n%s" % (ptype, json.dumps(entry, indent=1)[:1500]))
        group = None
        if entry:
            for m in entry.get("specMappings", []) or []:
                g = m.get("placementGroup") or m.get("groupId") or m.get("placementProfileGroup")
                if g and ("IPHONE" in g or "IOS" in g or "UNIVERSAL" in g or "DEFAULT" in g):
                    group = g
                    break
            if group is None:
                for m in entry.get("specMappings", []) or []:
                    group = m.get("placementGroup") or m.get("groupId") or m.get("placementProfileGroup")
                    if group:
                        break
        result[ptype] = group
    return result


def find_existing(env, library_id, ref_name, size):
    """An already-uploaded image with this reference name. Reference names are
    unique per library, so a re-run reuses it if the file is the same size,
    and otherwise uploads under a new, timestamped name."""
    q = urllib.request.quote(ref_name)
    for img in get_all(env, "/v1/appAssetLibraries/%s/images?filter[referenceName]=%s" % (library_id, q)):
        a = img["attributes"]
        if a.get("referenceName") != ref_name:
            continue
        if a.get("fileSize") == size and a.get("state") in ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW",
                                                              "WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"):
            return img["id"], ref_name
        return None, "%s %s" % (ref_name, time.strftime("%Y%m%d-%H%M%S"))
    return None, ref_name


def upload_image(env, library_id, path, ref_name):
    size = os.path.getsize(path)
    existing, ref_name = find_existing(env, library_id, ref_name, size)
    if existing:
        return existing, True
    r = call(env, "POST", "/v1/appAssetLibraryImages", {"data": {
        "type": "appAssetLibraryImages",
        "attributes": {"fileName": os.path.basename(path), "fileSize": size,
                       "category": "CREATIVE_ASSETS", "referenceName": ref_name},
        "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": library_id}}}}})
    img = r["data"]
    blob = open(path, "rb").read()
    for op in img["attributes"]["uploadOperations"]:
        part = blob[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=part, method=op["method"])
        for h in op.get("requestHeaders") or []:
            req.add_header(h["name"], h["value"])
        with urllib.request.urlopen(req, timeout=300):
            pass
    call(env, "PATCH", "/v1/appAssetLibraryImages/" + img["id"], {"data": {
        "type": "appAssetLibraryImages", "id": img["id"], "attributes": {"uploaded": True}}})
    for _ in range(90):
        st = call(env, "GET", "/v1/appAssetLibraryImages/" + img["id"])["data"]["attributes"]
        if st["state"] == "PREPARE_FOR_SUBMISSION":
            return img["id"], False
        if st["state"] == "FAILED":
            die("%s failed processing: %s" % (path, st.get("stateDetails")))
        time.sleep(5)
    die("%s still processing after 7.5 minutes" % path)


def place(env, loc_id, image_id, ptype, group):
    existing = get_all(env, "/v1/appStoreVersionLocalizations/%s/placements?filter[placementType]=%s&include=image" % (loc_id, ptype))
    if any(((p.get("relationships") or {}).get("image") or {}).get("data", {}) .get("id") == image_id for p in existing):
        return None
    for p in existing:
        call(env, "DELETE", "/v1/appAssetLibraryPlacements/" + p["id"])
    attrs = {"placementType": ptype}
    if group:
        attrs["placementGroup"] = group
    call(env, "POST", "/v1/appAssetLibraryPlacements", {"data": {
        "type": "appAssetLibraryPlacements", "attributes": attrs,
        "relationships": {
            "image": {"data": {"type": "appAssetLibraryImages", "id": image_id}},
            "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}}})
    return len(existing)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--version", default=None, help="App Store version string (default: MARKETING_VERSION)")
    ap.add_argument("--only", action="append", help="ASC locale, repeatable (default: all eight)")
    ap.add_argument("--dry-run", action="store_true", help="look everything up, upload nothing")
    a = ap.parse_args()
    env = load_env()
    version = a.version or marketing_version()
    locales = a.only or LOCALES
    for l in locales:
        if l not in LOCALES:
            die("unknown locale %s" % l)
        for f in TYPES:
            p = os.path.join(ROOT, "fastlane", "creative", l, f)
            if not os.path.exists(p):
                die("missing %s (run tools/creative_assets.py first)" % p)

    apps = call(env, "GET", "/v1/apps?filter[bundleId]=%s" % BUNDLE_ID)["data"]
    if not apps:
        die("no app with bundle id " + BUNDLE_ID)
    app_id = apps[0]["id"]
    versions = call(env, "GET", "/v1/apps/%s/appStoreVersions?filter[versionString]=%s&filter[platform]=IOS" % (app_id, version))["data"]
    if not versions:
        die("no iOS App Store version %s in App Store Connect" % version)
    ver = versions[0]
    print("app %s, version %s (%s)" % (app_id, version, ver["attributes"].get("appStoreState") or ver["attributes"].get("appVersionState")))
    locs = {d["attributes"]["locale"]: d["id"] for d in get_all(env, "/v1/appStoreVersions/%s/appStoreVersionLocalizations" % ver["id"])}
    missing = [l for l in locales if l not in locs]
    if missing:
        die("version %s has no localization for %s" % (version, ", ".join(missing)))
    library_id = call(env, "GET", "/v1/apps/%s/assetLibrary" % app_id)["data"]["id"]
    groups = find_groups(env, a.dry_run)
    print("asset library %s; placement groups %s" % (library_id, groups))
    if a.dry_run:
        print("dry run: would upload header + search for", ", ".join(locales))
        return

    for l in locales:
        for f, ptype in TYPES.items():
            path = os.path.join(ROOT, "fastlane", "creative", l, f)
            image_id, reused = upload_image(env, library_id, path, "ScrubPony %s %s %s" % (version, l, f[:-4]))
            replaced = place(env, locs[l], image_id, ptype, groups[ptype])
            if replaced is None:
                print("%-8s %-7s already in place" % (l, f[:-4]))
            else:
                print("%-8s %-7s %s%s" % (l, f[:-4], "placed (existing upload)" if reused else "uploaded and placed",
                                          ", replaced %d" % replaced if replaced else ""))
    print("done: %d locales. Assets go to review with the version." % len(locales))


if __name__ == "__main__":
    main()
