#!/usr/bin/env python3
"""Rewrite isolinux and grub menus for the Autodarts netinst image."""
from __future__ import annotations

import sys
from pathlib import Path


def patch(root: Path) -> None:
    append = (
        "priority=high "
        "preseed/file=/cdrom/preseed.cfg vga=788 "
        "initrd=/install.amd/initrd.gz --- quiet"
    )
    label = f"""label autodarts
    menu label ^Autodarts install
    menu default
    kernel /install.amd/vmlinuz
    append {append}

"""
    txt = root / "isolinux" / "txt.cfg"
    if not txt.is_file():
        raise SystemExit(
            "isolinux/txt.cfg is missing; this is not the expected netinst layout"
        )
    for cfg in (root / "isolinux").glob("*.cfg"):
        cfg.write_text(cfg.read_text().replace("menu default\n", ""), encoding="utf-8")
    body = txt.read_text(encoding="utf-8")
    if "label autodarts" not in body:
        body = label + body
    txt.write_text(body, encoding="utf-8")

    for cfg in (root / "isolinux").glob("*.cfg"):
        text = cfg.read_text(encoding="utf-8")
        new = text.replace("timeout 0", "timeout 20")
        if new != text:
            cfg.write_text(new, encoding="utf-8")

    grub = root / "boot" / "grub" / "grub.cfg"
    if not grub.is_file():
        raise SystemExit(
            "boot/grub/grub.cfg is missing; this is not the expected netinst layout"
        )
    text = grub.read_text(encoding="utf-8")
    entry = """menuentry 'Autodarts install' {
    linux    /install.amd/vmlinuz priority=high preseed/file=/cdrom/preseed.cfg vga=788 --- quiet
    initrd   /install.amd/initrd.gz
}

"""
    if "Autodarts install" not in text:
        marker = "menuentry "
        at = text.find(marker)
        if at < 0:
            raise SystemExit("grub.cfg has no menuentry")
        text = text[:at] + entry + text[at:]
    text = text.replace("set timeout=0", "set timeout=2")
    text = text.replace("set timeout=5", "set timeout=2")
    if "set timeout=" not in text:
        text = "set timeout=2\n" + text
    if "set default=" not in text:
        text = "set default=0\n" + text
    grub.write_text(text, encoding="utf-8")

    vmlinuz = root / "install.amd" / "vmlinuz"
    initrd = root / "install.amd" / "initrd.gz"
    if not vmlinuz.is_file() or not initrd.is_file():
        raise SystemExit("install.amd kernel or initrd is missing")


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(f"Usage: {argv[0]} <extracted-iso-root>", file=sys.stderr)
        return 2
    patch(Path(argv[1]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
