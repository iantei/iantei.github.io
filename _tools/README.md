# Site snapshots and rollback

Every published version of iantei.github.io is saved as a **snapshot**: a git tag named
`site-v0`, `site-v1`, `site-v2`, and so on. You can look at any snapshot on your own
machine before deciding to put it back live.

Run these from the repo folder (`~/portfolio`):

| What you want | Command |
|---|---|
| See the timeline and which snapshot is live | `_tools/site.sh list` |
| Look at an old version locally (nothing goes live) | `_tools/site.sh preview site-v1` |
| Put an old version back live | `git switch main` then `_tools/site.sh rollback site-v1` |
| Undo that rollback | `_tools/site.sh rollback site-v3` (the one you were on) |
| Save the current version as a new snapshot | `_tools/site.sh snapshot "what changed"` |
| Check what is live and whether GitHub has rebuilt it | `_tools/site.sh status` |

How a rollback works:

- It shows the files that will change and asks before publishing anything.
- It adds a **new commit** on `main` that matches the snapshot. History is never
  rewritten, so every snapshot stays available and a rollback can itself be undone.
- `_tools/` is always kept as it is now, so this tool survives rolling back to a
  version that predates it.
- GitHub Pages usually shows the change within a minute or two.

`_tools/` starts with an underscore, so GitHub Pages does not publish it.
