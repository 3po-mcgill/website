#!/usr/bin/env python3
"""
Pull original-format images from the old Squarespace site (3po.ca) into
images/squarespace/.

How it works:
  1. Reads the site's sitemap.xml to get the list of public page URLs.
  2. Fetches each page's HTML and pulls out every images.squarespace-cdn.com
     asset URL referenced (img src/srcset, background-image, JSON data, etc).
  3. Strips the `?format=...` sizing param so we hit the CDN for the
     unscaled asset, and requests it with an Accept header that excludes
     image/webp -- Squarespace's CDN does content negotiation based on the
     Accept header, so this makes it hand back the originally uploaded
     JPEG/PNG/GIF instead of a transcoded .webp copy.
  4. Saves each file under images/squarespace/ using its original filename
     (decoded, spaces/plus signs restored), skipping ones already present.

Usage:
  python3 scripts/pull_squarespace_images.py

Re-run any time -- it skips files it already downloaded.
"""

import re
import sys
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

SITE_ROOT = "https://www.3po.ca"
SITEMAP_URL = f"{SITE_ROOT}/sitemap.xml"
OUT_DIR = Path(__file__).resolve().parent.parent / "images" / "squarespace"

# Explicit Accept header with no image/webp or */* wildcard so the CDN's
# content negotiation falls back to the original uploaded format.
ORIGINAL_FORMAT_HEADERS = {
    "Accept": "image/jpeg,image/png,image/gif,image/svg+xml",
    "User-Agent": "Mozilla/5.0 (compatible; image-export-script/1.0)",
}
PAGE_HEADERS = {
    "User-Agent": "Mozilla/5.0 (compatible; image-export-script/1.0)",
}

CDN_URL_RE = re.compile(
    r'https://images\.squarespace-cdn\.com/[^\s"\'<>)&]+'
)


def fetch(url, headers):
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=30) as resp:
        return resp.read(), dict(resp.headers)


def get_page_urls():
    xml_bytes, _ = fetch(SITEMAP_URL, PAGE_HEADERS)
    ns = {"sm": "http://www.sitemaps.org/schemas/sitemap/0.9"}
    root = ET.fromstring(xml_bytes)
    urls = [el.text.strip() for el in root.findall(".//sm:loc", ns)]
    if SITE_ROOT + "/" not in urls:
        urls.insert(0, SITE_ROOT + "/")
    return urls


def extract_image_urls(html):
    found = set()
    for match in CDN_URL_RE.findall(html):
        base = match.split("?")[0]
        found.add(base)
    return found


def local_filename(cdn_url):
    path = urllib.parse.urlparse(cdn_url).path
    name = path.rsplit("/", 1)[-1]
    name = urllib.parse.unquote_plus(name)
    return name


def download_image(cdn_url, dest_dir):
    name = local_filename(cdn_url)
    dest = dest_dir / name
    if dest.exists():
        return dest, "skipped (already exists)"

    try:
        data, headers = fetch(cdn_url, ORIGINAL_FORMAT_HEADERS)
    except Exception as e:
        return None, f"FAILED: {e}"

    content_type = headers.get("Content-Type", "")
    if "webp" in content_type:
        return None, f"FAILED: server still returned webp ({cdn_url})"

    dest.write_bytes(data)
    size_kb = len(data) / 1024
    return dest, f"ok ({size_kb:.0f} KB, {content_type})"


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    print(f"Fetching sitemap: {SITEMAP_URL}")
    page_urls = get_page_urls()
    print(f"Found {len(page_urls)} pages")

    all_image_urls = set()
    for i, page_url in enumerate(page_urls, 1):
        try:
            html_bytes, _ = fetch(page_url, PAGE_HEADERS)
        except Exception as e:
            print(f"  [{i}/{len(page_urls)}] {page_url}: FAILED to fetch page ({e})")
            continue
        html = html_bytes.decode("utf-8", errors="ignore")
        found = extract_image_urls(html)
        all_image_urls |= found
        print(f"  [{i}/{len(page_urls)}] {page_url}: {len(found)} images")
        time.sleep(0.3)

    print(f"\n{len(all_image_urls)} unique images found across the site.")
    print(f"Downloading originals into {OUT_DIR}/ ...\n")

    ok, skipped, failed = 0, 0, 0
    for i, url in enumerate(sorted(all_image_urls), 1):
        dest, status = download_image(url, OUT_DIR)
        print(f"  [{i}/{len(all_image_urls)}] {local_filename(url)}: {status}")
        if dest is None:
            failed += 1
        elif "skipped" in status:
            skipped += 1
        else:
            ok += 1
        time.sleep(0.2)

    print(f"\nDone. {ok} downloaded, {skipped} already present, {failed} failed.")
    if failed:
        sys.exit(1)


if __name__ == "__main__":
    main()
