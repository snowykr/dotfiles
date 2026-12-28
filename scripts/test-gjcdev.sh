#!/bin/sh
set -eu
repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
python3 - "$repo/scripts/update-gjcdev.mjs" <<'PY'
import os
from pathlib import Path
import subprocess
import sys
import tempfile

upstream = 'https://github.com/Yeachan-Heo/gajae-code'
cli = Path('packages/coding-agent/src/cli.ts')
with tempfile.TemporaryDirectory(prefix='gjcdev tests ') as temp:
    root = Path(temp).resolve()
    seed, remote = root / 'seed', root / 'remote.git'
    log = root / 'calls'
    env = {
        'HOME': str(root), 'PATH': f'{root}:{os.environ["PATH"]}', 'LC_ALL': 'C',
        'GIT_CONFIG_NOSYSTEM': '1', 'GIT_CONFIG_GLOBAL': str(root / 'gitconfig'),
        'GIT_ALLOW_PROTOCOL': 'file', 'GIT_TERMINAL_PROMPT': '0',
    }
    # Never contact GitHub or install packages. Record argv and the actual build directory.
    bun = root / 'bun'
    bun.write_text('''#!/bin/sh
printf '%s|%s|%s|%s\\n' "$PWD" "$#" "$1" "$2" >> "$HOME/calls"
[ "$1" != "$FAIL_STAGE" ]
''')
    bun.chmod(0o755)

    def git(path, *args):
        return subprocess.check_output(['git', *args], cwd=path, env=env, text=True).strip()

    def update(path, *extra, success=False, calls=0, **variables):
        log.write_text('')
        result = subprocess.run(['node', sys.argv[1], path, *extra], cwd=root,
                                env={**env, **variables}, capture_output=True, text=True)
        if (result.returncode == 0) != success or (not success and not result.stderr.strip()):
            raise AssertionError(f'{path} {extra} exited {result.returncode}: {result.stderr}')
        expected = [f'{path}|2|install|--frozen-lockfile', f'{path}|2|run|build:native'][:calls]
        if log.read_text().splitlines() != expected:
            raise AssertionError(f'{path}: expected {expected}, got {log.read_text()!r}')

    def publish(text):
        (seed / cli).write_text(text)
        git(seed, 'add', '.')
        git(seed, 'commit', '-qm', text)
        git(seed, 'push', '-q', str(remote), 'dev')
        return git(seed, 'rev-parse', 'HEAD')

    def snapshot(path):
        return (git(path, 'rev-parse', 'HEAD', 'origin/dev'), git(path, 'branch', '--show-current'),
                git(path, 'status', '--porcelain'), git(path, 'diff', 'HEAD'),
                git(path, 'config', '--get', 'remote.origin.url'))

    git(root, 'config', '--global', 'clone.defaultRemoteName', 'upstream')
    git(root, 'config', '--global', 'user.name', 'Test')
    git(root, 'config', '--global', 'user.email', 'test@example.invalid')
    git(root, 'config', '--global', f'url.{remote.as_uri()}.insteadOf', upstream)
    git(root, 'init', '-q', '--bare', '-b', 'dev', str(remote))
    git(root, 'init', '-q', '-b', 'dev', str(seed))
    (seed / cli).parent.mkdir(parents=True)
    (seed / 'package.json').write_text('{}')
    first = publish('first')
    target = root / 'nested' / 'dev repo'
    update(target, success=True, calls=2)
    assert snapshot(target) == (f'{first}\n{first}', 'dev', '', '', upstream)
    update(target, success=True, calls=2)

    # Prepare all rejection cases before advancing the remote: a premature fetch is visible.
    cases = {}
    for name in ('dirty', 'staged', 'untracked', 'branch', 'detached', 'origin', 'operation', 'locked'):
        path = cases[name] = root / name
        git(root, 'clone', '-q', '--origin', 'origin', upstream, str(path))
    for name in ('dirty', 'staged'):
        (cases[name] / cli).write_text('my edit')
    git(cases['staged'], 'add', '.')
    marker = cases['untracked'] / 'notes'
    marker.write_text('keep')
    git(cases['untracked'], 'config', 'status.showUntrackedFiles', 'no')
    git(cases['branch'], 'switch', '-qc', 'feature')
    git(cases['detached'], 'switch', '-q', '--detach')
    git(cases['origin'], 'remote', 'set-url', 'origin', str(remote))
    (cases['operation'] / '.git/MERGE_HEAD').write_text(first + '\n')
    lock = root / 'locked.gjcdev-lock'
    lock.mkdir()
    second = publish('second')
    for path in cases.values():
        before = snapshot(path)
        update(path)
        assert snapshot(path) == before, path
    assert marker.read_text() == 'keep' and lock.is_dir()

    link = root / 'link'
    link.symlink_to(target)
    before = snapshot(target)
    empty = root / 'empty'
    empty.mkdir()
    for path in (link, target / 'packages', marker, empty, link / '..' / 'ambiguous'):
        update(path)
    assert not (root / 'ambiguous').exists() and not (target.parent / 'ambiguous').exists()
    update('relative-path')
    assert not (root / 'relative-path').exists()
    update(target, '--force')
    for variable in ('GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'GIT_COMMON_DIR'):
        update(target, **{variable: str(root / 'other')})
    assert link.is_symlink() and snapshot(target) == before and marker.read_text() == 'keep'

    update(target, success=True, calls=2)
    assert snapshot(target) == (f'{second}\n{second}', 'dev', '', '', upstream)
    assert (target / cli).read_text() == 'second'
    update(target, FAIL_STAGE='install', calls=1)
    update(target, FAIL_STAGE='run', calls=2)
    update(target, success=True, calls=2)
    (target / cli).write_text('local commit')
    git(target, 'commit', '-qam', 'ahead')
    before = snapshot(target)
    update(target)
    assert snapshot(target) == before and (target / cli).read_text() == 'local commit'
    git(seed, 'rm', '-q', str(cli))
    git(seed, 'commit', '-qm', 'missing CLI')
    git(seed, 'push', '-q', str(remote), 'dev')
    update(root / 'missing-cli')
    assert (root / 'missing-cli/package.json').exists()

print('GJC dev update regressions passed')
PY
