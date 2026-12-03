# Bounded opt-in integration checks: previews, two small images, one public page.
for (f in list.files("R", full.names = TRUE)) source(f)
root <- file.path("downloads", paste0("v2_validation_", format(Sys.time(), "%Y%m%d_%H%M%S")))
dir.create(root, recursive = TRUE)
for (version in c("v1", "v2")) {
  r <- download_inat_photos(user_id = "ghuertaramos", maxresults = 2,
    api_version = version, include_identifications = TRUE,
    dest_dir = file.path(root, version), size = "small", max_requests = 3)
  selected <- r[r$status %in% c("ok", "skipped"), ]
  stopifnot(length(unique(selected$observation_id)) == 2,
    all(selected$observer_login == "ghuertaramos"),
    all(c("faves_count", "upload_application_id", "identifications_json") %in% names(selected)),
    all(!is.na(selected$faves_count)), all(file.exists(selected$path)))
  if (version == "v1") first <- selected else stopifnot(identical(first$photo_id, selected$photo_id))
  sampled <- sample_inat_photos(r, 1, 42) # download rows are not a preview pool
  stopifnot(nrow(sampled) == 0)
  cat("LIVE_PASS ", version, " user filter, quota, metadata, and AWS transfer\n", sep = "")
  Sys.sleep(1)
}
pool <- find_inat_photos(user_id = "ghuertaramos", maxresults = 3, api_version = "v2",
  dest_dir = file.path(root, "preview"), max_requests = 3, write_csv = FALSE)
sampled <- sample_inat_photos(pool, 2, 42)
stopifnot(length(unique(sampled$observation_id)) == 2)
cat("LIVE_PASS v2 preview and finite-pool sampling\n")
Sys.sleep(1)
metadata <- fetch_photo_metadata(first$photo_id[1])
data.table::fwrite(metadata, file.path(root, "photo_metadata.csv"))
if (metadata$metadata_status == "error") {
  cat("LIVE_SKIP public photo page unavailable from runner: ", metadata$error_message, "\n", sep = "")
} else cat("LIVE_PASS public photo page: ", metadata$metadata_status,
  " (absence is allowed; complete EXIF is not promised)\n", sep = "")
