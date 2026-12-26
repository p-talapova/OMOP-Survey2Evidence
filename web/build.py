"""Build only the public demo pages from verified synthetic results."""
import csv
from html.parser import HTMLParser
import json
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
DEMO = ROOT / "results/python_demo"
SITE = ROOT / "_site"
PAGES = {"index.html", "guide.html", "optimizer.html"}


def explorer():
    manifest = json.loads((DEMO / "manifest.json").read_text(encoding="utf-8"))
    if manifest["mode"] != "check" or not manifest["clinical"]:
        raise ValueError("Run the synthetic check before building the explorer")
    # The twelve narratives correspond to the frozen fixture. Fail closed if
    # evidence rules, subject IDs, or the denominator ever drift from the text.
    expected = {102: [3], 103: [1, 3, 12], 104: [1], 105: [1, 2, 3, 7, 12],
                106: [3], 107: [1, 2, 7], 108: list(range(1, 13))}
    groups = {key: [] for key in expected}
    with (DEMO / "synthetic_cohort.csv").open(encoding="utf-8", newline="") as stream:
        for row in csv.DictReader(stream):
            code = int(row["cohort_definition_id"])
            if code in groups:
                groups[code].append(int(row["subject_id"]))
    if groups != expected:
        raise ValueError("Update the worked example to match the synthetic cohort")
    html = (ROOT / "web/index.html").read_text(encoding="utf-8")
    return html.replace("__COHORTS__", json.dumps(groups))


class Page(HTMLParser):
    def __init__(self, source):
        super().__init__()
        self.ids, self.links = set(), []
        self.feed(source)
        self.close()

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if "id" in attrs:
            ident = attrs["id"]
            if ident in self.ids:
                raise ValueError(f"Duplicate HTML id {ident}")
            self.ids.add(ident)
        if tag == "a" and "href" in attrs:
            self.links.append(attrs["href"])


def main():
    optimizer = (ROOT / "results/optimizer/Survey2Evidence_Optimizer.html").read_text(encoding="utf-8")
    # Standalone optimizer reports link back to the public guide. Hosted pages
    # use relative URLs so the site works at any GitHub Pages base path.
    optimizer = optimizer.replace("https://p-talapova.github.io/OMOP-Survey2Evidence/", "./")
    source = {"index.html": explorer(), "optimizer.html": optimizer,
              "guide.html": (ROOT / "Survey2Evidence_Guide.html").read_text(encoding="utf-8")}
    pages = {name: Page(html) for name, html in source.items()}
    for name, page in pages.items():
        if any(k in source[name] for k in ("__COHORTS__", "__SURVEY_DATA__", "observation_ids")):
            raise ValueError(f"Unexpected data or an unrendered template in {name}")
        for link in page.links:
            url = urlsplit(link)
            if url.scheme in ("https", "http", "mailto"):
                continue
            target = (url.path.removeprefix("./") or "index.html") if url.path else name
            if target not in PAGES or (url.fragment and url.fragment not in pages[target].ids):
                raise ValueError(f"Broken link in {name}: {link}")
    SITE.mkdir(exist_ok=True)
    if SITE.is_symlink() or any(p.name not in PAGES or p.is_symlink() for p in SITE.iterdir()):
        raise ValueError("Use a clean _site directory for the three public pages")
    for name, html in source.items():
        (SITE / name).write_text(html, encoding="utf-8", newline="\n")
    print("Verified public pages:", ", ".join(sorted(PAGES)))


if __name__ == "__main__":
    main()
