#!/usr/bin/env python3
"""Extract unreviewed image leads from public HTML pages; never fetch images."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from html.parser import HTMLParser
import json
from urllib.parse import urljoin, urlsplit
from urllib.request import Request, urlopen

MAX_HTML_BYTES = 2 * 1024 * 1024


class ImageLinks(HTMLParser):
    def __init__(self, base_url, limit):
        super().__init__(convert_charrefs=True)
        self.base_url = base_url
        self.limit = limit
        self.images = []
        self.seen = set()

    def add(self, value, kind, alt=""):
        url = urljoin(self.base_url, value.strip())
        if urlsplit(url).scheme not in ("http", "https"):
            return
        if url in self.seen or len(self.images) >= self.limit:
            return
        self.seen.add(url)
        self.images.append({"image_url": url, "discovered_in": kind,
                            "text_hint": alt, "visual_status": "unreviewed"})

    def handle_starttag(self, tag, attrs):
        data = dict(attrs)
        if tag == "meta" and data.get("property", data.get("name", "")).lower() in (
                "og:image", "og:image:url", "twitter:image", "twitter:image:src"):
            if data.get("content"):
                self.add(data["content"], "metadata")
        if tag == "img":
            for key in ("data-src", "data-original", "src"):
                if data.get(key):
                    self.add(data[key], key, data.get("alt", ""))
        if tag in ("img", "source"):
            for candidate in data.get("srcset", "").split(","):
                parts = candidate.strip().split()
                if parts and not parts[0].startswith("data:"):
                    self.add(parts[0], "srcset", data.get("alt", ""))
        if tag == "a" and data.get("href"):
            path = urlsplit(data["href"]).path.lower()
            if path.endswith((".png", ".jpg", ".jpeg", ".gif", ".webp", ".avif")):
                self.add(data["href"], "image-link")


def collect(page_url, limit):
    result = {"source_page": page_url, "images": [], "visual_status": "unreviewed"}
    try:
        if urlsplit(page_url).scheme not in ("https", "http"):
            raise ValueError("Only public HTTP(S) source pages are accepted")
        request = Request(page_url, headers={"User-Agent": "GameArtReferenceResearch/1.0"})
        with urlopen(request, timeout=12) as response:
            result["resolved_page"] = response.url
            if response.headers.get_content_type() != "text/html":
                raise ValueError("Source is not HTML; use the appropriate read-only viewer")
            raw = response.read(MAX_HTML_BYTES + 1)
            if len(raw) > MAX_HTML_BYTES:
                raise ValueError("HTML exceeds the 2 MiB read limit")
            parser = ImageLinks(response.url, limit)
            parser.feed(raw.decode(response.headers.get_content_charset() or "utf-8", errors="replace"))
            result["images"] = parser.images
    except Exception as exc:
        result["error"] = f"{type(exc).__name__}: {exc}"
    return result


def bounded_limit(value):
    number = int(value)
    if not 1 <= number <= 60:
        raise argparse.ArgumentTypeError("limit must be between 1 and 60")
    return number


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("urls", nargs="+", help="Public author/source pages; at most 8 per batch")
    parser.add_argument("--limit", type=bounded_limit, default=12, help="Maximum image leads per page")
    args = parser.parse_args()
    if len(args.urls) > 8:
        parser.error("Use at most 8 source pages per batch")
    with ThreadPoolExecutor(max_workers=min(4, len(args.urls))) as pool:
        results = list(pool.map(lambda url: collect(url, args.limit), args.urls))
    print(json.dumps({"pages": results, "note": "URLs are leads, not visually verified references."},
                     ensure_ascii=False, indent=2))
    return 0 if any(page["images"] for page in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
