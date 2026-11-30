#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import importlib.util
import json
import plistlib
import struct
import tempfile
import unittest
import zlib
from pathlib import Path

SCRIPT_PATH = Path(__file__).with_name("stage_artifacts.py")
SPEC = importlib.util.spec_from_file_location("stage_artifacts", SCRIPT_PATH)
assert SPEC and SPEC.loader
stage_artifacts = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(stage_artifacts)


def build_udif_dmg(payload_sectors: bytes, *, corrupt_zlib: bool = False) -> bytes:
    assert len(payload_sectors) % 512 == 0
    sec_cnt = len(payload_sectors) // 512
    compressed = bytearray(zlib.compress(payload_sectors))
    if corrupt_zlib:
        mid = len(compressed) // 2
        compressed[mid] ^= 0xFF
        compressed[mid + 1] ^= 0xAA

    data_fork = bytes(compressed)
    mish_header = bytearray(204)
    mish_header[:4] = b"mish"
    struct.pack_into(">I", mish_header, 200, 2)
    chunk_entry = struct.pack(
        ">IIQQQQ", 0x80000005, 0, 0, sec_cnt, 0, len(data_fork)
    )
    end_entry = struct.pack(">IIQQQQ", 0xFFFFFFFF, 0, sec_cnt, 0, len(data_fork), 0)
    mish = bytes(mish_header) + chunk_entry + end_entry

    xml_bytes = plistlib.dumps(
        {"resource-fork": {"blkx": [{"Name": "disk image (Apple_HFS : 4)", "Data": mish}]}}
    )
    koly = bytearray(512)
    koly[:4] = b"koly"
    struct.pack_into(">QQ", koly, 24, 0, len(data_fork))
    struct.pack_into(">QQ", koly, 216, len(data_fork), len(xml_bytes))
    return data_fork + xml_bytes + bytes(koly)


def write_artifact_dir(
    parent: Path,
    dir_name: str,
    files: dict[str, bytes],
    *,
    os_name: str,
    arch: str,
    version: str = "0.9.26",
    line: str = "dev",
    tamper_after_manifest: str | None = None,
) -> Path:
    artifact_dir = parent / dir_name
    artifact_dir.mkdir(parents=True, exist_ok=True)
    entries = []
    for name, content in files.items():
        path = artifact_dir / name
        path.write_bytes(content)
        entries.append(
            {
                "name": name,
                "sha256": hashlib.sha256(content).hexdigest(),
                "size": len(content),
                "line": line,
                "version": version,
                "channel": "stable",
                "os": os_name,
                "arch": arch,
                "form": None,
                "commit": "a" * 40,
            }
        )
    stage_artifacts.write_manifest(artifact_dir, entries)
    if tamper_after_manifest is not None:
        tampered = bytearray((artifact_dir / tamper_after_manifest).read_bytes())
        tampered[0] ^= 0xFF
        (artifact_dir / tamper_after_manifest).write_bytes(bytes(tampered))
    return artifact_dir


class StageArtifactsTest(unittest.TestCase):
    def test_deduplicates_multi_runner_macos_arm64_and_merges_manifests(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            artifacts = root / "artifacts"
            out = root / "dist"

            dmg_15 = build_udif_dmg(b"A" * 4096)
            dmg_latest = build_udif_dmg(b"B" * 4096)
            dmg_14 = build_udif_dmg(b"C" * 4096)
            apk_bytes = b"fake-apk-payload"

            write_artifact_dir(
                artifacts,
                "artifact-macos-arm64-macos-latest-build-macos-arm64",
                {"FlClash-0.9.26-macos-arm64.dmg": dmg_latest},
                os_name="macos",
                arch="arm64",
            )
            write_artifact_dir(
                artifacts,
                "artifact-macos-arm64-macos-15-build-macos-arm64",
                {"FlClash-0.9.26-macos-arm64.dmg": dmg_15},
                os_name="macos",
                arch="arm64",
            )
            write_artifact_dir(
                artifacts,
                "artifact-macos-arm64-macos-14-build-macos-arm64",
                {"FlClash-0.9.26-macos-arm64.dmg": dmg_14},
                os_name="macos",
                arch="arm64",
            )
            write_artifact_dir(
                artifacts,
                "artifact-android",
                {"FlClash-0.9.26-android-arm64.apk": apk_bytes},
                os_name="android",
                arch="arm64",
            )

            rc = stage_artifacts.main(
                ["stage", "--artifacts", str(artifacts), "--out", str(out), "--require-non-empty"]
            )
            self.assertEqual(rc, 0)

            staged_dmg = (out / "FlClash-0.9.26-macos-arm64.dmg").read_bytes()
            self.assertEqual(staged_dmg, dmg_15)

            manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))
            names = [item["name"] for item in manifest["artifacts"]]
            self.assertEqual(
                names,
                ["FlClash-0.9.26-android-arm64.apk", "FlClash-0.9.26-macos-arm64.dmg"],
            )
            sums = (out / "FlClash-0.9.26-SHA256SUMS").read_text(encoding="utf-8")
            self.assertIn(hashlib.sha256(dmg_15).hexdigest(), sums)
            self.assertIn(hashlib.sha256(apk_bytes).hexdigest(), sums)

    def test_rejects_corrupted_udif_dmg_even_when_manifest_matches(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            artifacts = root / "artifacts"
            out = root / "dist"

            bad_dmg = build_udif_dmg(b"X" * 8192, corrupt_zlib=True)
            write_artifact_dir(
                artifacts,
                "artifact-macos-arm64-macos-15-build-macos-arm64",
                {"FlClash-0.9.26-macos-arm64.dmg": bad_dmg},
                os_name="macos",
                arch="arm64",
            )

            rc = stage_artifacts.main(
                ["stage", "--artifacts", str(artifacts), "--out", str(out), "--require-non-empty"]
            )
            self.assertEqual(rc, 1)
            self.assertFalse((out / "FlClash-0.9.26-macos-arm64.dmg").exists())

    def test_rejects_sha256_mismatch_against_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            artifacts = root / "artifacts"
            out = root / "dist"

            write_artifact_dir(
                artifacts,
                "artifact-android",
                {"FlClash-0.9.26-android-arm64.apk": b"valid-apk-data"},
                os_name="android",
                arch="arm64",
                tamper_after_manifest="FlClash-0.9.26-android-arm64.apk",
            )

            rc = stage_artifacts.main(
                ["stage", "--artifacts", str(artifacts), "--out", str(out), "--require-non-empty"]
            )
            self.assertEqual(rc, 1)

    def test_merge_manifest_preserves_other_platforms_and_updates_macos(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            existing_dir = root / "existing"
            incoming_dir = root / "incoming"
            out_dir = root / "dist"
            out_dir.mkdir()

            write_artifact_dir(
                root,
                "existing",
                {
                    "FlClash-0.9.26-android-arm64.apk": b"apk",
                    "FlClash-0.9.26-macos-arm64.dmg": build_udif_dmg(b"1" * 4096),
                },
                os_name="android",
                arch="arm64",
            )
            new_dmg = build_udif_dmg(b"2" * 4096)
            write_artifact_dir(
                root,
                "incoming",
                {"FlClash-0.9.26-macos-arm64.dmg": new_dmg},
                os_name="macos",
                arch="arm64",
            )

            rc = stage_artifacts.main(
                [
                    "merge-manifest",
                    "--existing",
                    str(existing_dir / "manifest.json"),
                    "--incoming",
                    str(incoming_dir / "manifest.json"),
                    "--out",
                    str(out_dir),
                    "--only-if-existing",
                ]
            )
            self.assertEqual(rc, 0)

            merged = json.loads((out_dir / "manifest.json").read_text(encoding="utf-8"))
            by_name = {item["name"]: item for item in merged["artifacts"]}
            self.assertEqual(
                sorted(by_name),
                ["FlClash-0.9.26-android-arm64.apk", "FlClash-0.9.26-macos-arm64.dmg"],
            )
            self.assertEqual(
                by_name["FlClash-0.9.26-macos-arm64.dmg"]["sha256"],
                hashlib.sha256(new_dmg).hexdigest(),
            )

    def test_merge_manifest_only_if_existing_removes_partial_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            out_dir = write_artifact_dir(
                root,
                "dist",
                {"FlClash-0.9.26-macos-arm64.dmg": build_udif_dmg(b"3" * 4096)},
                os_name="macos",
                arch="arm64",
            )

            rc = stage_artifacts.main(
                [
                    "merge-manifest",
                    "--existing",
                    str(root / "missing-manifest.json"),
                    "--incoming",
                    str(out_dir / "manifest.json"),
                    "--out",
                    str(out_dir),
                    "--only-if-existing",
                ]
            )
            self.assertEqual(rc, 0)
            self.assertFalse((out_dir / "manifest.json").exists())
            self.assertFalse((out_dir / "FlClash-0.9.26-SHA256SUMS").exists())
            self.assertTrue((out_dir / "FlClash-0.9.26-macos-arm64.dmg").exists())

    def test_update_sha256sums_replaces_updated_entries_without_duplicates(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            dist = root / "dist"
            dist.mkdir()
            (dist / "FlClash-0.9.26-macos-arm64.dmg").write_bytes(b"clean-dmg")
            (dist / "manifest.json").write_text("{}", encoding="utf-8")

            existing = root / "old-SHA256SUMS"
            existing.write_text(
                "\n".join(
                    [
                        f"{'0' * 64}  ./FlClash-0.9.26-android-arm64.apk",
                        f"{'1' * 64}  ./FlClash-0.9.26-macos-arm64.dmg",
                        f"{'2' * 64}  ./manifest.json",
                        f"{'3' * 64}  ./manifest.json",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            out_sums = root / "SHA256SUMS"

            rc = stage_artifacts.main(
                [
                    "update-sha256sums",
                    "--existing",
                    str(existing),
                    "--dir",
                    str(dist),
                    "--out",
                    str(out_sums),
                ]
            )
            self.assertEqual(rc, 0)

            lines = out_sums.read_text(encoding="utf-8").splitlines()
            self.assertEqual(len(lines), 3)
            self.assertEqual(
                lines,
                [
                    "0" * 64 + "  ./FlClash-0.9.26-android-arm64.apk",
                    hashlib.sha256(b"clean-dmg").hexdigest()
                    + "  ./FlClash-0.9.26-macos-arm64.dmg",
                    hashlib.sha256(b"{}").hexdigest() + "  ./manifest.json",
                ],
            )


if __name__ == "__main__":
    unittest.main()
