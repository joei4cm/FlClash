#!/usr/bin/env python3
"""Stage, deduplicate, and verify release artifacts downloaded with merge-multiple: false."""

from __future__ import annotations

import argparse
import bz2
import hashlib
import json
import lzma
import plistlib
import shutil
import struct
import sys
import zlib
from pathlib import Path

MANIFEST_NAME = "manifest.json"
RUNNER_PRIORITY = (
    "-macos-15-intel-",
    "-macos-15-",
    "-macos-14-",
    "-macos-latest-",
)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def artifact_sort_key(path: Path) -> tuple[int, int, str]:
    name = path.name
    if name.endswith("-retry-2") or name.endswith("-round-3"):
        round_rank = 2
    elif name.endswith("-retry") or name.endswith("-round-2"):
        round_rank = 1
    else:
        round_rank = 0

    runner_rank = len(RUNNER_PRIORITY)
    for index, token in enumerate(RUNNER_PRIORITY):
        if token in name:
            runner_rank = index
            break
    return (round_rank, runner_rank, name)


def verify_dmg(path: Path) -> None:
    size = path.stat().st_size
    if size < 512:
        raise ValueError(f"{path}: file too small ({size} bytes) to be a UDIF DMG")

    with path.open("rb") as handle:
        handle.seek(size - 512)
        koly = handle.read(512)
        if koly[:4] != b"koly":
            raise ValueError(f"{path}: missing UDIF koly trailer")

        data_off, data_len = struct.unpack(">QQ", koly[24:40])
        xml_off, xml_len = struct.unpack(">QQ", koly[216:232])
        if data_off + data_len > size or xml_off + xml_len > size or xml_len == 0:
            raise ValueError(f"{path}: invalid UDIF data/XML fork bounds")

        handle.seek(xml_off)
        plist = plistlib.loads(handle.read(xml_len))
        blkx_entries = plist.get("resource-fork", {}).get("blkx", [])
        if not blkx_entries:
            raise ValueError(f"{path}: UDIF plist has no blkx entries")

        verified_chunks = 0
        for entry in blkx_entries:
            mish = entry.get("Data", b"")
            if len(mish) < 204 or mish[:4] != b"mish":
                raise ValueError(f"{path}: invalid mish block in blkx table")

            num_blocks = struct.unpack(">I", mish[200:204])[0]
            if len(mish) < 204 + num_blocks * 40:
                raise ValueError(f"{path}: truncated mish block table")

            for i in range(num_blocks):
                offset = 204 + i * 40
                ctype, _, _, sec_cnt, comp_off, comp_len = struct.unpack(
                    ">IIQQQQ", mish[offset : offset + 40]
                )
                if ctype in (0x00000000, 0x00000002, 0x7FFFFFFE, 0xFFFFFFFF):
                    continue
                if data_off + comp_off + comp_len > size:
                    raise ValueError(f"{path}: UDIF chunk {i} exceeds file bounds")

                if ctype in (0x80000005, 0x80000006, 0x80000008):
                    handle.seek(data_off + comp_off)
                    raw = handle.read(comp_len)
                    try:
                        if ctype == 0x80000005:
                            out = zlib.decompress(raw)
                        elif ctype == 0x80000006:
                            out = bz2.decompress(raw)
                        else:
                            out = lzma.decompress(raw)
                    except Exception as exc:
                        raise ValueError(
                            f"{path}: corrupted UDIF chunk {i} at offset {comp_off}: {exc}"
                        ) from exc
                    expected = sec_cnt * 512
                    if len(out) != expected:
                        raise ValueError(
                            f"{path}: UDIF chunk {i} decoded {len(out)} bytes, expected {expected}"
                        )
                    verified_chunks += 1
                elif ctype == 0x00000001:
                    expected = sec_cnt * 512
                    if comp_len != expected:
                        raise ValueError(
                            f"{path}: raw UDIF chunk {i} has {comp_len} bytes, expected {expected}"
                        )
                    verified_chunks += 1
                else:
                    verified_chunks += 1

        if verified_chunks == 0:
            raise ValueError(f"{path}: UDIF DMG contained no verifiable data chunks")


def checksums_name(version: str) -> str:
    return f"FlClash-{version}-SHA256SUMS"


def write_manifest(out_dir: Path, entries: list[dict]) -> str:
    lines_versions = {(entry["line"], entry["version"]) for entry in entries}
    if len(lines_versions) != 1:
        raise ValueError(
            f"manifest must have one (line, version), found {sorted(lines_versions)}"
        )
    _, version = next(iter(lines_versions))
    sums_file = checksums_name(version)
    ordered = sorted(entries, key=lambda entry: entry["name"])

    sums_text = "".join(
        f"{entry['sha256']}  {entry['name']}\n" for entry in ordered
    )
    (out_dir / sums_file).write_text(sums_text, encoding="utf-8")

    payload = json.dumps(
        {"checksums": sums_file, "artifacts": ordered},
        indent=2,
    )
    (out_dir / MANIFEST_NAME).write_text(f"{payload}\n", encoding="utf-8")
    return sums_file


def discover_artifact_dirs(roots: list[Path]) -> list[Path]:
    dirs: list[Path] = []
    for root in roots:
        if not root.is_dir():
            continue
        if (root / MANIFEST_NAME).is_file():
            dirs.append(root)
            continue
        for child in root.iterdir():
            if child.is_dir() and (child / MANIFEST_NAME).is_file():
                dirs.append(child)
    return sorted(dirs, key=artifact_sort_key)


def cmd_stage(args: argparse.Namespace) -> int:
    roots = [Path(p) for p in args.artifacts]
    out_dir = Path(args.out)
    dirs = discover_artifact_dirs(roots)

    if not dirs:
        if args.require_non_empty:
            raise ValueError(f"no artifact directories with {MANIFEST_NAME} found in {args.artifacts}")
        out_dir.mkdir(parents=True, exist_ok=True)
        print("No artifact directories found; skipping stage.")
        return 0

    selected: dict[str, tuple[dict, Path, str]] = {}
    for artifact_dir in dirs:
        data = json.loads((artifact_dir / MANIFEST_NAME).read_text(encoding="utf-8"))
        for entry in data.get("artifacts", []):
            name = entry["name"]
            if name in selected:
                prev_dir = selected[name][2]
                print(
                    f"Skipping duplicate {name} from {artifact_dir.name} "
                    f"(keeping {prev_dir})"
                )
                continue

            source = artifact_dir / name
            if not source.is_file():
                raise ValueError(f"{source} listed in {artifact_dir.name}/{MANIFEST_NAME} is missing")

            actual_size = source.stat().st_size
            if actual_size != entry["size"]:
                raise ValueError(
                    f"{source}: size {actual_size} does not match manifest {entry['size']}"
                )

            actual_sha = sha256_file(source)
            if actual_sha != entry["sha256"]:
                raise ValueError(
                    f"{source}: sha256 {actual_sha} does not match manifest {entry['sha256']}"
                )

            if name.endswith(".dmg"):
                verify_dmg(source)

            selected[name] = (entry, source, artifact_dir.name)

    if not selected:
        if args.require_non_empty:
            raise ValueError("no artifacts listed in discovered manifests")
        out_dir.mkdir(parents=True, exist_ok=True)
        return 0

    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    entries: list[dict] = []
    for name in sorted(selected):
        entry, source, source_dir_name = selected[name]
        dest = out_dir / name
        shutil.copy2(source, dest)
        copied_sha = sha256_file(dest)
        if copied_sha != entry["sha256"]:
            raise ValueError(
                f"{dest}: post-copy sha256 {copied_sha} does not match {entry['sha256']}"
            )
        entries.append(entry)
        print(f"Staged {name} ({entry['sha256'][:12]}...) from {source_dir_name}")

    sums_file = write_manifest(out_dir, entries)
    print(f"Wrote {MANIFEST_NAME} and {sums_file} ({len(entries)} artifact(s))")
    return 0


def cmd_merge_manifest(args: argparse.Namespace) -> int:
    existing_path = Path(args.existing)
    incoming_path = Path(args.incoming)
    out_dir = Path(args.out)

    incoming = json.loads(incoming_path.read_text(encoding="utf-8"))
    incoming_entries = incoming.get("artifacts", [])

    if not existing_path.is_file():
        if args.only_if_existing:
            manifest_file = out_dir / MANIFEST_NAME
            if manifest_file.exists():
                manifest_file.unlink()
            sums = incoming.get("checksums")
            if sums:
                sums_file = out_dir / sums
                if sums_file.exists():
                    sums_file.unlink()
            print("No existing release manifest; omitted partial manifest from attach.")
            return 0
        write_manifest(out_dir, incoming_entries)
        return 0

    existing = json.loads(existing_path.read_text(encoding="utf-8"))
    merged: dict[str, dict] = {
        entry["name"]: entry for entry in existing.get("artifacts", [])
    }
    for entry in incoming_entries:
        merged[entry["name"]] = entry

    sums_file = write_manifest(out_dir, list(merged.values()))
    print(
        f"Merged manifest into {out_dir / MANIFEST_NAME} and {out_dir / sums_file} "
        f"({len(merged)} artifact(s))"
    )
    return 0


def cmd_update_sha256sums(args: argparse.Namespace) -> int:
    target_dir = Path(args.dir)
    out_path = Path(args.out)
    out_resolved = out_path.resolve()

    entries: dict[str, str] = {}
    if args.existing:
        existing_path = Path(args.existing)
        if existing_path.is_file():
            for raw_line in existing_path.read_text(encoding="utf-8").splitlines():
                line = raw_line.strip()
                if not line:
                    continue
                parts = line.split(None, 1)
                if len(parts) != 2:
                    continue
                digest, rel = parts
                name = Path(rel.lstrip("*")).name
                entries[name] = digest.lower()

    for item in sorted(target_dir.iterdir(), key=lambda p: p.name):
        if not item.is_file() or item.name.startswith("."):
            continue
        if item.name == "SHA256SUMS" or item.resolve() == out_resolved:
            continue
        entries[item.name] = sha256_file(item)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    text = "".join(f"{entries[name]}  ./{name}\n" for name in sorted(entries))
    out_path.write_text(text, encoding="utf-8")
    print(f"Wrote {out_path} ({len(entries)} entry/entries)")
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)

    stage = subparsers.add_parser("stage")
    stage.add_argument("--artifacts", action="append", required=True)
    stage.add_argument("--out", required=True)
    stage.add_argument("--require-non-empty", action="store_true")
    stage.set_defaults(func=cmd_stage)

    merge = subparsers.add_parser("merge-manifest")
    merge.add_argument("--existing", required=True)
    merge.add_argument("--incoming", required=True)
    merge.add_argument("--out", required=True)
    merge.add_argument("--only-if-existing", action="store_true")
    merge.set_defaults(func=cmd_merge_manifest)

    sums = subparsers.add_parser("update-sha256sums")
    sums.add_argument("--dir", required=True)
    sums.add_argument("--out", required=True)
    sums.add_argument("--existing")
    sums.set_defaults(func=cmd_update_sha256sums)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return args.func(args)
    except Exception as exc:
        print(f"stage_artifacts: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
