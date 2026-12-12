#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
# SPDX-License-Identifier: AGPL-3.0-or-later

"""CHANGELOG entries as files: each PR adds its own entry in changelog.d/ instead of
editing CHANGELOG.md, so two PRs never touch the same lines (changelog.d/README.md).

usage: tools/changelog.py show
           what "## Unreleased" holds: CHANGELOG.md's own entries, then each changelog.d/
           file, oldest first (by the commit that added it; files git doesn't know yet last)
       tools/changelog.py release <version> [--date YYYY-MM-DD]
           the release PR's step: those entries go under "## <version> (<date>)" below an
           empty "## Unreleased", and the changelog.d/ files are deleted
       tools/changelog.py check [--base REF] [--skip]
           CI on a PR (.github/workflows/changelog.yml), against REF (default origin/main):
           no new entries under "## Unreleased" in CHANGELOG.md, every changelog.d/ file is
           an entry, and the PR adds, changes or deletes one (--skip: the no-changelog label)
"""
import datetime, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.environ.get('HMGAPI_CHANGELOG_REPO') or os.path.dirname(HERE)
DIR = 'changelog.d'
LOG = 'CHANGELOG.md'
KEEP = ('README.md',)   # in changelog.d/ but not an entry


def git(*a, check=True):
    r = subprocess.run(['git', '-C', REPO] + list(a), stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                       universal_newlines=True)
    if check and r.returncode != 0:
        sys.exit('git %s: %s' % (' '.join(a), r.stderr.strip()))
    return r.stdout


def fragments():
    """changelog.d/ entry files (repo-relative), oldest first"""
    d = os.path.join(REPO, DIR)
    names = sorted(n for n in os.listdir(d) if n.endswith('.md') and n not in KEEP) if os.path.isdir(d) else []
    def added(n):
        t = git('log', '--diff-filter=A', '--format=%ct', '--', DIR + '/' + n, check=False).split()
        return (0, int(t[-1]), n) if t else (1, 0, n)
    return [DIR + '/' + n for n in sorted(names, key=added)]


def problem(text):
    """why this file's text isn't an entry, or None"""
    body = text.strip('\n')
    if not body.strip():
        return 'it is empty'
    if not body.startswith('- '):
        return 'an entry starts with "- " (a list item, as in CHANGELOG.md)'
    if re.search(r'^#', body, re.M):
        return 'no headings: the release puts entries under its version'
    return None


def split(log):
    """(before Unreleased's entries, its entries, the rest from the next "## ")"""
    m = re.search(r'^## Unreleased[^\n]*\n', log, re.M)
    if not m:
        sys.exit('%s has no "## Unreleased" heading' % LOG)
    n = re.search(r'^## ', log[m.end():], re.M)
    end = m.end() + n.start() if n else len(log)
    return log[:m.end()], log[m.end():end], log[end:]


def entries(section):
    """a section's list items ("- ..." and their continuation lines, blank lines between indented paragraphs included)"""
    out, cur = [], None
    for line in section.split('\n'):
        if line.startswith('- '):
            cur = [line]
            out.append(cur)
        elif cur is not None and (line.startswith(' ') or line.startswith('\t')):
            cur.append(line)
        elif cur is not None and not line.strip():
            cur.append(line)   # kept only if an indented line follows (a second paragraph); trailing blanks go below
        else:
            cur = None
    return ['\n'.join(e).rstrip() for e in out]


def unreleased():
    log = open(os.path.join(REPO, LOG)).read()
    head, sec, rest = split(log)
    items = entries(sec)
    for f in fragments():
        t = open(os.path.join(REPO, f)).read()
        why = problem(t)
        if why:
            sys.exit('%s: %s' % (f, why))
        items.append(t.strip('\n'))
    return log, head, items, rest


def cmd_show():
    _, _, items, _ = unreleased()
    print('\n'.join(items) if items else '(nothing unreleased)')


def cmd_release(version, date):
    log, head, items, rest = unreleased()
    if not items:
        sys.exit('nothing unreleased: no entries for %s' % version)
    if re.search(r'^## %s[ (]' % re.escape(version), log, re.M):
        sys.exit('%s already has a "## %s" heading' % (LOG, version))
    new = head.rstrip('\n') + '\n\n## %s (%s)\n\n%s\n\n' % (version, date, '\n'.join(items)) + rest.lstrip('\n')
    open(os.path.join(REPO, LOG), 'w').write(new)
    gone = fragments()
    for f in gone:
        os.remove(os.path.join(REPO, f))
    print('%s: %d entries under "## %s (%s)"; %d changelog.d/ files removed' % (LOG, len(items), version, date, len(gone)))


def cmd_check(base, skip):
    bad = []
    mb = git('merge-base', base, 'HEAD').strip()
    changed = [l.split('\t') for l in git('diff', '--name-status', '--no-renames', mb, 'HEAD').splitlines() if l]
    # 1. nothing new under "## Unreleased" in CHANGELOG.md
    if any(p == LOG for _, p in changed):
        was = git('show', '%s:%s' % (mb, LOG), check=False)
        # more entries than before (rewording one that's there is fine)
        old = entries(split(was)[1]) if was else []
        now = entries(split(open(os.path.join(REPO, LOG)).read())[1])
        new = [e for e in now if e not in old] if len(now) > len(old) else []
        if new:
            bad.append('%s: %d new entr%s under "## Unreleased". Put each in a file of its own in %s/ instead '
                       '(%s/README.md says how); the first line was:\n      %s'
                       % (LOG, len(new), 'y' if len(new) == 1 else 'ies', DIR, DIR, new[0].split('\n')[0]))
    # 2. every entry file is an entry
    for f in fragments():
        why = problem(open(os.path.join(REPO, f)).read())
        if why:
            bad.append('%s: %s' % (f, why))
    # 3. the PR has an entry (added, changed or removed: a release removes them), unless skipped
    mine = [p for _, p in changed if p.startswith(DIR + '/') and p.endswith('.md') and os.path.basename(p) not in KEEP]
    if not mine and not skip:
        bad.append('no %s/ entry: add a file there with the change in a line or two, as owners will read it '
                   '(%s/README.md). Nothing an owner would notice? A maintainer adds the no-changelog label.' % (DIR, DIR))
    for b in bad:
        print('FAIL  ' + b)
    if not bad:
        print('ok    changelog: %s' % ('skipped (no-changelog)' if skip and not mine else ', '.join(mine)))
    return 1 if bad else 0


def main(a):
    if a[:1] == ['show']:
        return cmd_show()
    if a[:1] == ['release'] and len(a) >= 2:
        date = datetime.date.today().isoformat()
        if '--date' in a:
            date = a[a.index('--date') + 1]
        return cmd_release(a[1], date)
    if a[:1] == ['check']:
        base = a[a.index('--base') + 1] if '--base' in a else 'origin/main'
        return cmd_check(base, '--skip' in a)
    sys.exit(__doc__)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
