"""Builds the operator manual's PDF (ticket 57).

    python tools/build_manual.py [--edge <msedge.exe>]

Reads deploy/OPERATOR_MANUAL.md (Thai), writes deploy/OPERATOR_MANUAL.html next
to it and prints that to deploy/OPERATOR_MANUAL.pdf (A4) with Microsoft Edge in
headless mode. Python standard library only. The Markdown is the small subset
the manual uses: headings, paragraphs, bulleted and numbered lists (one level
of nesting), images on a line of their own (the alt text is the caption), a
"> " note box, a "| a | b |" table (header row, "|---|" rule, body rows),
**bold** and `code`.

The text is set in the game's own Noto Sans Thai (assets/font), so the PDF
looks the same on any PC; symbols it lacks (the warning sign, the arrows) fall
back to the system font. Rebuild the PDF after editing the Markdown or the
screenshots in deploy/manual/, and commit both.
"""

import argparse
import html
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "deploy" / "OPERATOR_MANUAL.md"
HTML_OUT = ROOT / "deploy" / "OPERATOR_MANUAL.html"
PDF_OUT = ROOT / "deploy" / "OPERATOR_MANUAL.pdf"
FONT = ROOT / "assets" / "font" / "NotoSansThai-Regular.ttf"
EDGE_PATHS = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
]

CSS = """
@font-face { font-family: "Noto Sans Thai"; src: url("%(font)s"); }
@page { size: A4; margin: 16mm 15mm 16mm 15mm; }
body { font-family: "Noto Sans Thai", "Segoe UI", "Segoe UI Symbol", sans-serif;
       font-size: 11.5pt; line-height: 1.6; color: #111; }
h1 { font-size: 21pt; margin: 0 0 6pt; color: #12305e; }
h2 { font-size: 15pt; margin: 18pt 0 6pt; color: #12305e; border-bottom: 1.5pt solid #12305e;
     padding-bottom: 2pt; page-break-after: avoid; }
p { margin: 5pt 0; }
ul, ol { margin: 4pt 0 6pt; padding-left: 20pt; }
li { margin: 2pt 0; }
figure { margin: 8pt 0 10pt; text-align: center; page-break-inside: avoid; }
figure img { width: 100%%; max-width: 165mm; border: 0.75pt solid #999; border-radius: 3pt; }
figcaption { font-size: 9.5pt; color: #444; margin-top: 2pt; }
.note { border: 1.5pt solid #d9a400; background: #fff7d6; border-radius: 4pt;
        padding: 6pt 10pt; margin: 8pt 0 10pt; page-break-inside: avoid; }
code { font-family: Consolas, monospace; font-size: 9.5pt; background: #eee; padding: 0 2pt; }
table { border-collapse: collapse; margin: 6pt 0 10pt; page-break-inside: avoid; font-size: 10.5pt; }
th, td { border: 0.75pt solid #999; padding: 2pt 7pt; text-align: left; vertical-align: top; }
th { background: #e6edf7; color: #12305e; }
"""


def table_cells(line):
    return [cell.strip() for cell in line.strip().strip("|").split("|")]


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", text)
    return text


def blocks_to_html(lines):
    """Converts the manual's Markdown lines to HTML."""
    out = []
    lists = []  # stack of (tag, indent)

    def close_lists(to_indent=-1):
        while lists and lists[-1][1] > to_indent:
            out.append("</li></%s>" % lists.pop()[0])

    paragraph = []

    def flush_paragraph():
        if paragraph:
            out.append("<p>%s</p>" % inline(" ".join(paragraph)))
            paragraph.clear()

    i = 0
    while i < len(lines):
        line = lines[i].rstrip("\n")
        stripped = line.strip()
        if not stripped:
            flush_paragraph()
            i += 1
            # A blank line ends a list only if what follows isn't more of it.
            nxt = next((l for l in lines[i:] if l.strip()), "")
            if lists and not re.match(r"\s*([-*]|\d+\.)\s", nxt):
                close_lists()
            continue
        if stripped.startswith(">"):
            flush_paragraph()
            close_lists()
            note = []
            while i < len(lines) and lines[i].strip().startswith(">"):
                note.append(re.sub(r"^\s*>\s?", "", lines[i].rstrip("\n")))
                i += 1
            out.append('<div class="note">%s</div>' % blocks_to_html(note))
            continue
        if stripped.startswith("|"):
            flush_paragraph()
            close_lists()
            rows = []
            while i < len(lines) and lines[i].strip().startswith("|"):
                rows.append(lines[i])
                i += 1
            body = [r for r in rows[1:] if not re.match(r"\s*\|[\s|:-]+\|\s*$", r)]
            out.append("<table><tr>%s</tr>%s</table>" % (
                "".join("<th>%s</th>" % inline(c) for c in table_cells(rows[0])),
                "".join("<tr>%s</tr>" % "".join("<td>%s</td>" % inline(c) for c in table_cells(r))
                        for r in body)))
            continue
        heading = re.match(r"(#{1,3})\s+(.*)", stripped)
        if heading:
            flush_paragraph()
            close_lists()
            level = len(heading.group(1))
            out.append("<h%d>%s</h%d>" % (level, inline(heading.group(2)), level))
            i += 1
            continue
        image = re.match(r"!\[([^\]]*)\]\(([^)]+)\)$", stripped)
        if image:
            flush_paragraph()
            close_lists()
            out.append('<figure><img src="%s" alt=""><figcaption>%s</figcaption></figure>'
                       % (html.escape(image.group(2)), inline(image.group(1))))
            i += 1
            continue
        item = re.match(r"(\s*)([-*]|\d+\.)\s+(.*)", line)
        if item:
            flush_paragraph()
            indent = len(item.group(1))
            tag = "ol" if item.group(2)[0].isdigit() else "ul"
            if lists and indent < lists[-1][1]:
                close_lists(indent)
            if not lists or indent > lists[-1][1]:
                out.append("<%s>" % tag)
                lists.append((tag, indent))
                out.append("<li>%s" % inline(item.group(3)))
            else:
                out.append("</li><li>%s" % inline(item.group(3)))
            i += 1
            continue
        if lists and line.startswith(" "):
            # A wrapped continuation of a list item.
            out.append(" " + inline(stripped))
            i += 1
            continue
        close_lists()
        paragraph.append(stripped)
        i += 1
    flush_paragraph()
    close_lists()
    return "\n".join(out)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--edge", help="path to msedge.exe")
    args = parser.parse_args()

    lines = SOURCE.read_text(encoding="utf-8").splitlines(keepends=True)
    title = next((l[2:].strip() for l in lines if l.startswith("# ")), "Operator manual")
    font_url = os.path.relpath(FONT, HTML_OUT.parent).replace(os.sep, "/")
    page = ('<!DOCTYPE html>\n<html lang="th"><head><meta charset="utf-8"><title>%s</title>'
            "<style>%s</style></head><body>\n%s\n</body></html>\n"
            % (html.escape(title), CSS % {"font": font_url}, blocks_to_html(lines)))
    HTML_OUT.write_text(page, encoding="utf-8", newline="\n")

    edge = args.edge or next((p for p in EDGE_PATHS if os.path.exists(p)), None)
    if not edge:
        sys.exit("Microsoft Edge not found; give --edge <path to msedge.exe>.")
    if PDF_OUT.exists():
        PDF_OUT.unlink()
    subprocess.run([edge, "--headless", "--disable-gpu", "--no-pdf-header-footer",
                    "--allow-file-access-from-files", "--print-to-pdf=%s" % PDF_OUT,
                    HTML_OUT.as_uri()], check=False, capture_output=True, timeout=120)
    if not PDF_OUT.exists():
        sys.exit("Edge did not write %s" % PDF_OUT)
    print("Wrote %s (%d KB)" % (PDF_OUT, PDF_OUT.stat().st_size // 1024))


if __name__ == "__main__":
    main()
