# Contributing to inatimgR

## Issues and feature requests

For a bug, include a minimal reproducible example, expected and observed behavior,
package version, and relevant output from `sessionInfo()`. Remove credentials,
private coordinates, usernames or paths you do not want published. Use small
queries; do not attach a full image dataset or private session history.

For a feature, explain the intended workflow and any API/data requirements.
Check existing issues before opening a duplicate.

## Pull requests

1. Start from current `main` and create a focused feature/fix branch.
2. Explain the user-visible problem and resulting behavior in the PR.
3. Add meaningful offline tests for changed behavior. Tests must not call the
   live API or download remote images during automated checks.
4. Update roxygen help and the vignette when arguments or behavior change.
   Regenerate `.Rd` files and the GitHub Markdown guide.
5. Run the checks below and report any remaining failures. A maintainer reviews
   changes before merging; do not commit generated downloads or private notes.

Keep discussions respectful and technical. Discuss substantial API changes
before implementing them. New dependencies should have a clear need and
compatible licensing. Identify copied third-party material and retain its notices.

Contributions are submitted under the package's MIT license. Contributors must
have the right to submit their work; authorship credit should reflect actual
contributions. No copyright transfer is requested.

## Local checks

```r
devtools::load_all(".")
source("tests/regression.R")
roxygen2::roxygenise()
source("tools/audit-help.R")
source("tools/render-guide.R")
devtools::check()
```

GitHub Actions runs package checks on Linux, Windows, and macOS for pushes and
pull requests. These automated checks are additional evidence, not a substitute
for a small manual API/AWS smoke test before a release.

## Channels

| Channel | Reference | Version | Intended use |
| --- | --- | --- | --- |
| Development | `main` | Current `0.0.1.9000` | Testing and ongoing changes |
| Stable | A version tag and GitHub release | First release planned as `0.1.0` | Reproducible use |

No stable release currently exists. A tag such as `v0.1.0` must only be created
after the corresponding source and metadata have passed release checks. Do not
move an existing version tag to different code. A maintenance branch such as
`release/0.1` is optional if fixes to an older series are needed.

Development installation:

```r
remotes::install_github("ghuertaramos/inatimgR", ref = "main", upgrade = "never")
```

After the first release exists, a reproducible installation would use its tag:

```r
# Future example: this tag has not been published yet.
remotes::install_github("ghuertaramos/inatimgR", ref = "v0.1.0", upgrade = "never")
```

Both references will be public when the repository is public. Development is
not a private channel: internal notes, credentials, downloaded data, and personal
session files must stay outside tracked files on every public branch.

## Documentation

Function documentation is written in roxygen comments (`#'`) alongside each R
function. `roxygen2::roxygenise()` generates the help files in `man/`. R installs
those files as its searchable HTML/text help database. Edit the R comments,
not generated `.Rd` files. Public functions should document their arguments,
return values, examples, and related functions. Network examples must be marked
`\dontrun{}` so package checks do not download images.

The package's `NAMESPACE` is currently maintained manually. Check its exports
when adding/removing public functions; roxygen intentionally leaves it unchanged.

The extended guide is `vignettes/getting-started.Rmd`. Run
`source("tools/render-guide.R")` to update its GitHub-readable Markdown.

## Before a release

1. Review source, reachable Git history, metadata, and download outputs for
   private content. Confirm licensing and attribution for any included third-party material.
2. Run offline regressions and live API/AWS smoke checks. Build the vignette and
   run `R CMD check` on a built source package in a suitable environment.
   Test the minimum supported R version or adjust the declared requirement.
3. Confirm every export has usable installed help and all function arguments
   are documented. Confirm examples and README match the installed version.
4. Set the release version in `DESCRIPTION` and `CITATION.cff`, and finalize
   `NEWS.md`. Add the real release date only when releasing.
5. Commit the release source, create its version tag, and publish the GitHub
   release. If Zenodo archiving is enabled, verify the resulting record and DOI.
6. Record the real DOI in citation metadata; never use a made-up placeholder.
   Continue development on `main` with a `.9000` development suffix (for example,
   `0.1.0.9000` after releasing `0.1.0`).

Code licensing and photo reuse are separate: the package license does not
license downloaded photographs or third-party observation records.
