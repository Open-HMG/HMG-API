#!/usr/bin/env python3
"""Check every internal #anchor link in the built VitePress site (docs/.vitepress/dist).

VitePress's ignoreDeadLinks checks page paths only, not #fragment anchors.
This script parses every rendered HTML page in dist, collects all element ids,
and verifies every internal href with a #fragment points to an existing id on its target page.
"""
from html.parser import HTMLParser
import os
import posixpath
import sys
from urllib.parse import unquote, urlsplit

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIST = os.path.join(ROOT, 'docs', '.vitepress', 'dist')
BASE = '/HMG-API/'


class PageParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.links = []

    def handle_starttag(self, tag, attrs):
        d = dict(attrs)
        if d.get('id'):
            self.ids.add(d['id'])
        if tag == 'a' and d.get('href'):
            self.links.append(d['href'])


def resolve_html(dist, route):
    """Map a clean URL route (relative to dist, no leading /) to its built .html file."""
    route = route.strip('/')
    candidates = [
        os.path.join(dist, 'index.html') if not route else os.path.join(dist, route + '.html'),
        os.path.join(dist, route, 'index.html'),
    ]
    for c in candidates:
        if os.path.isfile(c):
            return os.path.normpath(c)
    return None


def main():
    dist = sys.argv[1] if len(sys.argv) > 1 else DIST
    if not os.path.isdir(dist):
        sys.exit(f'missing built site: {dist} (run npm run docs:build first)')

    pages = {}
    for dp, _, fns in os.walk(dist):
        for fn in fns:
            if not fn.endswith('.html'):
                continue
            full = os.path.normpath(os.path.join(dp, fn))
            p = PageParser()
            with open(full, encoding='utf-8') as f:
                p.feed(f.read())
            pages[full] = p

    bad = []
    checked = 0
    for src, p in sorted(pages.items()):
        rel = os.path.relpath(src, dist)
        src_dir = '' if rel == 'index.html' else os.path.dirname(rel)
        for href in p.links:
            parts = urlsplit(href)
            if parts.scheme or parts.netloc or not parts.fragment:
                continue
            frag = unquote(parts.fragment)
            path = parts.path
            if not path:
                target = src
            else:
                if path.startswith(BASE):
                    route = path[len(BASE):]
                elif path.startswith('/'):
                    route = path.lstrip('/')
                else:
                    route = posixpath.normpath(posixpath.join(src_dir, path))
                target = resolve_html(dist, route)
            checked += 1
            if not target or target not in pages:
                bad.append(f'{rel}: broken link target {href}')
            elif frag not in pages[target].ids:
                trel = os.path.relpath(target, dist)
                bad.append(f'{rel}: missing anchor #{frag} on {trel} (from {href})')

    if bad:
        for line in bad:
            print('FAIL ', line)
        sys.exit(1)
    print(f'ok: {checked} internal anchor links checked across {len(pages)} pages')


if __name__ == '__main__':
    main()
