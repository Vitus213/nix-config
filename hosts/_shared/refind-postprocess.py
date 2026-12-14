"""Post-process the refind.conf written by nixpkgs' rEFInd module.

The upstream module emits one top-level stanza per NixOS generation and selects
the default by menu position. This script keeps a single NixOS icon.

- rename the newest "NixOS default profile Generation N" entry to
  "NixOS generation N" and fold the older default-profile generations into its
  submenu (F2 / Insert / Tab in rEFInd);
- select the default by title instead of position;
- append extra stanzas after the generated block.

usage: refind-postprocess <refind.conf> <extra-stanzas-file>
"""

import os
import re
import sys

START = "# NixOS boot entries start here"
END = "# NixOS boot entries end here"
DEFAULT_PROFILE = r'menuentry "NixOS default profile Generation (\d+)"'


def split_top_level(block: str) -> list[str]:
    """Split into top-level {...} stanzas; loose text becomes its own items."""
    items, buf, depth = [], [], 0
    for ch in block:
        buf.append(ch)
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                items.append("".join(buf))
                buf = []
    if "".join(buf):
        items.append("".join(buf))
    return items


def is_default(stanza: str) -> bool:
    return re.match(r"\s*" + DEFAULT_PROFILE, stanza) is not None


def retitle(stanza: str, title: str) -> str:
    """Replace the header of a default-profile stanza with `title`."""
    return re.sub("^" + DEFAULT_PROFILE, title, stanza, count=1, flags=re.M)


def to_submenu(stanza: str) -> str:
    stanza = retitle(stanza, r'submenuentry "Generation \1"')
    body = stanza.split("\n")
    return "\n".join(("  " + line if line.strip() else line) for line in body)


def fold(generations: list[str]) -> str:
    """Newest generation is the main entry; older ones are its submenu."""
    main = retitle(generations[0], r'menuentry "NixOS generation \1"')
    stripped = main.rstrip()
    if not stripped.endswith("}"):
        raise RuntimeError("unexpected stanza shape: " + stripped[-40:])
    submenus = (to_submenu(g) + "\n" for g in generations[1:])
    return stripped[:-1].rstrip("\n") + "\n" + "".join(submenus) + "}\n"


def main() -> None:
    conf_path, extra_path = sys.argv[1], sys.argv[2]
    with open(conf_path, encoding="utf-8") as f:
        text = f.read()

    start = text.index(START) + len(START)
    end = text.index(END)
    head, body, tail = text[:start], text[start:end], text[end:]

    items = split_top_level(body)
    generations = [item for item in items if is_default(item)]
    if not generations:
        raise RuntimeError("no default-profile NixOS entry found")

    rebuilt, folded = [], False
    for item in items:
        if not is_default(item):
            rebuilt.append(item)
        elif not folded:
            rebuilt.append(fold(generations))
            folded = True

    out = head + "".join(rebuilt) + tail
    pattern = r"^default_selection \d+$"
    replacement = 'default_selection "NixOS generation"'
    out, n = re.subn(pattern, replacement, out, flags=re.M)
    if n != 1:
        raise RuntimeError(f"default_selection: replaced {n}, expected 1")

    with open(extra_path, encoding="utf-8") as f:
        extra = f.read().strip("\n")
    if extra:
        marker = "# Extra entries appended by hosts/_shared/refind.nix\n"
        out = out.rstrip("\n") + "\n\n" + marker + extra + "\n"

    tmp = conf_path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(out)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, conf_path)


if __name__ == "__main__":
    main()
