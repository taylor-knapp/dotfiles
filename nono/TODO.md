# TODO

This file lists features that still exist only in `nono-legacy/`. Port each item to `nono/`. Then remove the matching files from `nono-legacy/`.

## Personal account

Port the personal alias. Add `clp` to an `alias.zsh` file in `nono/`. The alias runs `nono-legacy/claude-nono-personal`, which uses the `claude-personal` profile.

Port the personal account check. `nono/claude-nono` does not refuse the personal account. Copy the check from `nono-legacy/claude-nono`, or decide that you do not need it.

Decide which launcher flags to keep. The legacy launcher supports `--directory-only`, `--online`, `--login`, `--playwright`, `--allow-dir`, and `--no-omai`. The `nono/` launcher passes every argument to `claude` and has none of these flags.

If you use the flags that need them, port the `claude-personal`, `claude-directory`, and `claude-login` profiles.

## OpenCode (if you want it)

Port the `opencode-sandboxed` profile from `nono-legacy/profiles/`. The `ocn` launcher (`opencode/opencode-nono`) needs it.

Add `nono pull nolabs-ai/opencode` to `nono/install.sh`. The legacy install pulls this pack.

Until you port the profile, `ocn` cannot find it.

## Finish

After you port or drop every item above, delete `nono-legacy/`. Run `git rm -r nono-legacy` in its own commit. The git history keeps the old files.
