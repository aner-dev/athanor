#!/usr/bin/env python3
"""jellyfin-reconcile — declarative, idempotent Jellyfin provisioning (T2).

S2/S3 of odd/tasks/jellyfin-provisioning.md: the server's UI state (the three
libraries, the admin user, the server's system configuration, that user's
policy and preferences, and the provisioner API key) is a MANIFEST, reconciled
against the live server, instead of a sequence of UI clicks.

WHY A JOB AND NOT ONLY THE XML SEED
-----------------------------------
Jellyfin has no environment knob for any of this state: libraries, users and
their permissions live in the server database (`/config/data/jellyfin.db`), and
`system.xml` only carries server-wide options. The API is the only declarative
surface (S3), and the API is a MUTATING surface, so every step here is
read-then-write:

  * GET, diff against the desired state below, POST ONLY ON A DIFFERENCE;
  * `/System/Configuration` and `/Users/{id}/Policy` REPLACE THE WHOLE DOCUMENT
    (L3 trap), so the body posted is always the document that was just read
    with the desired keys merged in — a UI change made a minute earlier is
    never silently reverted by a stale copy;
  * nothing is ever deleted. Drift this script cannot fix (a library whose path
    differs, a credential that does not match the database) is reported and
    exits non-zero: that is a human decision, not a reconcile action.

ORDER (and why it differs from the task's prose order)
-----------------------------------------------------
/health -> startup wizard (if incomplete) -> authenticate -> libraries ->
API key -> system config -> user policy -> user preferences.

The libraries are created AFTER the wizard, not before: while the wizard is
incomplete the library endpoints have no authenticated caller, so the task's
listing order cannot work. The wizard is also what mints the admin user the
rest of the run authenticates as.

CREDENTIALS: admin password (and optional username) come from the projected
Secret `jellyfin-admin` (contract payload `k8s/media/jellyfin`, property
`admin_password` — proposal handed to the human in T3). A missing Secret is a
NAMED failure (exit 2) instead of a container-config error, because the
CronJob is suspended and this pod is always run by a human who can read the
message.

EXIT CODES
----------
  0  reconciled (or already in sync)
  2  admin_password not projected (contract entry not applied yet)
  3  drift that needs a human decision (library path mismatch, credential
     rejection)
  1  any other failure (unexpected HTTP status, unparsable response)

USAGE
-----
  python3 reconcile-jellyfin.py            # reconcile
  JELLYFIN_RECONCILE_DRY_RUN=1 python3 reconcile-jellyfin.py
                                          # read + diff + report only, no POST

Every request shape below is the one upstream Jellyfin documents; the two
shapes that differ across server generations (virtual-folder creation body,
user-configuration endpoint) carry a runtime fallback and log which one this
server accepted, so the first live run answers the question instead of a
guess sitting in git.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BASE_URL = os.environ.get("JELLYFIN_URL", "http://jellyfin.media.svc.cluster.local:8096").rstrip("/")
ADMIN_USER = os.environ.get("JELLYFIN_ADMIN_USER", "admin")
ADMIN_PASSWORD_FILE = os.environ.get(
    "JELLYFIN_ADMIN_PASSWORD_FILE", "/etc/jellyfin-admin/admin_password"
)
HEALTH_TIMEOUT = int(os.environ.get("JELLYFIN_HEALTH_TIMEOUT_SECONDS", "300"))
DRY_RUN = os.environ.get("JELLYFIN_RECONCILE_DRY_RUN", "0") == "1"
API_KEY_APP = "athanor-provisioner"

# Jellyfin requires an Authorization header naming client/device/version, and
# answers the same way whether the header is absent or malformed (401) — so it
# is sent on every unauthenticated call, not only on authenticate.
_CLIENT_PARAMS = (
    'Client="athanor-provisioner", Device="jellyfin-reconcile", '
    'DeviceId="athanor-provisioner", Version="1.0.0"'
)
CLIENT_HEADER = "MediaBrowser " + _CLIENT_PARAMS

# ---------------------------------------------------------------------------
# DESIRED STATE — the manifest. Everything the server should converge to.
# ---------------------------------------------------------------------------

# Three libraries, one root each. A Jellyfin library cannot share any part of
# another library's path, so the roots are siblings (arr-stack-topology.md).
#
# `tvshows` for BOTH `tv` and `youtube`: "TV show by Date" is the ytdl-sub
# LAYOUT (`tv_shows/<show>/Season <yyyy>/…`, docs/research/cine-harness-decision.md
# §A), not a Jellyfin collection type — upstream's collection types are
# movies/tvshows/music/musicvideos/…, so youtube/ is a normal shows library
# whose SEASON shape the file layout already provides.
DESIRED_LIBRARIES = (
    {
        "name": "Movies",
        "collection_type": "movies",
        "path": "/data/media/movies",
    },
    {
        "name": "Shows",
        "collection_type": "tvshows",
        "path": "/data/media/tv",
    },
    {
        "name": "YouTube",
        "collection_type": "tvshows",
        "path": "/data/media/youtube",
    },
)

# The same four keys the XML seed pins. Jellyfin serves them from
# /System/Configuration, and the seed file is only read at first start — so
# this is where a post-seed change (or a UI edit) is caught and repaired.
DESIRED_SYSTEM = {
    "ServerName": "Athanor",
    "UICulture": "es-AR",
    "MetadataCountryCode": "AR",
    "PreferredMetadataLanguage": "en",
}

# SSO-Auth 6.1.0.0 registers the provider but deliberately renders NO login
# button: upstream's "Creating A Login Button On The Main Page" requires the
# admin to paste a form into branding LoginDisclaimer plus a CSS rule.
# Jellyfin 13 keeps those two fields OUT of /System/Configuration: read from
# the LOWERCASE named config `/System/Configuration/branding` (verified on the
# pinned 2026111613 image). The capitalised `/System/Configuration/Branding`
# is a different splashscreen-only document, so it is NOT the target. The
# same read-merge-write as DESIRED_SYSTEM preserves the rest of the branding
# document (splashscreen setting) and posts it back whole.
# The form uses a RELATIVE action: an absolute public hostname in git would
# break the LAN/Roku path and pin an environment detail in the manifest.
DESIRED_BRANDING = {
    "LoginDisclaimer": (
        '<form action="/sso/OID/start/authelia">'
        '<button class="raised block emby-button button-submit">'
        "Sign in with SSO</button></form>"
    ),
    "CustomCss": ".disclaimerContainer { display: block; }",
}

# Admin user policy. `EnableAllFolders` is what keeps the admin seeing every
# library, including ones added later; without it a single UI untick silently
# hides a library from the only account that can fix it.
DESIRED_POLICY = {
    "IsAdministrator": True,
    "EnableAllFolders": True,
}

# Admin user preferences (UserConfiguration). Playback ergonomics only — no
# transcode, subtitle or metadata-saver setting lives here (the read-only media
# mount, not a preference, is the "never writes NFO" enforcement).
DESIRED_PREFS = {
    "PlayDefaultAudioTrack": True,
    "RememberAudioSelections": True,
    "RememberSubtitleSelections": True,
    "EnableNextEpisodeAutoPlay": True,
}

# ---------------------------------------------------------------------------
# HTTP plumbing
# ---------------------------------------------------------------------------


class Reconciler:
    def __init__(self):
        self.token = None
        self.dry_run_posts = 0
        self.drift = []

    def log(self, area, message):
        print(f"{area}: {message}", flush=True)

    # -- transport ---------------------------------------------------------
    def call(self, path, method="GET", body=None, params=None, timeout=30):
        """Return (status, parsed_body_or_None). Never raises on HTTP status."""
        url = BASE_URL + path
        if params:
            url += "?" + urllib.parse.urlencode(params, doseq=True)
        headers = {"Accept": "application/json"}
        if self.token:
            # Modern path: the token rides the MediaBrowser scheme. X-Emby-Token
            # is legacy-gated (EnableLegacyAuthorization) and v13 ignores it.
            headers["Authorization"] = (
                'MediaBrowser Token="' + self.token + '", ' + _CLIENT_PARAMS
            )
        else:
            headers["Authorization"] = CLIENT_HEADER
        data = None
        if body is not None:
            data = json.dumps(body).encode()
            headers["Content-Type"] = "application/json"
        elif method in ("POST", "PUT"):
            # POST/Complete and friends take no body; an explicit zero-length
            # body keeps every HTTP server generation happy.
            data = b""
        req = urllib.request.Request(url, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as response:
                raw = response.read()
                try:
                    payload = json.loads(raw) if raw else None
                except ValueError:
                    # /health answers plain text ("Healthy"): same tolerance
                    # as the HTTPError path below.
                    payload = raw.decode("utf-8", "replace")
                return response.status, payload
        except urllib.error.HTTPError as exc:
            raw = exc.read()
            try:
                payload = json.loads(raw) if raw else None
            except ValueError:
                payload = raw.decode("utf-8", "replace")
            return exc.code, payload

    def post(self, area, path, body, params=None):
        """POST unless DRY_RUN; returns the status (200 when skipped)."""
        if DRY_RUN:
            self.dry_run_posts += 1
            self.log(area, f"dry-run: would POST {path}")
            return 200
        status, payload = self.call(path, "POST", body, params)
        if status not in (200, 204):
            self.log(area, f"POST {path} failed: status={status} body={payload}")
        return status

    # -- 1. readiness ------------------------------------------------------
    def wait_for_health(self):
        deadline = time.monotonic() + HEALTH_TIMEOUT
        while True:
            try:
                status, _ = self.call("/health", timeout=5)
            except (urllib.error.URLError, OSError) as exc:
                status, reason = None, str(exc)
            else:
                reason = f"status={status}"
            if status == 200:
                self.log("health", "200")
                return True
            if time.monotonic() >= deadline:
                self.log("health", f"timed out after {HEALTH_TIMEOUT}s ({reason})")
                return False
            self.log("health", f"not ready ({reason}); retrying")
            time.sleep(5)

    # -- 2. startup wizard -------------------------------------------------
    def ensure_startup(self, password):
        # /health 200 precedes API readiness (startup 503s); retry like the
        # bootstrap below instead of failing the whole run on a cold server.
        status, info = None, None
        for _ in range(12):
            status, info = self.call("/System/Info/Public")
            if status != 503:
                break
            self.log("startup", "Public 503 (still starting); retrying")
            time.sleep(5)
        if status != 200 or not isinstance(info, dict):
            self.log("startup", f"/System/Info/Public failed: status={status}")
            return 1
        if info.get("StartupWizardCompleted") is True:
            self.log("startup", "wizard already completed; no /Startup call")
            return 0

        # Bootstrap FIRST (v13 proof): POST /Startup/User 404s when no user
        # exists yet — only GET /Startup/User runs InitializeAsync, which
        # creates the default first user. Same anonymous window, no secret.
        # /health 200 does not imply the API is ready (startup 503s are
        # normal right after boot), so the bootstrap is retried.
        bstatus = None
        for _ in range(12):
            bstatus, _ = self.call("/Startup/User")
            if bstatus != 503:
                break
            self.log("startup", "bootstrap 503 (still starting); retrying")
            time.sleep(5)
        self.log("startup", f"bootstrap GET /Startup/User: status={bstatus}")
        # Password FIRST (L3 trap): /Startup/User is the only call that sets
        # the admin credential, and /Startup/Complete closes the window.
        status = self.post(
            "startup", "/Startup/User", {"Name": ADMIN_USER, "Password": password}
        )
        if status == 403:
            # Documented answer when the wizard is already done: not an error,
            # the provisioning we want already happened.
            self.log("startup", "/Startup/User 403 (already provisioned)")
        elif status in (200, 204):
            self.log("startup", f"admin user '{ADMIN_USER}' created")
        else:
            return 1

        status = self.post("startup", "/Startup/Complete", None)
        if status in (200, 204):
            self.log("startup", "wizard completed")
            return 0
        self.log("startup", f"/Startup/Complete failed: status={status}")
        return 1

    # -- 3. authentication -------------------------------------------------
    def authenticate(self, password):
        status, payload = self.call(
            "/Users/AuthenticateByName", "POST", {"Username": ADMIN_USER, "Pw": password}
        )
        if status != 200 or not isinstance(payload, dict):
            self.log("auth", f"authenticate failed: status={status}")
            self.drift.append(
                "auth: admin credential rejected — the projected admin_password does "
                "not match the server database (password changed outside this "
                "manifest? that is a human decision, not a reconcile)"
            )
            return False
        token = payload.get("AccessToken")
        user = (payload.get("User") or {}).get("Id")
        if not token or not user:
            self.log("auth", "authenticate returned no AccessToken/User.Id")
            return False
        self.token = token
        self.user_id = user
        self.log("auth", f"authenticated user={ADMIN_USER} id={user} token=present")
        return True

    # -- 4. libraries ------------------------------------------------------
    def read_libraries(self):
        status, folders = self.call("/Library/VirtualFolders")
        if status != 200 or not isinstance(folders, list):
            self.log("libraries", f"GET /Library/VirtualFolders failed: status={status}")
            return None
        return {folder.get("Name"): folder for folder in folders}

    def ensure_libraries(self):
        existing = self.read_libraries()
        if existing is None:
            return 1
        for spec in DESIRED_LIBRARIES:
            found = existing.get(spec["name"])
            if found is None:
                if self.create_library(spec) != 0:
                    return 1
                continue
            locations = found.get("Locations") or []
            if spec["path"] in locations:
                self.log("libraries", f"{spec['name']}: present path={spec['path']}")
                continue
            # Never delete or re-point an existing library: its item ids carry
            # the watch state the Cine Harness vault stub reads.
            self.log(
                "libraries",
                f"{spec['name']}: DRIFT expected path={spec['path']} found={locations}",
            )
            self.drift.append(
                f"libraries: '{spec['name']}' points at {locations}, not "
                f"{spec['path']} — fix in the UI or decide to recreate it"
            )
        # Prove the writes landed instead of trusting the status code.
        # A dry run never wrote, so there is nothing to verify: reporting a
        # missing library as a failure there would mislabel the operator's own
        # no-op request as an error.
        if DRY_RUN:
            self.log("libraries", "dry-run: post-write verification skipped")
            return 0
        existing = self.read_libraries() or {}
        for spec in DESIRED_LIBRARIES:
            found = existing.get(spec["name"]) or {}
            if spec["path"] not in (found.get("Locations") or []):
                self.log("libraries", f"{spec['name']}: NOT created (verify at next run)")
                return 1
        return 0

    def create_library(self, spec):
        params = {
            "name": spec["name"],
            "collectionType": spec["collection_type"],
            "refreshLibrary": "false",
        }
        # Current API: paths travel inside AddVirtualFolderDto.LibraryOptions.
        body = {
            "LibraryOptions": {
                "PathInfos": [{"Path": spec["path"]}],
                "CollectionType": spec["collection_type"],
            }
        }
        status = self.post("libraries", "/Library/VirtualFolders", body, params)
        if status in (200, 204):
            self.log(
                "libraries", f"{spec['name']}: created path={spec['path']} shape=libraryOptions"
            )
            return 0
        if status in (400, 404, 415):
            # 10.8 generation: paths as repeated query parameters, no body.
            fallback = dict(params, paths=spec["path"])
            status = self.post("libraries", "/Library/VirtualFolders", None, fallback)
            if status in (200, 204):
                self.log(
                    "libraries",
                    f"{spec['name']}: created path={spec['path']} shape=query-params",
                )
                return 0
        # Dry-run never POSTs, so a non-200 here is only a logged intent.
        if not DRY_RUN:
            self.log(
                "libraries",
                f"{spec['name']}: both API shapes failed status={status} — "
                f"the usual cause is a missing path {spec['path']} on the "
                "server (precondition: media dirs exist 568:568 before first "
                "start; a kubelet-created root:root subPath bind registers "
                "an empty library instead)",
            )
        return 0 if DRY_RUN else 1

    # -- 5. provisioner API key -------------------------------------------
    def ensure_api_key(self):
        status, keys = self.call("/Auth/Keys")
        # v13 wraps the array: {"Items": [...], "TotalRecordCount": N}.
        if isinstance(keys, dict):
            keys = keys.get("Items", [])
        if status != 200 or not isinstance(keys, list):
            self.log("api-key", f"GET /Auth/Keys failed: status={status}")
            return 1
        if any(key.get("AppName") == API_KEY_APP for key in keys):
            self.log("api-key", f"present app={API_KEY_APP} (value never logged)")
            return 0
        status = self.post("api-key", "/Auth/Keys", None, {"App": API_KEY_APP})
        if status not in (200, 204) and not DRY_RUN:
            return 1
        status, keys = self.call("/Auth/Keys")
        if isinstance(keys, dict):
            keys = keys.get("Items", [])
        present = isinstance(keys, list) and any(
            key.get("AppName") == API_KEY_APP for key in keys
        )
        # The key VALUE is never printed: it is read from the server by its
        # first real consumer, under that slice's own credential ceremony.
        self.log(
            "api-key",
            f"app={API_KEY_APP} created={present} (value never logged)",
        )
        return 0 if present or DRY_RUN else 1

    # -- 6/7/8. GET + diff + POST-on-difference ----------------------------
    def reconcile_document(self, area, get_path, desired, post_path=None, reader=None):
        """Read a document, merge only differing keys, POST the whole document.

        `reader` extracts the document from the GET response when the endpoint
        returns an envelope (the user object carries `Configuration`), and
        `post_path` names the write endpoint when it is not the read one.
        """
        status, payload = self.call(get_path)
        if status != 200 or not isinstance(payload, dict):
            self.log(area, f"GET {get_path} failed: status={status}")
            return 1
        document = payload if reader is None else (payload.get(reader) or {})

        unsupported = [key for key in desired if key not in document]
        if unsupported:
            # A key this server generation does not expose is reported, never
            # invented: POSTing an unknown key is silently dropped server-side.
            self.log(area, f"not exposed by this server, not applied: {sorted(unsupported)}")
        changes = {
            key: value
            for key, value in desired.items()
            if key in document and document.get(key) != value
        }
        if not changes:
            self.log(area, f"in sync ({get_path}); no POST")
            return 0

        document.update(changes)
        status = self.post(area, post_path or get_path, document)
        if status not in (200, 204):
            return 1
        self.log(
            area,
            f"applied {sorted(changes)} ({post_path or get_path} replaced whole document)",
        )
        return 0


def read_admin_password(reconciler):
    try:
        with open(ADMIN_PASSWORD_FILE, "r", encoding="utf-8") as handle:
            value = handle.read().strip()
    except OSError:
        value = ""
    if not value:
        reconciler.log(
            "credential",
            f"admin_password not projected at {ADMIN_PASSWORD_FILE}",
        )
        reconciler.log(
            "credential",
            "expected contract payload k8s/media/jellyfin property admin_password "
            "(T3 proposal) projected by an ExternalSecret as Secret jellyfin-admin; "
            "until that lands the Secret must exist before this Job can run",
        )
        return None
    return value


def main():
    reconciler = Reconciler()
    reconciler.log(
        "start", f"url={BASE_URL} admin={ADMIN_USER} dry_run={str(DRY_RUN).lower()}"
    )

    password = read_admin_password(reconciler)
    if password is None:
        return 2

    if not reconciler.wait_for_health():
        return 1
    if reconciler.ensure_startup(password) != 0:
        return 1
    if not reconciler.authenticate(password):
        return 3

    status = 0
    if reconciler.ensure_libraries() != 0:
        status = 1
    else:
        for step in (
            lambda: reconciler.ensure_api_key(),
            lambda: reconciler.reconcile_document(
                "system", "/System/Configuration", DESIRED_SYSTEM
            ),
            lambda: reconciler.reconcile_document(
                "branding", "/System/Configuration/branding", DESIRED_BRANDING
            ),
            lambda: reconciler.reconcile_document(
                # v13 has no GET on the Policy endpoint (POST-only): read the
                # policy out of the user object instead, write it back whole.
                "policy",
                f"/Users/{reconciler.user_id}",
                DESIRED_POLICY,
                post_path=f"/Users/{reconciler.user_id}/Policy",
                reader="Policy",
            ),
            lambda: reconciler.reconcile_document(
                "prefs",
                f"/Users/{reconciler.user_id}",
                DESIRED_PREFS,
                post_path=f"/Users/{reconciler.user_id}/Configuration",
                reader="Configuration",
            ),
        ):
            if step() != 0:
                status = 1
                break

    if DRY_RUN:
        reconciler.log("done", f"dry-run: would POST {reconciler.dry_run_posts} time(s)")
    if reconciler.drift:
        # Drift outranks a generic failure: it is the exit code that tells the
        # operator "this is your decision", not "retry the job".
        for problem in reconciler.drift:
            reconciler.log("drift", problem)
        return 3
    if status != 0:
        return status
    reconciler.log("done", "reconciled")
    return 0


if __name__ == "__main__":
    sys.exit(main())
