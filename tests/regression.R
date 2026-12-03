# Offline regression checks; no test framework dependency required.
if (dir.exists("R")) {
  for (f in list.files("R", full.names = TRUE)) source(f)
} else {
  library(inatimgR)
  for (nm in c("download_inat_photos", "find_inat_photos", "download_photos", ".inat_get_json", ".inat_obs_to_photo_rows", ".photo_licenses", ".license_url",
               "LICENSE_ABBR", "VALID_SIZES", "sanitize_species", ".safe_stem",
               "normalize_ext_vec", "%||%", "STATIC_BASE", "OPENDATA_BASE", "static_photo_url",
               ".check_taxon_name", ".photo_stem"))
    assign(nm, get(nm, envir = asNamespace("inatimgR")))
  environment(download_inat_photos) <- .GlobalEnv
  environment(find_inat_photos) <- .GlobalEnv
}

run_regressions <- function() {
  env <- environment(download_inat_photos)
  # Tests run from source to replace transport functions without network access.
  stopifnot(identical(env, .GlobalEnv))
  api_original <- .inat_get_json
  dl_original <- download_photos
  on.exit({ assign(".inat_get_json", api_original, .GlobalEnv)
            assign("download_photos", dl_original, .GlobalEnv) }, add = TRUE)
  folder <- tempfile("inatimgR-tests-", tmpdir = getwd()); dir.create(folder)
  on.exit(unlink(folder, recursive = TRUE), add = TRUE)
  photo <- function(id, license = "cc-by") list(id = id,
    url = paste0("https://static.inaturalist.org/photos/", id, "/square.jpg"),
    license_code = license, attribution = paste("Photographer", id),
    original_dimensions = list(width = 1200, height = 800))
  obs <- function(id, ph) list(id = id, uuid = paste0("uuid-", id),
    user = list(login = "alice", name = "Alice"), taxon = list(id = 10, name = "Test taxon"),
    quality_grade = "research", license_code = "cc0", observed_on = "2024-01-01", photos = ph)
  fixtures <- list(obs(1, list(photo(11, "cc-by-nc"), photo(12), photo(13))),
                   obs(2, list(photo(21, NULL))), obs(3, list(photo(31))),
                   obs(4, list(photo(41), photo(42))))
  calls <- list()
  assign(".inat_get_json", function(path, query, ...) {
    if (path == "taxa") return(list(results = list(list(id = 10, name = query$q, is_active = TRUE))))
    calls[[length(calls) + 1L]] <<- query
    if (query$id_above == 0) list(results = fixtures[1:2])
    else if (query$id_above == 2) list(results = fixtures[3:4])
    else list(results = list())
  }, .GlobalEnv)
  assign("download_photos", function(photos, ...) {
    pid <- photos$photo_id
    data.table::data.table(photo_id = pid, status = ifelse(pid %in% c(12,31), "error", "ok"),
      path = paste0(pid, ".jpg"), url = paste0("mock:",pid), ext = "jpg",
      error_message = ifelse(pid %in% c(12,31), "mock failure", NA_character_),
      bytes = 100, checksum_md5 = "mock")
  }, .GlobalEnv)
  # Photo licenses are never inherited from observation licenses.
  raw <- .inat_obs_to_photo_rows(fixtures)
  stopifnot(is.na(raw[photo_id == 21]$license_code), raw[photo_id == 12]$original_width == 1200)
  # Failed first eligible photo falls through; rejected/failed observations do not consume quota.
  r <- download_inat_photos(maxresults = 2, photo_license = "cc-by", dest_dir = folder)
  stopifnot(identical(r[status == "ok"]$photo_id, c(13L,41L)), length(calls) == 2,
    r[photo_id == 11]$status == "excluded_license", r[photo_id == 42]$status == "not_selected",
    attr(r,"run_summary")$completed_observations == 2,
    attr(r,"run_summary")$stop_reason == "target_reached",
    r[photo_id == 13]$attribution == "Photographer 13",
    all(r$permission_status == "unknown"), file.exists(file.path(folder,"inat_download_manifest.csv")))
  # All mode retains all eligible photos from N observations, independent of image count.
  a <- download_inat_photos(maxresults = 1, photos = "all", photo_license = "cc-by",
                            download = FALSE, dest_dir = folder, write_csv = FALSE)
  stopifnot(sum(a$status == "planned") == 2, attr(a,"run_summary")$completed_observations == 1)
  # Per-taxon quotas, no cross-taxon metadata multiplication.
  b <- download_inat_photos(taxon_name = c("A", "B"), maxresults = 1,
    download = FALSE, photo_license = "cc-by", dest_dir = folder, write_csv = FALSE)
  stopifnot(nrow(attr(b,"run_summary")) == 2, all(attr(b,"run_summary")$completed_observations == 1))
  # Exhaustion and static-only rights reserved; AWS all still excludes missing licenses.
  e <- suppressWarnings(download_inat_photos(maxresults = 10, download = FALSE,
    photo_license = "all", dest_dir = folder, write_csv = FALSE))
  stopifnot(attr(e,"run_summary")$stop_reason == "search_exhausted",
            e[photo_id == 21]$status == "excluded_license")
  s <- download_inat_photos(maxresults = 1, source = "static", photo_license = "rights_reserved",
    download = FALSE, dest_dir = folder, write_csv = FALSE)
  stopifnot(s[status == "planned"]$photo_id == 21,
            is.na(s[photo_id == 21]$license_url))
  # Observation filters reach API, and caps remain explicit.
  f <- download_inat_photos(maxresults = 1, max_requests = 1, quality = "needs_id",
    project_id = "project", user_id = "alice", date_from = "2024-01-01",
    download = FALSE, dest_dir = folder, write_csv = FALSE)
  last <- calls[[length(calls)]]
  stopifnot(last$project_id == "project", last$user_id == "alice", last$d1 == "2024-01-01",
            last$quality_grade == "needs_id")
  candidates <- find_inat_photos(maxresults = 1, photo_license = "cc-by", dest_dir = folder,
    csv_path = file.path(folder,"candidates.csv"), run_log_path = file.path(folder,"query_log.csv"))
  stopifnot(sum(candidates$status == "planned") == 1,
    file.exists(file.path(folder,"query_log.csv")),
    attr(candidates,"run_summary")$photos_planned == 1,
    !is.na(attr(candidates,"run_summary")$query_finished_at_utc))
  stopifnot(inherits(try(download_inat_photos(maxresults = 0), silent = TRUE), "try-error"),
    inherits(try(download_inat_photos(photo_license = "rights_reserved"), silent = TRUE), "try-error"))
  # Request limits distinguish shortfalls from true exhaustion.
  limited <- suppressWarnings(download_inat_photos(maxresults = 3, max_requests = 1,
    download = FALSE, dest_dir = folder, write_csv = FALSE))
  stopifnot(attr(limited,"run_summary")$stop_reason == "request_limit")
  # Exercise the actual downloader with local fixtures (including extension fallback).
  local_root <- file.path(folder, "source")
  dir.create(file.path(local_root, "photos", "99"), recursive = TRUE)
  writeBin(as.raw(c(255,216,255,217)), file.path(local_root, "photos", "99", "large.jpeg"))
  old_builder <- get("opendata_photo_url", envir = .GlobalEnv)
  assign("opendata_photo_url", function(photo_id, size, ext) paste0("file:///",
    normalizePath(local_root, winslash = "/"), "/photos/", photo_id, "/", size, ".", ext), .GlobalEnv)
  on.exit(assign("opendata_photo_url", old_builder, .GlobalEnv), add = TRUE)
  local_dl <- dl_original
  environment(local_dl) <- .GlobalEnv
  actual <- local_dl(data.table::data.table(photo_id = 99L, extension = "jpg"), dest_dir = file.path(folder,"out"))
  stopifnot(actual$status == "ok", actual$ext == "jpeg", actual$bytes == 4,
    !is.na(actual$checksum_md5))
  again <- local_dl(data.table::data.table(photo_id = 99L, extension = "jpg"), dest_dir = file.path(folder,"out"))
  stopifnot(again$status == "skipped", actual$checksum_md5 == again$checksum_md5)
  named <- .photo_stem(raw[photo_id == 12], c("author", "date"), "large")
  stopifnot(named == "alice_2024-01-01_12")
  stopifnot(.photo_stem(raw[photo_id == 12], c("id", "license"), "large") == "12_cc-by")
  old_wd <- getwd()
  tryCatch({
    setwd(folder)
    auto <- download_inat_photos(taxon_name="A", maxresults=1, download=FALSE,
      write_csv=FALSE, progress=FALSE)
    stopifnot(attr(auto,"run_totals")$destination == file.path("downloads","A"))
    multi <- download_inat_photos(taxon_name=c("A","B"), maxresults=1, download=FALSE,
      write_csv=FALSE, progress=FALSE)
    stopifnot(grepl("inatimgR_[0-9]{8}_[0-9]{6}",attr(multi,"run_totals")$destination),
      all(grepl("[/\\\\][AB][/\\\\]",multi[status == "planned"]$path)))
  }, finally = setwd(old_wd))
  stopifnot(.check_taxon_name("Typo", function(...) list(results = list(
    list(id=10, name="Different", is_active=TRUE))))$status == "not_found")
  stopifnot(.check_taxon_name("Old", function(...) list(results = list(
    list(id=10, name="Old", is_active=FALSE))))$status == "inactive")
  # No name substitution; active name with no observations gets a different diagnosis.
  assign(".inat_get_json", function(path, query, ...) {
    if (path == "taxa") return(list(results=list(list(id=10,name=query$q,is_active=TRUE))))
    list(results=list(),total_results=0)
  }, .GlobalEnv)
  empty <- suppressWarnings(download_inat_photos(taxon_name="No records",maxresults=Inf,
    max_requests=1,dest_dir=folder,write_csv=FALSE,progress=FALSE))
  stopifnot(grepl("has no observations",attr(empty,"run_summary")$diagnostic))
  assign(".inat_get_json", function(path, query, ...) {
    if (path == "taxa") return(list(results=list(list(id=10,name=query$q,is_active=TRUE))))
    list(results=list(), total_results=if (is.null(query$id_above)) 10 else 0)
  }, .GlobalEnv)
  filtered <- suppressWarnings(download_inat_photos(taxon_name="Filtered",maxresults=1,
    dest_dir=folder,write_csv=FALSE,progress=FALSE))
  stopifnot(grepl("none match these filters",attr(filtered,"run_summary")$diagnostic))
  assign(".inat_get_json", function(path, query, ...) {
    if (path == "taxa") return(list(results=list()))
    stop("Observation query must not run for unmatched names")
  }, .GlobalEnv)
  unmatched <- suppressWarnings(download_inat_photos(taxon_name="Misspelled",maxresults=1,
    dest_dir=folder,write_csv=FALSE,progress=FALSE))
  stopifnot(attr(unmatched,"run_summary")$stop_reason == "name_not_found",
    attr(unmatched,"run_summary")$requests == 0)
  stopifnot(attr(r,"run_summary")$bytes_downloaded == 200,
            attr(r,"run_totals")$bytes_downloaded == 200)
  # API failures remain errors, with an incomplete checkpoint instead of a false empty search.
  assign(".inat_get_json", function(...) stop("mock API error"), .GlobalEnv)
  failed <- try(download_inat_photos(dest_dir = folder), silent = TRUE)
  run_log <- data.table::fread(file.path(folder,"inat_download_manifest_run_log.csv"))
  stopifnot(inherits(failed, "try-error"), run_log$stop_reason == "incomplete", run_log$requests == 1)
  stopifnot(!is.na(run_log$query_started_at_utc), run_log$elapsed_seconds >= 0,
            is.na(run_log$query_finished_at_utc))
  cat("Offline regression checks passed.\n")
}
run_regressions()
