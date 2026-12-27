# Agents and contributors

`CLAUDE.md` is a symlink to this file.

## What this is

The site of Shoal, a small local cluster built only from the signed CUE module
packages of [holos-run/foundation](https://github.com/holos-run/foundation). A
component's own configuration belongs in its package there, not here.

## Rules

- **This repository is public.** Write no private host, address, customer or
  commercial package into it, commit messages and pull requests included.
- **No secrets** in a file or a workflow log.
- **Pin each action by its full commit SHA**, with the version in a comment. Each
  workflow asks only for the permissions that it needs.
- **Jobs run on GitHub's runners**, never on a runner of our own, since anybody
  can open a pull request here.

## Commits and pull requests

`main` takes changes by pull request only, and each must pass `dco / dco`. Sign
every commit with GPG and give it a DCO sign-off: `git commit -s -S`. Write the
subject in the imperative, and say why in a wrapped body above the
`Signed-off-by` trailer. Merge with a merge commit or a squash, which GitHub signs.
