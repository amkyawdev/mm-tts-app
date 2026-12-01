"""Build a Docker image without a daemon and push it to Docker Hub.

Assembles: python:3.11-slim base + /app + site-packages built from cp311 wheels.
"""
from __future__ import annotations

import gzip
import hashlib
import io
import json
import os
import shutil
import tarfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

USER = "smartburme"
REPO = "smartburme/myanmar-tts"
PASSWORD = os.environ["DOCKER_PAT"]
BASE_REPO = "library/python"
BASE_TAG = "3.11-slim"
AUTH = "https://auth.docker.io/token"
REGISTRY = "https://registry-1.docker.io"
TAGS = ["1.0.0", "latest"]
SITE = "usr/local/lib/python3.11/site-packages"
APP_SRC = Path("/tmp/space")
WHEELS = Path("/tmp/wheels")
STAGE = Path("/tmp/imgroot")


def log(*args: object) -> None:
    print(*args, flush=True)


def token(scope: str) -> str:
    query = urllib.parse.urlencode({"service": "registry.docker.io", "scope": scope})
    req = urllib.request.Request(f"{AUTH}?{query}")
    basic = urllib.parse.quote(USER) + ":" + urllib.parse.quote(PASSWORD)
    import base64

    req.add_header("Authorization", "Basic " + base64.b64encode(f"{USER}:{PASSWORD}".encode()).decode())
    with urllib.request.urlopen(req) as resp:
        return json.load(resp)["token"]


class Registry:
    def __init__(self, repo: str) -> None:
        self.repo = repo
        self._token = ""
        self._expires = 0.0

    @property
    def auth(self) -> str:
        if time.time() > self._expires - 30:
            self._token = token(f"repository:{self.repo}:push,pull")
            self._expires = time.time() + 280
        return self._token

    def request(self, method: str, path: str, data=None, headers=None, stream=None):
        url = REGISTRY + path
        req = urllib.request.Request(url, data=data, method=method)
        req.add_header("Authorization", f"Bearer {self.auth}")
        for key, value in (headers or {}).items():
            req.add_header(key, value)
        if stream is not None:
            req.data = stream
        return urllib.request.urlopen(req)


def fetch_json(url: str, headers: dict | None = None) -> tuple[dict, dict]:
    req = urllib.request.Request(url)
    for key, value in (headers or {}).items():
        req.add_header(key, value)
    with urllib.request.urlopen(req) as resp:
        return json.load(resp), dict(resp.headers)


def fetch_bytes(url: str, headers: dict | None = None) -> bytes:
    req = urllib.request.Request(url)
    for key, value in (headers or {}).items():
        req.add_header(key, value)
    with urllib.request.urlopen(req) as resp:
        return resp.read()


def main() -> int:
    log("→ resolving base image", BASE_REPO, BASE_TAG)
    base_token = token(f"repository:{BASE_REPO}:pull")
    accept = ", ".join(
        [
            "application/vnd.oci.image.index.v1+json",
            "application/vnd.docker.distribution.manifest.list.v2+json",
            "application/vnd.oci.image.manifest.v1+json",
            "application/vnd.docker.distribution.manifest.v2+json",
        ]
    )
    index, _ = fetch_json(
        f"{REGISTRY}/v2/{BASE_REPO}/manifests/{BASE_TAG}",
        {"Authorization": f"Bearer {base_token}", "Accept": accept},
    )
    amd64 = None
    for entry in index.get("manifests", []):
        platform = entry.get("platform") or {}
        if platform.get("architecture") == "amd64" and platform.get("os") == "linux":
            amd64 = entry
            break
    if amd64 is None:
        raise SystemExit("no linux/amd64 manifest for the base image")
    manifest, _ = fetch_json(
        f"{REGISTRY}/v2/{BASE_REPO}/manifests/{amd64['digest']}",
        {"Authorization": f"Bearer {base_token}", "Accept": accept},
    )
    base_config = json.loads(
        fetch_bytes(
            f"{REGISTRY}/v2/{BASE_REPO}/blobs/{manifest['config']['digest']}",
            {"Authorization": f"Bearer {base_token}"},
        )
    )
    log(f"  base layers: {len(manifest['layers'])}, config {manifest['config']['size']} B")

    log("→ staging rootfs")
    if STAGE.exists():
        shutil.rmtree(STAGE)
    (STAGE / "app").mkdir(parents=True)
    (STAGE / SITE).mkdir(parents=True)
    shutil.copy(APP_SRC / "app.py", STAGE / "app/app.py")
    shutil.copy(APP_SRC / "requirements.txt", STAGE / "app/requirements.txt")
    shutil.copytree(
        APP_SRC / "nara_engine",
        STAGE / "app/nara_engine",
        ignore=shutil.ignore_patterns("__pycache__", "*.pyc"),
    )
    for wheel in sorted(WHEELS.glob("*.whl")):
        with zipfile.ZipFile(wheel) as archive:
            for member in archive.namelist():
                if member.startswith(("../../../", "/")) or ".." in Path(member).parts:
                    raise SystemExit(f"unsafe path in {wheel.name}: {member}")
            archive.extractall(STAGE / SITE)
    log(f"  staged {sum(1 for _ in STAGE.rglob('*'))} entries")

    log("→ creating layer")
    tar_path = Path("/tmp/layer.tar")
    with tarfile.open(tar_path, "w", format=tarfile.PAX_FORMAT) as tar:
        for path in sorted(STAGE.rglob("*")):
            arc = str(path.relative_to(STAGE))
            info = tar.gettarinfo(str(path), arcname=arc)
            info.uid = info.gid = 0
            info.uname = info.gname = "root"
            info.mode = 0o755 if path.is_dir() or os.access(path, os.X_OK) else 0o644
            if path.is_file():
                with open(path, "rb") as handle:
                    tar.addfile(info, handle)
            else:
                tar.addfile(info)
    diff_id = hashlib.sha256(tar_path.read_bytes()).hexdigest()
    gz_path = Path("/tmp/layer.tar.gz")
    with open(tar_path, "rb") as src, gzip.open(gz_path, "wb", compresslevel=6) as dst:
        shutil.copyfileobj(src, dst, length=1 << 20)
    layer_digest = hashlib.sha256(gz_path.read_bytes()).hexdigest()
    layer_size = gz_path.stat().st_size
    log(f"  layer {layer_size / 1e6:.1f} MB  digest sha256:{layer_digest[:12]}…")

    config = dict(base_config)
    config["config"] = dict(base_config.get("config", {}))
    env = list(config["config"].get("Env", []))
    for item in [
        "PYTHONUNBUFFERED=1",
        "NARA_VOICES_DIR=/data/voices",
        "NARA_THREADS=2",
        "PORT=7860",
    ]:
        if item not in env:
            env.append(item)
    config["config"]["Env"] = env
    config["config"]["Cmd"] = ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "7860"]
    config["config"]["WorkingDir"] = "/app"
    config["config"]["ExposedPorts"] = {"7860/tcp": {}}
    config["rootfs"] = {
        "type": "layers",
        "diff_ids": list(base_config["rootfs"]["diff_ids"]) + [f"sha256:{diff_id}"],
    }
    history = list(base_config.get("history", []))
    history.append(
        {
            "created": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "created_by": "myanmar-tts: FastAPI + nara_engine + cp311 wheels",
            "comment": "app layer",
        }
    )
    config["history"] = history
    config_bytes = json.dumps(config, sort_keys=True).encode()
    config_digest = hashlib.sha256(config_bytes).hexdigest()
    log(f"  config {len(config_bytes)} B  digest sha256:{config_digest[:12]}…")

    registry = Registry(REPO)

    def blob_exists(digest: str) -> bool:
        try:
            registry.request("HEAD", f"/v2/{REPO}/blobs/sha256:{digest}").read()
            return True
        except urllib.error.HTTPError as exc:
            if exc.code == 404:
                return False
            raise

    def upload_blob(digest: str, path: Path | None = None, payload: bytes | None = None) -> None:
        if blob_exists(digest):
            log(f"  blob {digest[:12]}… already present")
            return
        resp = registry.request("POST", f"/v2/{REPO}/blobs/uploads/")
        location = resp.headers["Location"]
        resp.read()
        sep = "&" if "?" in location else "?"
        target = f"{location}{sep}digest=sha256:{digest}"
        body = payload if payload is not None else path.read_bytes()
        registry.request(
            "PUT",
            target.replace(REGISTRY, ""),
            data=body,
            headers={"Content-Type": "application/octet-stream"},
        ).read()
        log(f"  uploaded {digest[:12]}… ({len(body) / 1e6:.1f} MB)")

    def mount_base_layer(digest: str) -> bool:
        query = urllib.parse.urlencode({"mount": f"sha256:{digest}", "from": BASE_REPO})
        try:
            resp = registry.request("POST", f"/v2/{REPO}/blobs/uploads/?{query}")
            resp.read()
            return resp.status == 201
        except urllib.error.HTTPError as exc:
            log(f"  mount failed ({exc.code})")
            return False

    log("→ pushing base layers")
    for layer in manifest["layers"]:
        digest = layer["digest"].split(":")[1]
        if blob_exists(digest):
            continue
        if not mount_base_layer(digest):
            log("  re-uploading base layer")
            data = fetch_bytes(
                f"{REGISTRY}/v2/{BASE_REPO}/blobs/{layer['digest']}",
                {"Authorization": f"Bearer {base_token}"},
            )
            upload_blob(digest, payload=data)

    log("→ pushing config + app layer")
    upload_blob(config_digest, payload=config_bytes)
    upload_blob(layer_digest, path=gz_path)

    out_manifest = {
        "schemaVersion": 2,
        "mediaType": "application/vnd.docker.distribution.manifest.v2+json",
        "config": {
            "mediaType": "application/vnd.docker.container.image.v1+json",
            "size": len(config_bytes),
            "digest": f"sha256:{config_digest}",
        },
        "layers": [
            {
                "mediaType": "application/vnd.docker.image.rootfs.diff.tar.gzip",
                "size": layer["size"],
                "digest": layer["digest"],
            }
            for layer in manifest["layers"]
        ]
        + [
            {
                "mediaType": "application/vnd.docker.image.rootfs.diff.tar.gzip",
                "size": layer_size,
                "digest": f"sha256:{layer_digest}",
            }
        ],
    }
    body = json.dumps(out_manifest).encode()
    for tag in TAGS:
        registry.request(
            "PUT",
            f"/v2/{REPO}/manifests/{tag}",
            data=body,
            headers={"Content-Type": "application/vnd.docker.distribution.manifest.v2+json"},
        ).read()
        log(f"  tagged {REPO}:{tag}")

    log("done ->", f"https://hub.docker.com/r/{REPO}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
