import re
import sys
from copy import copy
from pathlib import Path
from zipfile import ZipFile


def stamp_toc(archive: Path, version: str) -> None:
    toc_path = "RogueLedger/RogueLedger.toc"
    stamped_archive = archive.with_suffix(".tmp")
    try:
        with ZipFile(archive) as source:
            toc, count = re.subn(
                rb"(?m)^## Version:[^\r\n]*",
                b"## Version: " + version.encode("ascii"),
                source.read(toc_path),
            )
            if count != 1:
                raise ValueError("The archived TOC must declare exactly one Version.")
            with ZipFile(stamped_archive, "w") as output:
                output.comment = source.comment
                for entry in source.infolist():
                    contents = toc if entry.filename == toc_path else source.read(entry)
                    output.writestr(copy(entry), contents)
        stamped_archive.replace(archive)
    finally:
        stamped_archive.unlink(missing_ok=True)


if __name__ == "__main__":
    stamp_toc(Path(sys.argv[1]), sys.argv[2])
