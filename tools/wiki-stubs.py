#!/usr/bin/env python3
"""The GitHub wiki's old pages, pointing at the website.

The owners' guides moved from the GitHub wiki to the website (docs/, VitePress,
https://open-hmg.github.io/HMG-API/). Head units, release notes and posts keep
linking to /wiki/<Page>, so the wiki stays, each old page a one-line pointer.

  tools/wiki-stubs.py stubs <dir>   write the pointer pages (and Home, _Footer) to <dir>
  tools/wiki-stubs.py check         each old page's new page exists in docs/
"""
import os
import sys

SITE = 'https://open-hmg.github.io/HMG-API/'
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# old wiki page -> page on the site (path under docs/, no .md)
PAGES = {
    'Home': 'index',
    'Supported-cars': 'guide/supported-cars',
    'Installing-HMG-API': 'guide/install',
    'Installing-with-Engineering-Mode': 'guide/install-engineering-mode',
    'Installing-and-removing-mods': 'guide/mods',
    'Using-the-HMG-API-app': 'guide/app',
    'Car-Report': 'guide/car-report',
    'Getting-help': 'guide/getting-help',
    'Troubleshooting': 'guide/troubleshooting',
    'Community-mods': 'mods/community',
    'What-mods-can-add': 'guide/what-mods-can-add',
    'When-two-mods-want-the-same-thing': 'guide/mod-conflicts',
    'What-HMG-API-never-does': 'guide/never-does',
    'Uninstalling': 'guide/uninstall',
    'Updating-the-head-unit-software': 'guide/updating-head-unit',
    'Making-mods': 'guide/making-mods',
    'Support': 'guide/support',
}
GENERATED = {'mods/community'}   # made at build time (tools/catalog.py site)


def url(page):
    return SITE if page == 'index' else SITE + page


def cmd_stubs(out):
    os.makedirs(out, exist_ok=True)
    for old, new in PAGES.items():
        title = old.replace('-', ' ')
        with open(os.path.join(out, old + '.md'), 'w') as f:
            f.write(f'# {title}\n\nThis page moved to the HMG-API website: **[{url(new)}]({url(new)})**\n')
    with open(os.path.join(out, '_Footer.md'), 'w') as f:
        f.write(f'The guides are on the [HMG-API website]({SITE}) now; these pages only point there.\n')
    print(f'{out}: {len(PAGES)} pages')


def cmd_check():
    bad = [f'{old} -> docs/{new}.md' for old, new in PAGES.items()
           if new not in GENERATED and not os.path.exists(os.path.join(ROOT, 'docs', new + '.md'))]
    for b in bad:
        print('missing:', b)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    if sys.argv[1:2] == ['stubs'] and len(sys.argv) == 3:
        cmd_stubs(sys.argv[2])
    elif sys.argv[1:] == ['check']:
        cmd_check()
    else:
        sys.exit(__doc__)
