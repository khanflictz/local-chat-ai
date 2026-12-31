"""Prints the cells of an .xlsx workbook. Reads values and saved formulas only, never macros or outside links."""

import re
import sys
from xml.etree import ElementTree as ET  # nosec B405
from zipfile import ZipFile

BIGGEST = 80_000_000  # bytes once unpacked
LONGEST = 100_000  # letters printed


def parse(data):
    # Without a DTD there are no entities, so the usual XML attacks have nothing to work with.
    if b"<!DOCTYPE" in data or b"\0" in data:  # a zero byte means UTF-16, which could hide one
        raise ValueError("This kind of XML is not supported")
    return ET.fromstring(data)  # nosec B314 # noqa: S314


def text(element):
    return "".join(t.text or "" for t in element.findall(".//{*}t"))


def lines(path):
    with ZipFile(path) as z:
        if sum(i.file_size for i in z.infolist()) > BIGGEST:
            raise ValueError("Workbook too large")
        names = z.namelist()
        shared = [text(c) for c in parse(z.read("xl/sharedStrings.xml"))] if "xl/sharedStrings.xml" in names else []
        pages = sorted((int(m[1]), n) for n in names if (m := re.fullmatch(r"xl/worksheets/sheet(\d+)\.xml", n)))
        for number, name in pages:
            yield f"Sheet {number}"
            for row in parse(z.read(name)).findall(".//{*}row"):
                cells = []
                for c in row.findall("{*}c"):
                    value = c.findtext("{*}v", "")
                    if c.get("t") == "inlineStr":
                        value = text(c)
                    elif c.get("t") == "s" and value:
                        value = shared[int(value)]
                    value = value or c.findtext("{*}f", "")
                    if value:
                        cells.append(c.get("r", "") + "=" + value)
                if cells:
                    yield " | ".join(cells)


def main(path):
    size = 0
    for line in lines(path):
        size += len(line)
        if size > LONGEST:
            raise ValueError("Workbook has too much text")
        print(line)


if __name__ == "__main__":
    main(sys.argv[1])
