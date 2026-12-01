#!/usr/bin/env python3
"""Patch pinned Slack in place; argv: APP_ASAR MODULE RENDERER WL_COPY."""

import hashlib
import json
import os
from pathlib import Path
import struct
import sys
import tempfile


def require(condition, message):
    if not condition:
        raise SystemExit(f"Slack clipboard patch: {message}")


def integrity(content, block_size=4194304):
    return {
        "algorithm": "SHA256",
        "hash": hashlib.sha256(content).hexdigest(),
        "blockSize": block_size,
        "blocks": [
            hashlib.sha256(content[start : start + block_size]).hexdigest()
            for start in range(0, len(content), block_size)
        ],
    }


def patch(archive_path, module_path, renderer_path, wl_copy):
    require(wl_copy.is_absolute(), "wl-copy must have an absolute path")
    archive = archive_path.read_bytes()
    require(len(archive) >= 16, "truncated ASAR header")
    size_size, header_size, payload_size, json_size = struct.unpack_from("<4I", archive)
    require(size_size == 4, "unexpected ASAR size pickle")
    require(header_size == payload_size + 4, "unexpected ASAR header pickle")
    require(payload_size == (json_size + 4 + 3) // 4 * 4, "unexpected ASAR header alignment")
    body_start = 8 + header_size
    require(body_start <= len(archive), "truncated ASAR archive")
    header = json.loads(archive[16 : 16 + json_size])
    body = archive[body_start:]

    def entry(path):
        result = header
        for name in path.split("/"):
            require(name in result.get("files", {}), f"missing ASAR entry {path}")
            result = result["files"][name]
        return result

    def content(path):
        item = entry(path)
        require("offset" in item and not item.get("unpacked"), f"{path} must be packed")
        offset = int(item["offset"])
        return body[offset : offset + item["size"]]

    package = json.loads(content("package.json"))
    require(package["version"] == "4.53.287", "unexpected Slack version")
    require(package["main"] == "./dist/boot.bundle.cjs", "unexpected app entrypoint")
    main_path = "dist/main.bundle.cjs"
    original = content(main_path)
    require(
        hashlib.sha256(original).hexdigest()
        == "22b23b6ae295ca986a098ae63edda035206f5430f63d485d4b1fa2778489ecbc",
        "main bundle differs from pinned Slack 4.53.287 (or is already patched)",
    )
    main = original.decode("utf-8")
    require('84157(e){"use strict";e.exports=require("electron")}' in main, "Electron binding changed")
    binding = "var nL=r(84157),nD=r(24434)"
    require(main.count(binding) == 1, "expected exactly one main Electron binding")
    require("nixWaylandClipboard" not in main, "clipboard patch already present")
    main = main.replace(
        binding,
        'var nL=r(84157),nixWaylandClipboard=require("./wayland-clipboard.cjs")(nL),nD=r(24434)',
    )
    # IPC writeString and the Copy Link / Copy Image URL / installation-ID menus.
    require(main.count("nL.clipboard.writeText(") == 4, "expected four explicit text writes")
    main = main.replace("nL.clipboard.writeText(", "nixWaylandClipboard.writeText(")
    image_handler = (
        'uO(lX.WRITE_IMAGE_TO_CLIPBOARD,async(e,t)=>{let r=Buffer.from(t,"base64"),'
        'n=new Blob([new Uint8Array(nL.nativeImage.createFromBuffer(r).toPNG())],'
        '{type:"image/png"});await nL.clipboard.write([new nL.ClipboardItem({"image/png":n})])})'
    )
    require(main.count(image_handler) == 1, "expected exactly one image IPC handler")
    main = main.replace(
        image_handler,
        "uO(lX.WRITE_IMAGE_TO_CLIPBOARD,(e,t)=>nixWaylandClipboard.writeImage(t))",
    )
    patched = main.encode("utf-8")
    preload_path = "dist/preload.bundle.js"
    preload_original = content(preload_path)
    require(
        hashlib.sha256(preload_original).hexdigest()
        == "8edef56cc3e9eb146bd15a3857a21616b394bb5bb9bcfe7086cf28ec27cc38e2",
        "preload bundle differs from pinned Slack 4.53.287 (or is already patched)",
    )
    preload = preload_original.decode("utf-8")
    require(
        '261(e){"use strict";e.exports=require("electron")}' in preload,
        "preload Electron binding changed",
    )
    bridge_ready = 'nb("process",{...eg(process,"versions","mas","sandboxed")});'
    require(preload.count(bridge_ready) == 1, "expected exactly one desktop bridge initialization")
    renderer = renderer_path.read_text(encoding="utf-8").strip()
    require(renderer.startswith("function installWaylandClipboard() {"), "unexpected renderer module")
    # nT exposes desktop synchronously inside Slack's trusted-origin gate. Run
    # in world 0 immediately after exposure, before any webapp script can cache
    # the native methods. This API works with contextIsolation and sandbox on.
    preload = preload.replace(
        bridge_ready,
        bridge_ready
        + 'if(o.clipboard&&(()=>{const p=process.argv.findLast(a=>a.startsWith("--ozone-platform="))?.slice(17);'
        + 'return p==="wayland"||(p!=="x11"&&process.env.XDG_SESSION_TYPE==="wayland"&&!!process.env.WAYLAND_DISPLAY)})())'
        + '{B.contextBridge.executeInMainWorld({func:' + renderer + '});}',
    )
    preload_patched = preload.encode("utf-8")
    module = module_path.read_text(encoding="utf-8")
    require(module.count('"@WL_COPY@"') == 1, "expected one wl-copy module placeholder")
    module = module.replace('"@WL_COPY@"', json.dumps(str(wl_copy))).encode("utf-8")
    dist = entry("dist")
    require(not dist.get("unpacked"), "dist directory must be packed")
    require("wayland-clipboard.cjs" not in dist["files"], "clipboard module already present")

    packed = []

    def collect(node):
        if "files" in node:
            for child in node["files"].values():
                collect(child)
        elif "offset" in node and not node.get("unpacked"):
            packed.append(node)

    collect(header)
    cursor = 0
    for item in sorted(packed, key=lambda node: int(node["offset"])):
        require(int(item["offset"]) == cursor, "unexpected packed ASAR layout")
        cursor += item["size"]
    require(cursor == len(body), "unexpected trailing ASAR data")
    replacements = {
        int(entry(main_path)["offset"]): (entry(main_path), original, patched),
        int(entry(preload_path)["offset"]): (entry(preload_path), preload_original, preload_patched),
    }
    chunks = []
    cursor = 0
    delta = 0
    for item in sorted(packed, key=lambda node: int(node["offset"])):
        offset = int(item["offset"])
        item["offset"] = str(offset + delta)
        if offset in replacements:
            target, before, after = replacements[offset]
            require(item is target, "ambiguous replacement offset")
            require(item["integrity"]["algorithm"] == "SHA256", "unexpected bundle integrity algorithm")
            chunks.extend((body[cursor:offset], after))
            cursor = offset + len(before)
            delta += len(after) - len(before)
            item["size"] = len(after)
            item["integrity"] = integrity(after, item["integrity"]["blockSize"])
    chunks.append(body[cursor:])
    body = b"".join(chunks)
    dist["files"]["wayland-clipboard.cjs"] = {
        "size": len(module),
        "offset": str(len(body)),
        "integrity": integrity(module),
    }
    encoded = json.dumps(header, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    payload = struct.pack("<I", len(encoded)) + encoded
    payload += b"\0" * (-len(payload) % 4)
    header_pickle = struct.pack("<I", len(payload)) + payload
    prefix = struct.pack("<II", 4, len(header_pickle)) + header_pickle
    # Replace atomically, retaining the package file's permissions.
    temporary_path = None
    try:
        with tempfile.NamedTemporaryFile(dir=archive_path.parent, delete=False) as output:
            temporary_path = Path(output.name)
            output.write(prefix)
            output.write(body)
            output.write(module)
        temporary_path.chmod(archive_path.stat().st_mode & 0o777)
        os.replace(temporary_path, archive_path)
    finally:
        if temporary_path is not None:
            temporary_path.unlink(missing_ok=True)


if __name__ == "__main__":
    require(len(sys.argv) == 5, "usage: patch-clipboard.py APP_ASAR MODULE RENDERER WL_COPY")
    patch(*(Path(argument) for argument in sys.argv[1:]))
