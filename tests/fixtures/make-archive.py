#!/usr/bin/python3 -I
"""make-archive.py OUT.tar.gz SPEC...: a stand-in for GitHub's archive of the wallpapers.
SPEC is PATH=TEXT (a file), PATH@TARGET (a symbolic link), PATH%TARGET (a hard link) or PATH/ (a
folder). A path is put under the top folder top/, unless it starts with a colon: then it is written
as it stands, to make archives nobody should unpack."""
import io
import re
import sys
import tarfile

with tarfile.open(sys.argv[1], "w:gz") as tar:
    for spec in sys.argv[2:]:
        path, kind, value = re.fullmatch(r"([^=@%]+)([=@%]?)(.*)", spec, re.S).groups()
        info = tarfile.TarInfo(path[1:] if path.startswith(":") else "top/" + path)
        data = value.encode() if kind == "=" else b""
        if kind in ("@", "%"):
            info.type, info.linkname = (tarfile.SYMTYPE if kind == "@" else tarfile.LNKTYPE), value
        elif not kind:
            info.type = tarfile.DIRTYPE
        info.size = len(data)
        tar.addfile(info, io.BytesIO(data))
