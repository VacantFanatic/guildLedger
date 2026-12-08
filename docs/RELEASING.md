# Releasing to CurseForge

CurseForge packages the addon itself when a tag is pushed to GitHub. It runs
BigWigsMods' packager on the repository root, reading `.pkgmeta`.

## One-time setup

1. On curseforge.com create an API token (Account > API tokens), for example
   named "Webhooks".
2. In the GitHub repo: Settings > Webhooks > Add webhook.
   - Payload URL: `https://www.curseforge.com/api/projects/<projectID>/package?token=<token>`
   - Leave everything else at the defaults.
   - The project ID is under "About This Project" on the CurseForge overview.
3. `## X-Curse-Project-ID: 1859967` is already in `GuildLedger/GuildLedger.toc`.
4. On the CurseForge project, set automatic packaging to "tagged commits only"
   so ordinary pushes do not create alpha files.

## How a release works

1. Bump `## Version:` in the .toc. In `CHANGELOG.md` move the Unreleased notes under a new `## [x.y.z] - YYYY-MM-DD` heading (Added, Changed, Deprecated, Removed, Fixed, Security, per Keep a Changelog) and commit.
2. Tag the commit with the same number and push it:
   `git tag v0.28.0 && git push origin v0.28.0`
3. The "Release check" workflow fails if the tag and the .toc disagree, or if the changelog has no section for that version.
4. CurseForge builds the zip and publishes it. The tag name sets the type:
   a name containing `alpha` is an alpha, `beta` is a beta, anything else is a
   release (`v0.29.0-beta.1` is a beta of 0.29.0).

## What is in `.pkgmeta`

The addon lives in the `GuildLedger/` folder, not the repo root, so
`move-folders` lifts it to the top of the zip and `ignore` drops tests,
scripts, docs and tooling. Dot-files are ignored automatically. `manual-changelog` ships `CHANGELOG.md` as the
file's changelog instead of one generated from the git log.

Test locally without uploading (needs `zip`, `jq`, git history and a tag):

```bash
curl -sSfL https://raw.githubusercontent.com/BigWigsMods/packager/master/release.sh -o /tmp/release.sh
bash /tmp/release.sh -d -z -g forever -r /tmp/out
```

`package.sh` still builds the hand-made `GuildLedger-<version>.zip`.
