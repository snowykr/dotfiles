// Shared by the explicit installers and `gjcdev update`, never by shell startup.
import { spawnSync } from 'node:child_process';
import { existsSync, lstatSync, mkdirSync, rmdirSync } from 'node:fs';
import { dirname, isAbsolute, join, resolve, sep } from 'node:path';

const upstream = 'https://github.com/Yeachan-Heo/gajae-code';
const target = process.argv[2];

function run(program, args, cwd, capture = false) {
    const result = spawnSync(program, args, {
        cwd, encoding: 'utf8', stdio: ['inherit', capture ? 'pipe' : 'inherit', 'inherit'],
    });
    if (result.error) throw result.error;
    if (result.status !== 0) {
        if (args[0] === 'merge-base' && result.status === 1) {
            throw new Error('Local dev has commits not on origin/dev; refusing to update.');
        }
        throw new Error(`${program} ${args[0]} failed (${result.signal || result.status})`);
    }
    return capture ? result.stdout.replace(/\r?\n$/, '') : undefined;
}

function update(repo) {
    const git = (...args) => run('git', args, repo, true);
    function checkCheckout() {
        if (!lstatSync(repo).isDirectory() || !existsSync(join(repo, '.git')) ||
            git('rev-parse', '--show-prefix') !== '' || git('rev-parse', '--is-inside-work-tree') !== 'true') {
            throw new Error(`Not a Git worktree root: ${repo}`);
        }
        const origin = git('config', '--get-all', 'remote.origin.url');
        if (![upstream, `${upstream}.git`, 'git@github.com:Yeachan-Heo/gajae-code.git'].includes(origin)) {
            throw new Error('Unexpected origin; expected the official GJC repository.');
        }
        if (git('rev-parse', '--abbrev-ref', 'HEAD') !== 'dev') {
            throw new Error('Check out dev before running gjcdev update.');
        }
        const gitDir = git('rev-parse', '--absolute-git-dir');
        for (const name of ['MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD', 'rebase-merge', 'rebase-apply', 'sequencer', 'BISECT_START']) {
            if (existsSync(join(gitDir, name))) throw new Error(`Git operation in progress: ${name}`);
        }
        if (git('status', '--porcelain', '--untracked-files=normal', '--ignore-submodules=none')) {
            throw new Error(`Development checkout has local changes: ${repo}`);
        }
        return git('rev-parse', 'HEAD');
    }

    if (!lstatSync(repo, { throwIfNoEntry: false })) {
        run('git', ['clone', '--origin', 'origin', '--depth', '1', '--branch', 'dev', '--', upstream, repo], dirname(repo));
        checkCheckout();
    } else {
        const before = checkCheckout();
        run('git', ['fetch', '--no-tags', '--refmap=', 'origin', 'refs/heads/dev:refs/remotes/origin/dev'], repo);
        const next = git('rev-parse', '--verify', 'refs/remotes/origin/dev^{commit}');
        if (checkCheckout() !== before) throw new Error('Checkout changed during fetch.');
        if (next !== before) {
            git('merge-base', '--is-ancestor', before, next);
            run('git', ['merge', '--ff-only', '--no-autostash', '--no-overwrite-ignore', next], repo);
            if (checkCheckout() !== next) throw new Error('Checkout changed during fast-forward.');
        }
    }
    if (!existsSync(join(repo, 'packages/coding-agent/src/cli.ts'))) {
        throw new Error(`Missing GJC CLI entry point in ${repo}`);
    }
    run('bun', ['install', '--frozen-lockfile'], repo);
    run('bun', ['run', 'build:native'], repo);
}

try {
    if (process.argv.length !== 3 || !isAbsolute(target)) throw new Error('GJCDEV_REPO must be an absolute path.');
    if (target.split(sep === '/' ? '/' : /[\\/]/).includes('..')) {
        throw new Error('GJCDEV_REPO must not contain .. components.');
    }
    if (process.env.GIT_DIR || process.env.GIT_WORK_TREE || process.env.GIT_INDEX_FILE || process.env.GIT_COMMON_DIR) {
        throw new Error('Unset Git worktree and index overrides before updating.');
    }
    const repo = resolve(target);
    const lock = `${repo}.gjcdev-lock`;
    mkdirSync(dirname(repo), { recursive: true });
    mkdirSync(lock);
    try {
        update(repo);
    } finally {
        rmdirSync(lock);
    }
} catch (error) {
    console.error(`gjcdev update: ${error.message}`);
    process.exitCode = 1;
}
