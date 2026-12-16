#!/usr/bin/env python3
"""CI-compatible styled A4 PDF generator from docs/guide/*_UserGuide.md (fallback when wordcraft-cli is absent)."""

import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCES = glob.glob(os.path.join(HERE, "*_UserGuide.md"))
if len(SOURCES) != 1:
    sys.exit("expected one *_UserGuide.md in " + HERE)
SRC = SOURCES[0]
OUT = os.path.abspath(os.path.join(HERE, "..", "..", os.path.basename(SRC)[:-3] + ".pdf"))


def parse_doc():
    raw = open(SRC, encoding="utf-8").read()
    m = re.match(r"---\n(.*?)\n---\n", raw, re.S)
    meta = dict(re.findall(r'^(\w+):\s*"?(.*?)"?\s*$', m.group(1), re.M)) if m else {}
    body = raw[m.end():] if m else raw
    body = body.replace("\\pagebreak", '<div style="page-break-before: always;"></div>').replace("\\blank", "<br/>")
    return meta, body


def render_pdf():
    try:
        import markdown
        from weasyprint import HTML
    except ImportError as exc:
        sys.exit(f"Missing PDF dependencies (install markdown & weasyprint): {exc}")

    meta, body = parse_doc()
    dark, mid, light = meta.get("palette", "2B1D52 6C5EB5 EEEBF8").split()
    html_body = markdown.markdown(body, extensions=["tables", "fenced_code"])
    cover_rel = meta.get("cover", "")
    cover_abs = os.path.abspath(os.path.join(HERE, cover_rel)) if cover_rel else ""
    cover_tag = f'<p style="text-align:center"><img src="file://{cover_abs}" style="max-width:92%;max-height:360pt;border-radius:6pt;"/></p>' if os.path.exists(cover_abs) else ""

    html = f"""<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8"/>
<style>
@page {{ size: A4; margin: 18mm; }}
body {{ font-family: "Helvetica Neue", Helvetica, Arial, sans-serif; font-size: 10.5pt; color: #222; line-height: 1.45; }}
h1 {{ color: #{dark}; font-size: 22pt; font-weight: 400; margin-top: 14pt; }}
h2 {{ color: #{mid}; font-size: 14pt; margin-top: 12pt; }}
h3 {{ color: #{dark}; font-size: 11.5pt; margin-top: 10pt; }}
table {{ width: 100%; border-collapse: collapse; margin: 10pt 0; font-size: 9.5pt; page-break-inside: avoid; }}
th {{ background: #{dark}; color: #fff; padding: 6pt; text-align: left; border: 0.75pt solid #{mid}; }}
td {{ padding: 5pt 6pt; border: 0.5pt solid #{mid}; vertical-align: top; }}
tr:nth-child(even) td {{ background: #{light}; }}
img {{ max-width: 100%; border-radius: 4pt; }}
code {{ font-family: Menlo, monospace; font-size: 9pt; background: #f4f4f6; padding: 1pt 3pt; border-radius: 3pt; }}
pre {{ background: #f4f4f6; padding: 8pt; border-radius: 4pt; font-size: 8.5pt; }}
.title-page {{ text-align: center; padding-top: 24pt; page-break-after: always; }}
.title {{ font-size: 36pt; color: #{dark}; margin-bottom: 6pt; }}
.subtitle {{ font-size: 14pt; color: #595959; margin-bottom: 6pt; }}
.edition {{ font-size: 15pt; color: #{mid}; font-weight: bold; margin-bottom: 24pt; }}
</style>
</head>
<body>
<div class="title-page">
  <div class="title">{meta.get("title", "User Guide")}</div>
  <div class="subtitle">{meta.get("subtitle", "")}</div>
  <div class="edition">User Guide</div>
  {cover_tag}
</div>
{html_body}
</body>
</html>"""

    HTML(string=html, base_url=HERE).write_pdf(OUT)
    print(f"wrote {OUT}")


if __name__ == "__main__":
    render_pdf()
