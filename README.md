# mide-ext

The index of extensions for [mide](https://github.com/briar-systems/mide). It holds no extension's code: each lives in its author's own repository, and an entry here pins one release of it, which the editor fetches, verifies and installs.

```
index/briar-systems/lua.toml

source = "https://github.com/briar-systems/mide-ext-lua"
tag    = "v0.1.0"
commit = "5bbc1299171ce77b2d382ed225fcd3b70a953f02"
hash   = "sha256:c2ff6765101bce12fcb3032b30d643aa73fe95ec4ffa07fd73118e548dc01b48"
api    = "1.0"
runs   = ["lua", "lua-language-server", "stylua"]
```

- The path is `index/<owner>/<name>.toml`. The owner is the account the source belongs to, and the name is the id in its `extension.toml`. Together they are the extension's id, `briar-systems/lua`.
- `tag` is a release of the source, `v` and the version its `extension.toml` gives, and `commit` is what that tag names.
- `hash` is what an install takes from the source at that commit: every file the commit tracks but `.github/`, `test/`, `.gitignore` and `.gitattributes`. It is the sha256 of the lines `sha256sum` writes for those files, in byte order of their paths. A source holding a link or a submodule is refused.
- `mide` is the least release of mide the extension needs, as `major.minor.patch`, copied from its `extension.toml`. The editor reads it first.
- `api` is how manifests said the same before there was `mide`, as `major.minor`: `1.0` is what mide 0.1.0 gave and `1.1` what 0.2.0 did. A manifest's whole-number `api = 1` is `1.0`. It is recorded when the manifest has it, so editors that read only `api` can still install the entry, and an entry may carry both. An entry has whichever of the two its manifest has, and its manifest has at least one.
- `runs` lists every program the extension may start, as its manifest does. The editor names them when it asks before installing.

Each entry is written one plain way: each key once at a line's start, texts in double quotes with no backslash, `runs` on one line.

## Releasing

Push a tag, `v` and the version in your `extension.toml`. Every hour the index looks for a later release tag of every entry and opens a pull request that pins it. Only someone who can write to a source can tag it, so a later release of an entry the index has merges by itself once CI passes, as long as it comes from the same source and lists no program the entry did not list before. One that adds a program waits for a maintainer.

## Adding an extension

```
tool/add.sh https://github.com/you/mide-ext-thing        at its newest release tag
tool/add.sh https://github.com/you/mide-ext-thing v0.2.0
```

writes `index/you/thing.toml`. Open a pull request with it. A maintainer reads every new entry, and every change to an entry's source.

## Checking

```
tool/check.sh          every entry, against its source
tool/check.sh main     the entries changed since main, each a later release than it was
tool/scope.sh main     whether the change since main may merge with no person reading it
```

`check.sh` needs `mide` 0.16.0 or later on the PATH, and git. It compiles each program with `mide ext compile`, against the `mide.*` that release gives, and refuses one that uses what an extension is held from, such as `std.file`.

CI runs `check.sh` from the main branch's copy over a pull request's files, which it only reads. Nothing of a source is run: `mide ext compile` compiles a program and does not start it. Each extension's own repository runs it in the editor.

## ext/

Editors up to 0.1.0 install from `ext/` rather than the index, so it stays, frozen, until a release of mide reads the index (briar-systems/mide#10). CI refuses any change under it. Each extension now lives in `briar-systems/mide-ext-<name>`, and a change belongs there.
