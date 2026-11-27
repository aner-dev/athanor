#!/usr/bin/env python3
"""Per-job CI metrics sampler for the forgejo-runner pod.

Purpose (odd/tasks/ci-job-metrics.md, T4): give every Forgejo Actions job CPU
and memory identity WITHOUT a new secret, a new Service, or a host-side actor.

How it works
  * The runner pod already mounts the host rootless podman socket
    (/run/user/1000/podman/podman.sock -- the daemon's own DOCKER_HOST), and
    the daemon runs every job as a SIBLING podman container on the host, not
    as a child of this pod.
  * This sidecar walks the libpod API, keeps only job containers
    (FORGEJO-ACTIONS-TASK-*, the runner's naming), and reads each container's
    stats endpoint.
  * CPU cores come from libpod's own per-payload `cpu` percentage
    (100 = one core), so the sampler holds NO cross-cycle state: a sidecar
    restart loses nothing.
  * Samples are pushed as OTLP/HTTP JSON gauges to the in-cluster
    otel-collector agent, which fans out to VMSingle.

Why gauges and not counters: a job container is born and destroyed, so a
cumulative counter would restart at zero and any `increase()` over it would be
fiction. Instantaneous cores are honest, and CPU-seconds per job are derived at
query time (`integrate()` over the cores gauge), which is correct for series
that only live as long as the job.

Identity: libpod's container name is the only free job key (`TASK-<id>` is the
runner's task id, kept raw for the phase-2 join against the Forgejo API). The
identity labels ride on EVERY data point, not only on the OTLP resource,
because data-point attributes are what a metrics backend keeps as series
labels regardless of how it maps resource attributes.

Emission contract (alert + dashboard depend on these names):
  forgejo_ci_job_cpu_cores                 gauge, cores used in the last window
  forgejo_ci_job_memory_working_set_bytes  gauge, usage minus inactive file cache
  forgejo_ci_job_memory_limit_bytes        gauge, cgroup limit
  forgejo_ci_job_age_seconds               gauge, unit: "s", seconds since container creation
  forgejo_ci_sampler_jobs                  gauge, job containers with a reading this cycle
  forgejo_ci_sampler_heartbeat             gauge, constant 1 (silence detector)

Job wall time is derived at query time from the age series (duration over a
per-job series), not emitted as a counter.
"""

import http.client
import json
import math
import os
import re
import signal
import socket
import ssl
import sys
import time
from datetime import datetime, timezone
from urllib.parse import urlsplit

PODMAN_SOCKET = os.environ.get("PODMAN_SOCKET", "/run/user/1000/podman/podman.sock")
OTLP_ENDPOINT = os.environ.get(
    "OTLP_ENDPOINT",
    "http://otel-collector-agents.otel-collector.svc.cluster.local:4318",
)
SAMPLE_INTERVAL_SECONDS = float(os.environ.get("SAMPLE_INTERVAL_SECONDS", "15"))
CONTAINER_PREFIX = os.environ.get("CONTAINER_PREFIX", "FORGEJO-ACTIONS-TASK-")
HTTP_TIMEOUT_SECONDS = float(os.environ.get("HTTP_TIMEOUT_SECONDS", "10"))
POD_NAME = os.environ.get("POD_NAME") or socket.gethostname()

TASK_ID_RE = re.compile(r"TASK-(\d+)")
CREATION_KEYS = ("Created", "CreatedAt", "createdAt")
# Epoch nanoseconds are ~1e18; epoch seconds stay far below 1e11 until year 5138.
EPOCH_NANOSECONDS_THRESHOLD = 1e11
SCOPE_NAME = "forgejo-ci-job-sampler"
SCOPE_VERSION = "0.1.0"

RUNNING = True


def log(message):
    sys.stderr.write("sampler: %s\n" % message)
    sys.stderr.flush()


class UnixHTTPConnection(http.client.HTTPConnection):
    """HTTP over a unix domain socket (the libpod API is socket-only)."""

    def __init__(self, socket_path, timeout=HTTP_TIMEOUT_SECONDS):
        super().__init__("localhost", timeout=timeout)
        self.socket_path = socket_path

    def connect(self):
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(self.timeout)
        sock.connect(self.socket_path)
        self.sock = sock


class PodmanClient:
    def __init__(self, socket_path, timeout=HTTP_TIMEOUT_SECONDS):
        self.socket_path = socket_path
        self.timeout = timeout

    def get(self, path):
        conn = UnixHTTPConnection(self.socket_path, self.timeout)
        try:
            conn.request("GET", path, headers={"Host": "podman"})
            response = conn.getresponse()
            body = response.read()
            if response.status != 200:
                raise RuntimeError(
                    "podman API %s -> HTTP %d: %s"
                    % (path, response.status, body[:200].decode("utf-8", "replace"))
                )
            return json.loads(body)
        finally:
            conn.close()

    def running_containers(self):
        return self.get("/v4.0.0/libpod/containers/json?all=false")

    def stats(self, container_id):
        return self.get("/v4.0.0/libpod/containers/%s/stats?stream=false" % container_id)


def container_names(entry):
    names = entry.get("Names") or []
    if isinstance(names, str):
        names = [names]
    return [name.lstrip("/") for name in names if name]


def job_identity(entry):
    """Return (task_id, container_name) for a job container, else None."""
    for name in container_names(entry):
        if not name.startswith(CONTAINER_PREFIX):
            continue
        match = TASK_ID_RE.search(name)
        return (match.group(1) if match else "unknown", name)
    return None


def cpu_cores(stats):
    """Cores in use, from libpod's own per-payload computation.

    `cpu_stats.cpu` is the CPU percentage podman itself computed for this
    window (100 = one core; it exceeds 100 on multi-core jobs, exactly like
    `podman stats` prints). Cores are that value over 100. The sampler keeps
    no cross-cycle state, so a restart loses nothing.

    Why not the pre/post counter pair: libpod's `precpu_stats` carries NO
    `system_cpu_usage` and its `cpu_usage.total_usage` is always 0 (measured
    live 2026-11-09: `precpu` keys are only cpu/cpu_usage/throttling_data).
    The Docker-style delta math this function originally used therefore
    returned None for every real container — memory flowed, CPU never did.
    A missing or non-numeric `cpu` field is "no measurement", never zero.
    """
    current = stats.get("cpu_stats") or {}
    percent = current.get("cpu")
    if isinstance(percent, bool) or not isinstance(percent, (int, float)):
        return None
    if percent < 0:
        return None
    return float(percent) / 100.0


def memory_bytes(stats):
    """Working set (usage minus inactive file cache) and the cgroup limit."""
    memory = stats.get("memory_stats") or {}
    usage = memory.get("usage")
    if usage is None:
        return (None, None)
    detail = memory.get("stats") or {}
    inactive = detail.get("inactive_file")
    if inactive is None:
        inactive = detail.get("total_inactive_file")
    working = int(usage)
    if isinstance(inactive, (int, float)):
        working = max(working - int(inactive), 0)
    limit = memory.get("limit")
    return (working, int(limit) if limit is not None else None)


def container_created_epoch(entry):
    """Container creation epoch seconds from a libpod /containers/json entry.

    Accepts the fields libpod actually exposes (`Created`, plus the common
    `CreatedAt`/`createdAt` aliases), in epoch seconds, epoch nanoseconds or
    RFC3339 form. No new upstream field is invented and no state is kept: a
    missing or unparseable value is "no measurement" (None), never zero.
    """
    raw = None
    for key in CREATION_KEYS:
        if entry.get(key) is not None:
            raw = entry[key]
            break
    if raw is None or isinstance(raw, bool):
        return None

    if isinstance(raw, (int, float)):
        value = float(raw)
    elif isinstance(raw, str):
        text = raw.strip()
        if not text:
            return None
        try:
            value = float(text)
        except ValueError:
            try:
                parsed = datetime.fromisoformat(
                    text[:-1] + "+00:00" if text.endswith("Z") else text
                )
            except ValueError:
                return None
            if parsed.tzinfo is None:
                parsed = parsed.replace(tzinfo=timezone.utc)
            value = parsed.timestamp()
    else:
        return None

    if not math.isfinite(value):
        return None
    if abs(value) >= EPOCH_NANOSECONDS_THRESHOLD:
        value /= 1e9
    return value


def string_attr(key, value):
    return {"key": key, "value": {"stringValue": str(value)}}


def double_point(value, time_ns, attributes):
    return {
        "asDouble": float(value),
        "timeUnixNano": str(time_ns),
        "attributes": attributes,
    }


def int_point(value, time_ns, attributes):
    return {
        "asInt": str(int(value)),
        "timeUnixNano": str(time_ns),
        "attributes": attributes,
    }


def gauge(name, unit, points):
    return {"name": name, "unit": unit, "gauge": {"dataPoints": points}}


def collect(client, time_ns):
    """One sampling cycle. Returns (metrics, job_containers_sampled)."""
    cpu_points = []
    working_set_points = []
    limit_points = []
    age_points = []
    sampled = 0

    for entry in client.running_containers():
        identity = job_identity(entry)
        if identity is None:
            continue
        task_id, name = identity
        container_id = entry.get("Id") or entry.get("ID")
        if not container_id:
            continue
        try:
            stats = client.stats(container_id)
        except Exception as exc:  # a job finishing mid-pointer is normal
            log("stats unavailable for %s: %s" % (name, exc))
            continue

        attributes = [
            string_attr("ci_task_id", task_id),
            string_attr("container_name", name),
            string_attr("pod", POD_NAME),
        ]
        cores = cpu_cores(stats)
        if cores is not None:
            cpu_points.append(double_point(cores, time_ns, attributes))
        working_set, limit = memory_bytes(stats)
        if working_set is not None:
            working_set_points.append(int_point(working_set, time_ns, attributes))
        if limit:
            limit_points.append(int_point(limit, time_ns, attributes))
        created = container_created_epoch(entry)
        if created is not None:
            age = max(time_ns / 1e9 - created, 0.0)
            age_points.append(double_point(age, time_ns, attributes))
        # Count only containers that actually produced a reading: a job whose
        # counters are unusable must not inflate "sampled" and mask a
        # half-working sampler.
        if cores is not None or working_set is not None:
            sampled += 1

    sampler_attributes = [string_attr("pod", POD_NAME)]
    metrics = []
    if cpu_points:
        metrics.append(gauge("forgejo_ci_job_cpu_cores", "1", cpu_points))
    if working_set_points:
        metrics.append(
            gauge("forgejo_ci_job_memory_working_set_bytes", "By", working_set_points)
        )
    if limit_points:
        metrics.append(
            gauge("forgejo_ci_job_memory_limit_bytes", "By", limit_points)
        )
    if age_points:
        metrics.append(gauge("forgejo_ci_job_age_seconds", "s", age_points))
    metrics.append(gauge("forgejo_ci_sampler_jobs", "1", [int_point(sampled, time_ns, sampler_attributes)]))
    metrics.append(
        gauge("forgejo_ci_sampler_heartbeat", "1", [int_point(1, time_ns, sampler_attributes)])
    )
    return (metrics, sampled)


def otlp_path(base_path):
    path = (base_path or "").rstrip("/")
    if path.endswith("/v1/metrics"):
        return path
    return (path + "/v1/metrics") if path else "/v1/metrics"


def otlp_payload(metrics):
    return {
        "resourceMetrics": [
            {
                "resource": {
                    "attributes": [
                        string_attr("service.name", SCOPE_NAME),
                        string_attr("service.namespace", "forgejo-runner"),
                        string_attr("k8s.pod.name", POD_NAME),
                    ]
                },
                "scopeMetrics": [
                    {
                        "scope": {"name": SCOPE_NAME, "version": SCOPE_VERSION},
                        "metrics": metrics,
                    }
                ],
            }
        ]
    }


def push(endpoint, payload):
    parsed = urlsplit(endpoint)
    if not parsed.hostname:
        raise RuntimeError("OTLP_ENDPOINT has no host: %r" % endpoint)
    secure = parsed.scheme == "https"
    port = parsed.port or (443 if secure else 80)
    path = otlp_path(parsed.path)
    body = json.dumps(payload).encode("utf-8")

    if secure:
        conn = http.client.HTTPSConnection(
            parsed.hostname, port, timeout=HTTP_TIMEOUT_SECONDS, context=ssl.create_default_context()
        )
    else:
        conn = http.client.HTTPConnection(parsed.hostname, port, timeout=HTTP_TIMEOUT_SECONDS)
    try:
        conn.request(
            "POST",
            path,
            body=body,
            headers={"Content-Type": "application/json", "Content-Length": str(len(body))},
        )
        response = conn.getresponse()
        response_body = response.read()
        if response.status >= 300:
            raise RuntimeError(
                "OTLP push -> HTTP %d: %s"
                % (response.status, response_body[:200].decode("utf-8", "replace"))
            )
    finally:
        conn.close()


def handle_stop(signum, frame):
    del signum, frame
    global RUNNING
    RUNNING = False


def main():
    client = PodmanClient(PODMAN_SOCKET)
    log(
        "starting: socket=%s otlp=%s interval=%ss prefix=%s pod=%s"
        % (PODMAN_SOCKET, OTLP_ENDPOINT, SAMPLE_INTERVAL_SECONDS, CONTAINER_PREFIX, POD_NAME)
    )
    signal.signal(signal.SIGTERM, handle_stop)
    signal.signal(signal.SIGINT, handle_stop)

    while RUNNING:
        cycle_started = time.monotonic()
        time_ns = time.time_ns()
        try:
            metrics, sampled = collect(client, time_ns)
            push(OTLP_ENDPOINT, otlp_payload(metrics))
            if sampled:
                log("pushed %d job container(s) in %d metric(s)" % (sampled, len(metrics)))
        except Exception as exc:  # never die: the next cycle retries
            log("cycle failed: %s" % exc)
        elapsed = time.monotonic() - cycle_started
        time.sleep(max(SAMPLE_INTERVAL_SECONDS - elapsed, 0.0))

    log("stopping on signal")


if __name__ == "__main__":
    main()
