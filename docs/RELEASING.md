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

Releases are automated and go through a pull request.

1. Write every user-visible change under `## [Unreleased]` in `CHANGELOG.md`
   as part of the pull request that makes it, using the Keep a Changelog
   headings: Added, Changed, Deprecated, Removed, Fixed, Security.
2. When a pull request merges to `main`, the **Release PR** workflow
   (`.github/workflows/release-pr.yml`) runs `node scripts/release.js` and
   opens or updates one pull request named `Release vX.Y.Z` from the branch
   `release/next`. It contains the new `## Version:` in the .toc and the
   Unreleased notes moved under a dated heading, with the compare links at the
   bottom of the changelog updated. The branch is rebuilt from `main` on every
   push, so fix wording in `CHANGELOG.md` on `main`, not on the release branch.
3. Merge the release PR when you want to ship. The **Release** workflow
   (`.github/workflows/release.yml`) sees the merge, checks the version and
   changelog, builds `GuildLedger-<version>.zip`, and creates the tag
   `vX.Y.Z` and a GitHub release with the changelog notes and the zip.
4. CurseForge's webhook (below) sees the new tag and publishes the file. The
   tag name sets the type: a name containing `alpha` is an alpha, `beta` a
   beta, anything else a release.

### How the version is chosen

`scripts/release.js` reads the Unreleased section:

| Unreleased contains                                | Bump                                   | Example          |
| -------------------------------------------------- | -------------------------------------- | ---------------- |
| A `Removed` section, or an entry saying `BREAKING` | major (minor while the version is 0.x) | 0.30.0 to 0.31.0 |
| `Added`, `Changed` or `Deprecated`                 | minor                                  | 0.30.0 to 0.31.0 |
| Only `Fixed` or `Security`                         | patch                                  | 0.30.0 to 0.30.1 |
| Nothing                                            | no release PR                          |                  |

Preview it any time with `node scripts/release.js plan`. The rules are tested
in `tests/release.test.js`.

### One-time setup for the workflows

- Settings > Actions > General > Workflow permissions: allow **Read and write
  permissions** and **Allow GitHub Actions to create and approve pull
  requests**.
- Optional but recommended: add a repository secret `RELEASE_TOKEN`, a
  fine-grained personal access token for this repository with Contents and
  Pull requests write access. Pull requests opened with the default token do
  not start other workflows, so without it CI does not run on the release PR
  and a branch rule that requires checks would block the merge.
- The `release-check.yml` workflow still guards tags pushed by hand. Tags
  made by the Release workflow do not start it, so `release.yml` repeats its
  checks first.

### Releasing by hand

If the automation is down, bump `## Version:` in the .toc, move the Unreleased
notes under `## [x.y.z] - YYYY-MM-DD` (or run `node scripts/release.js write`),
commit, then `git tag vX.Y.Z && git push origin vX.Y.Z`.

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
