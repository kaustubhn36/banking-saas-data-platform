"""
Renders the lab pictures (simplified illustrations of the Azure portal and terminals).

Each module_XX.py file defines IMAGES = {"file-name": html}. This script renders
every one of them to docs/images/module-XX/<file-name>.png with Playwright.
The pictures are generated from this source, so they can be fixed and re-rendered
like code. GitHub Actions runs it (.github/workflows/render-lab-pictures.yml).

Run locally:
    pip install playwright && python -m playwright install --with-deps chromium
    python tools/lab-pictures/render.py
"""

import importlib.util
import pathlib
import sys

from playwright.sync_api import sync_playwright

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parent.parent

CSS = """
*{box-sizing:border-box} body{margin:0;font-family:'Liberation Sans',Arial,sans-serif;background:#fff;color:#1b1b1b;width:1350px}
.top{background:#1b1b1b;color:#fff;height:60px;display:flex;align-items:center;padding:0 22px;gap:40px}
.top b{font-size:19px;font-weight:600}.search{background:#3b3b3b;color:#cfcfcf;border-radius:4px;padding:8px 18px;width:600px;font-size:17px}
.top .ill{margin-left:auto;color:#cfcfcf;font-size:15px}
.page{padding:16px 24px 20px}
.crumb{color:#0f6cbd;font-size:17px;margin-bottom:6px}
h1{font-size:28px;font-weight:600;margin:4px 0 14px}
h2{font-size:19px;font-weight:600;margin:16px 0 8px}
.cols{display:flex;gap:24px}
.nav{width:260px;border-right:1px solid #e1e1e1;font-size:16px}
.nav div{padding:7px 10px}.nav .on{background:#e8f1fb;border-left:3px solid #0f6cbd;font-weight:600}
.nav .grp{color:#616161;font-weight:600;font-size:14px;margin-top:6px}
.main{flex:1}
table{border-collapse:collapse;width:100%;font-size:16px}
th{background:#f3f3f3;text-align:left;padding:9px 14px;font-weight:600}
td{padding:9px 14px;border-bottom:1px solid #e6e6e6}
.field{display:flex;align-items:center;margin:9px 0;font-size:16px}
.field .l{width:250px;font-weight:600}
.input{border:1px solid #8a8a8a;border-radius:4px;padding:7px 12px;min-width:330px;background:#fff}
.btn{display:inline-block;background:#0f6cbd;color:#fff;border-radius:4px;padding:8px 20px;font-weight:600;font-size:16px}
.btn2{display:inline-block;border:1px solid #8a8a8a;border-radius:4px;padding:8px 20px;font-size:16px;background:#fff}
.hl{outline:3px solid #d13438;outline-offset:3px;border-radius:4px}
.m{display:inline-flex;align-items:center;justify-content:center;width:30px;height:30px;border-radius:50%;background:#d13438;color:#fff;font-weight:700;font-size:16px;margin-left:12px;vertical-align:middle}
.note{background:#fff4ce;border:1px solid #f2d675;border-radius:4px;padding:14px 22px;font-size:16px;line-height:1.55;margin-top:16px}
.ok{background:#dff6dd;border:1px solid #9fd89f;border-radius:4px;padding:12px 20px;font-size:16px;margin-top:14px}
.legend{margin:18px 24px 22px;background:#fff4ce;border:1px solid #f2d675;border-radius:4px;padding:10px 18px;font-size:16px}
.radio{display:flex;align-items:center;gap:10px;margin:8px 0;font-size:16px}
.dot{width:18px;height:18px;border-radius:50%;border:2px solid #616161;display:inline-block}
.dot.on{border:6px solid #0f6cbd}
.chk{width:18px;height:18px;border:2px solid #0f6cbd;background:#0f6cbd;color:#fff;font-size:13px;display:inline-flex;align-items:center;justify-content:center;border-radius:3px}
.tag{display:inline-block;background:#f0f0f0;border-radius:12px;padding:3px 12px;margin:3px 6px 3px 0;font-size:15px}
.muted{color:#616161}
.dlg{border:1px solid #c8c8c8;border-radius:6px;box-shadow:0 6px 24px rgba(0,0,0,.18);padding:22px 28px;width:760px;margin:20px auto;background:#fff}
.term{background:#0c0c0c;color:#e6e6e6;font-family:'Liberation Mono','DejaVu Sans Mono',monospace;font-size:15.5px;line-height:1.5;padding:16px 22px;white-space:pre;min-height:520px}
.tbar{background:#2d2d2d;color:#ddd;padding:8px 22px;font-size:15px;display:flex;gap:18px;align-items:center}
.g{color:#6cd36c}.y{color:#f2d675}.c{color:#5fc8ff}.r{color:#ff7b7b}.d{color:#8a8a8a}
.vs{background:#1f1f1f}.vsbar{background:#181818;color:#ccc;padding:9px 22px;font-size:15px}
"""

def top(right="Simplified illustration"):
    return f'<div class="top"><b>Azure portal</b><div class="search">Search resources, services, and docs (G+/)</div><div class="ill">{right}</div></div>'

def portal(crumb, title, body, legend):
    return f'{top()}<div class="page"><div class="crumb">{crumb}</div><h1>{title}</h1>{body}</div><div class="legend">{legend}</div>'

def terminal(bar, text, legend, vs=False):
    head = (f'<div class="vsbar">Visual Studio Code · TERMINAL · {bar}</div>' if vs
            else f'{top()}<div class="tbar"><span>Bash ▾</span><span>⟳</span><span>⚙</span><span class="d">{bar}</span></div>')
    return f'{head}<div class="term">{text}</div><div class="legend">{legend}</div>'


def load_module(path):
    spec = importlib.util.spec_from_file_location(path.stem, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main():
    sys.path.insert(0, str(HERE))
    files = sorted(HERE.glob("module_*.py"))
    with sync_playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_page(viewport={"width": 1350, "height": 780}, device_scale_factor=1)
        for f in files:
            number = f.stem.split("_")[1]
            out_dir = REPO / "docs" / "images" / f"module-{number}"
            out_dir.mkdir(parents=True, exist_ok=True)
            for name, html in load_module(f).IMAGES.items():
                page.set_viewport_size({"width": 1350, "height": 780})
                page.set_content(f"<html><head><meta charset='utf-8'><style>{CSS}</style></head><body>{html}</body></html>")
                height = max(780, page.evaluate("document.body.scrollHeight"))
                page.set_viewport_size({"width": 1350, "height": height})
                page.screenshot(path=str(out_dir / f"{name}.png"), full_page=True)
                print(f"rendered {out_dir.relative_to(REPO)}/{name}.png")
        browser.close()


if __name__ == "__main__":
    main()
