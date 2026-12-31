#!/usr/bin/env python3
"""Talks to App Store Connect for the TestFlight workflow.

  app_store.py register   Register the app IDs and print the team ID to $GITHUB_OUTPUT
  app_store.py check      Fail early if the app has not been created yet
  app_store.py listing    Fill in empty listing fields and upload screenshots

Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY in the environment. Never submits for review, and never
replaces text or screenshots that are already there, unless they are an exact earlier version of the description
in docs/app-store.md or of a screenshot in docs/app-store.
"""
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

API = os.environ.get("ASC_API", "https://api.appstoreconnect.apple.com")
APP_ID = "com.gokulmuralidharan.gym"
BUNDLES = {APP_ID: ("GymAI", ["HEALTHKIT"]), APP_ID + ".widgets": ("GymAI Widgets", [])}
DOCS = pathlib.Path(__file__).resolve().parent.parent / "docs"


def token():
    import jwt
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY"].strip() + "\n", algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip()})


def call(method, path, body=None):
    request = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            text = response.read()
            return json.loads(text) if text else {}
    except urllib.error.HTTPError as error:
        try:
            details = "; ".join(e.get("detail") or e.get("title", "") for e in json.loads(error.read())["errors"])
        except (ValueError, KeyError):
            details = "no details"
        hint = " Check the three secrets, and that the key has Admin access." if error.code in (401, 403) else ""
        sys.exit(f"::error::App Store Connect said {error.code} to {method} {path.split('?')[0]}: {details}{hint}")


def item(kind, attributes=None, relationships=None, id=None):
    data = {"type": kind}
    if id: data["id"] = id
    if attributes: data["attributes"] = attributes
    if relationships:
        data["relationships"] = {name: {"data": {"type": t, "id": i}} for name, (t, i) in relationships.items()}
    return {"data": data}


def register():
    team = None
    for identifier, (name, capabilities) in BUNDLES.items():
        # The filter also matches longer identifiers, so compare exactly.
        found = [b for b in call("GET", f"/v1/bundleIds?filter[identifier]={identifier}&limit=200")["data"]
                 if b["attributes"]["identifier"] == identifier]
        bundle = found[0] if found else call("POST", "/v1/bundleIds", item(
            "bundleIds", {"identifier": identifier, "name": name, "platform": "IOS"}))["data"]
        print(f"{identifier}: {'already registered' if found else 'registered'}")
        team = team or bundle["attributes"]["seedId"]
        have = {c["attributes"]["capabilityType"] for c in call("GET", f"/v1/bundleIds/{bundle['id']}/bundleIdCapabilities")["data"]}
        for capability in capabilities:
            if capability not in have:
                call("POST", "/v1/bundleIdCapabilities", item("bundleIdCapabilities", {"capabilityType": capability},
                                                              {"bundleId": ("bundleIds", bundle["id"])}))
                print(f"  turned on {capability}")
    print(f"::add-mask::{team}")
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        output.write(f"team={team}\n")


def app():
    apps = [a for a in call("GET", f"/v1/apps?filter[bundleId]={APP_ID}")["data"] if a["attributes"]["bundleId"] == APP_ID]
    if not apps:
        sys.exit("::error::The app IDs are ready, but the app does not exist yet. In App Store Connect choose Apps, +, New App, "
                 f"pick {APP_ID}, then run this again.")
    return apps[0]


def listing_text(text=None):
    """Reads the listing from docs/app-store.md, so there is one copy of the words."""
    text = text or (DOCS / "app-store.md").read_text()
    def row(name): return re.search(rf"^\| {re.escape(name)} \| `?(.*?)`? \|$", text, re.M)[1]
    def quote(name):
        block = re.search(rf"^\*\*{re.escape(name)}\*\*\n\n((?:>.*\n?)+)", text, re.M)[1]
        return "\n".join(line[1:].removeprefix(" ") for line in block.strip().split("\n"))
    return {"subtitle": row("Subtitle"), "keywords": row("Keywords"), "supportUrl": row("Support URL"), "privacyPolicyUrl": row("Privacy policy URL"),
            "promotionalText": quote("Promotional text"), "description": quote("Description"), "notes": quote("Notes for the reviewer")}


def fill(kind, record, wanted):
    """Sets only the fields that are still empty."""
    empty = {k: v for k, v in wanted.items() if not record["attributes"].get(k)}
    if empty:
        call("PATCH", f"/v1/{kind}/{record['id']}", item(kind, empty, id=record["id"]))
    print(f"{kind}: filled {', '.join(empty) or 'nothing, already complete'}")


def update_description(record, wanted):
    """Replaces our own earlier description. Text that someone wrote in App Store Connect stays."""
    def plain(text): return " ".join((text or "").split())
    live = plain(record["attributes"].get("description"))
    if not live or live == plain(wanted): return print("description: up to date")
    git = ["git", "-C", str(DOCS.parent)]
    commits = subprocess.run([*git, "log", "--format=%H", "--", "docs/app-store.md"], capture_output=True, text=True, check=True).stdout.split()
    for commit in commits:
        old = subprocess.run([*git, "show", f"{commit}:docs/app-store.md"], capture_output=True, text=True, check=True).stdout
        if plain(listing_text(old)["description"]) == live:
            call("PATCH", f"/v1/appStoreVersionLocalizations/{record['id']}", item("appStoreVersionLocalizations", {"description": wanted}, id=record["id"]))
            return print("description: updated")
    print("::warning::The description in App Store Connect was edited by hand, so it was left alone. The new one is in docs/app-store.md.")


def listing():
    text, this = listing_text(), app()["id"]
    editable = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    versions = [v for v in call("GET", f"/v1/apps/{this}/appStoreVersions?filter[platform]=IOS")["data"]
                if v["attributes"]["appStoreState"] in editable]
    if not versions: sys.exit("::error::There is no version open for editing in App Store Connect.")
    version = versions[0]

    for words in call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]:
        fill("appStoreVersionLocalizations", words, {k: text[k] for k in ("description", "keywords", "promotionalText", "supportUrl")})
        update_description(words, text["description"])
        screenshots(words["id"])

    for info in call("GET", f"/v1/apps/{this}/appInfos")["data"]:
        if info["attributes"].get("appStoreState") not in editable: continue
        for words in call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations")["data"]:
            fill("appInfoLocalizations", words, {k: text[k] for k in ("subtitle", "privacyPolicyUrl")})
        call("PATCH", f"/v1/appInfos/{info['id']}", item("appInfos", relationships={"primaryCategory": ("appCategories", "HEALTH_AND_FITNESS")}, id=info["id"]))

    review = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail").get("data")
    if review: fill("appStoreReviewDetails", review, {"notes": text["notes"]})
    else:
        call("POST", "/v1/appStoreReviewDetails", item("appStoreReviewDetails", {"notes": text["notes"], "demoAccountRequired": False},
                                                       {"appStoreVersion": ("appStoreVersions", version["id"])}))
    print("Listing ready. Nothing was submitted for review.")


def earlier_screenshots(name):
    """Checksums of every version of one of our own screenshots."""
    git, path = ["git", "-C", str(DOCS.parent)], f"docs/app-store/{name}"
    commits = subprocess.run([*git, "log", "--format=%H", "--", path], capture_output=True, text=True, check=True).stdout.split()
    return {hashlib.md5(subprocess.run([*git, "show", f"{c}:{path}"], capture_output=True, check=True).stdout).hexdigest() for c in commits}


def screenshots(words):
    # Apple files 6.9 inch screenshots under its 6.7 inch name.
    size = "APP_IPHONE_67"
    sets = [s for s in call("GET", f"/v1/appStoreVersionLocalizations/{words}/appScreenshotSets")["data"]
            if s["attributes"]["screenshotDisplayType"] == size]
    group = sets[0] if sets else call("POST", "/v1/appScreenshotSets", item(
        "appScreenshotSets", {"screenshotDisplayType": size}, {"appStoreVersionLocalization": ("appStoreVersionLocalizations", words)}))["data"]
    present = {s["attributes"]["fileName"]: s for s in call("GET", f"/v1/appScreenshotSets/{group['id']}/appScreenshots")["data"]}
    for path in sorted((DOCS / "app-store").glob("*.jpg")):
        data = path.read_bytes()
        if old := present.get(path.name):
            live = old["attributes"].get("sourceFileChecksum")
            if live == hashlib.md5(data).hexdigest(): continue
            if live not in earlier_screenshots(path.name):
                print(f"::warning::{path.name} in App Store Connect is not one of ours, so it was left alone.")
                continue
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
        shot = call("POST", "/v1/appScreenshots", item("appScreenshots", {"fileName": path.name, "fileSize": len(data)},
                                                       {"appScreenshotSet": ("appScreenshotSets", group["id"])}))["data"]
        for part in shot["attributes"]["uploadOperations"]:
            chunk = data[part["offset"]:part["offset"] + part["length"]]
            urllib.request.urlopen(urllib.request.Request(part["url"], method=part["method"], data=chunk,
                                                          headers={h["name"]: h["value"] for h in part["requestHeaders"]}), timeout=120).close()
        call("PATCH", f"/v1/appScreenshots/{shot['id']}", item(
            "appScreenshots", {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}, id=shot["id"]))
        print(f"uploaded {path.name}")


if __name__ == "__main__":
    {"register": register, "check": app, "listing": listing}[sys.argv[1]]()
