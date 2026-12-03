# Offline checks for metadata mapping, public-page parsing, and observation sampling.
if (dir.exists("R")) {
  e <- new.env(parent = globalenv())
  for (f in list.files("R", full.names = TRUE)) sys.source(f, e)
} else e <- asNamespace("inatimgR")
o <- list(id = 5, user = list(id = 9, login = "observer"),
  faves_count = 4, num_identification_agreements = 3,
  application = list(id = 843, name = "iNaturalist iOS"),
  identifications = list(list(id = 7, current = TRUE, category = "supporting")),
  photos = list(list(id = 11, url = "https://example.org/square.jpg", license_code = "cc-by")))
mapped <- e$.inat_obs_to_photo_rows(list(o), include_identifications = TRUE)
stopifnot(mapped$faves_count == 4, mapped$observer_id == 9,
  mapped$identification_agreements == 3, mapped$upload_application_id == 843,
  grepl("supporting", mapped$identifications_json),
  is.na(e$.inat_obs_to_photo_rows(list(o))$identifications_json))
stopifnot(grepl("/v2/observations", e$.inat_build_url("observations", list(), "v2"), fixed = TRUE))
fields <- jsonlite::fromJSON(e$.inat_v2_fields(TRUE), simplifyVector = FALSE)
stopifnot(isTRUE(fields$photos$id), isTRUE(fields$identifications$current),
  is.null(fields$private_geojson))
pool <- data.frame(species = c("a", "a", "a", "a", "b", "b", "b"),
  observation_id = c(1, 1, 2, 3, 4, 5, 6), photo_id = 11:17,
  status = c(rep("planned", 6), "excluded_license"))
set.seed(37); previous <- .Random.seed
sampled <- e$sample_inat_photos(pool, 2, 42)
again <- e$sample_inat_photos(pool, 2, 42)
stopifnot(identical(.Random.seed, previous), identical(sampled$photo_id, again$photo_id),
  length(unique(sampled$observation_id[sampled$species == "a"])) == 2,
  length(unique(sampled$observation_id[sampled$species == "b"])) == 2,
  all(sampled$status == "planned"), is.null(attr(sampled, "run_summary")))
all_rows <- e$sample_inat_photos(pool, 100, 4)
stopifnot(sum(all_rows$observation_id == 1) == 2,
  all(attr(all_rows, "sampling_summary")$selected_observations == c(3, 2)))
one <- e$sample_inat_photos(pool[5, ], 1, 4)
stopifnot(one$observation_id == 4)
empty <- e$sample_inat_photos(pool[FALSE, ], 1)
stopifnot(nrow(empty) == 0, "photo_id" %in% names(empty))
if (requireNamespace("xml2", quietly = TRUE)) {
  html <- '<html><table><tr><th>Attribution</th><td>Person</td></tr><tr><th>Make</th><td class="ui">Apple &amp; Co</td></tr></table></html>'
  metadata <- e$.parse_photo_metadata(html)
  stopifnot(length(metadata) == 1, metadata[[1]]$field == "Make", metadata[[1]]$value == "Apple & Co",
    length(e$.parse_photo_metadata('<html><p>Login required</p></html>')) == 0)
  if (dir.exists("R")) {
    calls <- 0L
    e$.photo_page_text <- function(url, ...) {
      calls <<- calls + 1L
      stopifnot(grepl("100000000", url, fixed = TRUE))
      html
    }
    fetched <- e$fetch_photo_metadata(c(100000000, 100000000), progress = FALSE)
    stopifnot(calls == 1L, nrow(fetched) == 1L, fetched$metadata_status == "ok")
    e$.photo_page_text <- function(...) stop("mock unavailable")
    failed <- e$fetch_photo_metadata(100000000, progress = FALSE)
    stopifnot(failed$metadata_status == "error", grepl("mock unavailable", failed$error_message))
  }
}
cat("Metadata and sampling checks passed.\n")
