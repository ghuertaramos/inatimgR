---
name: inatimgr
description: Preview, filter, and download iNaturalist observation photos using the inatimgR R package. Use for natural-language image queries by species, licenses, quality grade, dates, geography, projects, or users, and for interpreting download manifests and logs.
---

# inatimgR

Use the installed R package to perform the work. Read [the workflow reference](references/workflow.md) for argument mappings, examples, and limits. Do not reimplement its downloader or invent package arguments.

## Establish the environment

Check whether R and inatimgR are available. Inspect `packageVersion("inatimgR")`, `args(inatimgR::download_inat_photos)`, and installed help before relying on version-specific options. If R execution or network access is unavailable, provide a runnable R script and say it has not been executed. Distinguish code generated from requests actually made and files actually downloaded.

Use the user's installed version unless an update is requested or required. Explain missing prerequisites; do not silently replace their installation. Do not place credentials, private paths, or personal session history in shared scripts.

## Translate the request

Extract taxa, target observations per taxon, photo mode, licenses, quality grade, size, dates, geography, destination, and overwrite preference. Use package defaults for unspecified optional settings and state material assumptions. Clarify ambiguous scientific names, geographic boundaries, license requirements, or requests that confuse image counts with observation counts.

Preserve scientific names supplied by the user. Do not silently fix spelling, select synonyms, or substitute taxa after a failed lookup. Explain the package's distinction between an unresolved name and a resolved taxon with no matching data.

## Preview and download

Recommend `inatimgR::find_inat_photos()` before a large transfer. Use it directly when the user asks for candidates or a preview; do not download images in that case. Review only `status == "planned"` rows as selected photos, and inspect `run_summary`. Explain that previewing uses the API, may write CSVs/directories, and does not check remote image availability or exact bytes.

When downloading is requested, use `inatimgR::download_inat_photos()` with the agreed filters. A direct download request authorizes that download; do not add a mandatory confirmation step. For preview-only requests, provide the subsequent download command without executing it. Explain that running the high-level query again can select different records as iNaturalist changes; do not claim it downloads an immutable saved preview.

Keep AWS Open Data as the default image source. Keep API pacing enabled, finite request budgets unless explicitly needed otherwise, and `overwrite = FALSE` unless replacement is requested. Preserve existing destination contents. Do not launch concurrent API discovery streams.

## Report results

Report completed observations per taxon separately from successful, skipped, failed, or planned photo rows. Read `attr(report, "run_summary")` and `attr(report, "run_totals")`; report target shortfalls and stop reasons. Include output locations, elapsed time, and newly downloaded bytes when available. Never count excluded or unselected rows as downloads, sum repeated whole-run totals across taxa, or describe a preview as a successful download.

Preserve per-photo license, attribution, observation links, and identifiers with the manifest. Explain license restrictions relevant to the intended use without implying that package licensing or AWS hosting grants image reuse rights. Report unsupported operations explicitly and offer supported alternatives.
