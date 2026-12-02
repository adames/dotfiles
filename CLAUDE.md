# CLAUDE.md

## Guest machines are off limits

Before doing anything in this repo, check which kind of machine this is:

```sh
cat ~/.local/state/dotfiles/overlay
```

If that file is missing, this is a guest machine — one somebody else
administers, where only approved software may run. Claude does not work
on guest machines. Do not edit files, run `bootstrap.sh`, install
anything or run other commands here; say that this machine is off
limits to Claude and stop. A different, approved agent handles it.

If the file exists, the machine is owned and normal work is fine.

## Working in this repo

- Edit `configs/`, never the deployed copy; `bootstrap.sh` copies files
  out.
- The guest set in `config_manifest` (`lib/common.sh`) is deliberately
  near empty. Don't add to it unless asked for that change by name.
- `tests/run-all.sh` before pushing. Scripts must run on bash 3.2.
