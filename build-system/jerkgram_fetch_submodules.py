#!/usr/bin/env python3
"""Materialize the git submodules the snapshot ships without gitlinks.

The published source tree keeps .gitmodules but no gitlink entries, so `git submodule update`
does nothing and Bazel fails on its local_repository paths. The pinned revisions below are the
ones recorded by the upstream Telegram release this fork is based on
(TelegramMessenger/Telegram-iOS, tag release-13.5, commit 4334a025cfdfcbf10ed5d98d5f07914797e7c19f).
"""

import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PINS = os.path.join(ROOT, 'build-system', 'jerkgram_submodules.json')


def run(arguments, cwd, check=True):
    return subprocess.run(arguments, cwd=cwd, check=check, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)


def fetch(entry):
    path = os.path.join(ROOT, entry['path'])
    if os.path.isdir(os.path.join(path, '.git')) or os.path.exists(os.path.join(path, 'WORKSPACE')):
        return '{}: present'.format(entry['path'])
    os.makedirs(path, exist_ok=True)
    if not os.path.isdir(os.path.join(path, '.git')):
        run(['git', 'init', '-q'], cwd=path)
        run(['git', 'remote', 'add', 'origin', entry['url']], cwd=path, check=False)
    result = run(['git', 'fetch', '--depth', '1', 'origin', entry['commit']], cwd=path, check=False)
    if result.returncode != 0:
        run(['git', 'fetch', 'origin', entry['commit']], cwd=path)
    run(['git', 'checkout', '-q', '--detach', 'FETCH_HEAD'], cwd=path)
    nested = run(['git', 'submodule', 'update', '--init', '--recursive', '--depth', '1'], cwd=path, check=False)
    status = 'ok' if nested.returncode == 0 else 'nested submodules failed'
    return '{}: {}'.format(entry['path'], status)


def main():
    entries = json.load(open(PINS))
    failed = 0
    for entry in entries:
        try:
            print(fetch(entry), flush=True)
        except subprocess.CalledProcessError as error:
            failed += 1
            print('{}: FAILED\n{}'.format(entry['path'], error.output or error))
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
