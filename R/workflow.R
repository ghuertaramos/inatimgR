#' Download a target number of iNaturalist observations
#'
#' Uses the public v1 API for discovery and AWS Open Data by default for files.
#' Each photo is checked independently against the requested licenses.
#' @inheritParams download_photos
#' @param dest_dir Destination directory. NULL uses downloads/query_name for one
#'   query or a timestamped parent folder with species subfolders for multiple names.
#' @param taxon_name Taxon name or vector of names; target applies to each name.
#' @param query Optional API text search.
#' @param photo_license License codes, or open, all, rights_reserved, wikicommons.
#' @param quality research, needs_id, casual, or all.
#' @param geo Require geographic coordinates.
#' @param annotation Pair of annotation term and value IDs.
#' @param year,month,day Optional observation date components.
#' @param bounds Southern latitude, western longitude, northern latitude, eastern longitude.
#' @param maxresults Target observations per taxon with at least one successful photo;
#'   positive integer or Inf (until exhaustion or the request budget).
#' @param download FALSE to create a selection without downloading.
#' @param write_csv Write incremental photo manifest and run summary CSV files.
#' @param csv_path Manifest path; defaults to inat_download_manifest.csv in dest_dir.
#' @param run_log_path Run log CSV path; defaults to the manifest stem plus _run_log.csv.
#' @param photos first (first eligible photo, trying subsequent photos on failure), or all.
#' @param project_id,user_id,place_id,taxon_id Optional API search identifiers.
#' @param date_from,date_to Inclusive observation dates, YYYY-MM-DD.
#' @param sleep_s Minimum delay between API requests, in seconds (at least one).
#' @param max_requests Discovery request budget per taxon (positive integer or Inf).
#'   Name/availability validation requests are counted separately.
#' @param progress Show query messages and observation-level progress (default TRUE).
#' @param name_format Optional vector of filename fields: author, id (photo ID),
#'   observation_id, date (observed date), species, license, size. Photo ID is appended if omitted.
#' @param api_version v1 (default) or v2 (experimental observation discovery).
#' @param include_identifications Export full identification records as JSON.
#' @param exif Fetch publicly visible photo-page metadata into a separate table
#'   attached as photo_metadata; requires optional xml2 and extra website requests.
#' @param ... Additional named API filters. Pagination controls cannot be overridden.
#' @return Invisible photo-level data.table with individual photo metadata and
#'   statuses. Attributes run_summary and run_totals contain query and run metrics.
#' @author Guillermo Huerta Ramos
#' @details Counts refer to successful observations per requested taxon, not API
#'   rows or image files. first tries the first eligible photo and subsequent ones
#'   on failure; all attempts each eligible photo from those observations.
#'   Name checks never substitute fuzzy matches or synonyms. The default source
#'   is AWS Open Data. Discovery still uses the iNaturalist API.
#'   See vignette("getting-started", package = "inatimgR") for examples and limits.
#' @seealso [find_inat_photos()], [download_photos()]
#' @references iNaturalist API recommended practices:
#'   \url{https://www.inaturalist.org/pages/api+recommended+practices}.
#' @examples
#' \dontrun{
#' report <- download_inat_photos(taxon_name = "Ipomoea hederifolia", maxresults = 10)
#' attr(report, "run_summary")
#' }
#' @export
download_inat_photos <- function(taxon_name = NULL, query = NULL,
    photo_license = "open", quality = "research", geo = TRUE,
    annotation = NULL, year = NULL, month = NULL, day = NULL, bounds = NULL,
    maxresults = 100, dest_dir = NULL, size = "large", download = TRUE,
    overwrite = FALSE, timeout = 60, connect_timeout = 10, verbose = FALSE,
    write_csv = TRUE, csv_path = NULL, photos = c("first", "all"),
    source = c("opendata", "static"), project_id = NULL, user_id = NULL,
    place_id = NULL, taxon_id = NULL, date_from = NULL, date_to = NULL,
    sleep_s = 1, max_requests = 1000, run_log_path = NULL,
    progress = TRUE, name_format = NULL, api_version = c("v1", "v2"),
    include_identifications = FALSE, exif = FALSE, ...) {
  api_version <- match.arg(api_version)
  for (flag in list(include_identifications, exif))
    if (!is.logical(flag) || length(flag) != 1L || is.na(flag)) stop("Metadata options must be TRUE or FALSE.")
  if (exif && !requireNamespace("xml2", quietly = TRUE)) stop("Install xml2 to fetch photo-page metadata.")
  photos <- match.arg(photos)
  source <- match.arg(source)
  size <- match.arg(tolower(size), VALID_SIZES)
  for (x in list(maxresults, max_requests))
    if (length(x) != 1L || is.na(x) || x < 1 || (is.finite(x) && x != floor(x)))
      stop("maxresults and max_requests must be positive integers or Inf.")
  if (!is.null(name_format) && (!length(name_format) || anyNA(name_format) || anyDuplicated(name_format) ||
      any(!name_format %in% c("author", "id", "observation_id", "date", "species", "license", "size"))))
    stop("Unknown name_format field; use author, id, observation_id, date, species, license, size.")
  if (!is.null(taxon_name) && !is.null(taxon_id)) stop("Use taxon_name or taxon_id, not both.")
  if (length(sleep_s) != 1L || !is.finite(sleep_s) || sleep_s < 1)
    stop("sleep_s must be at least one second.")
  quality <- tolower(quality)
  if (quality %in% c("researchgrade", "research-grade", "research_grade")) quality <- "research"
  if (quality %in% c("all_q", "any")) quality <- "all"
  if (length(quality) != 1L || !quality %in% c("research", "needs_id", "casual", "all"))
    stop("quality must be research, needs_id, casual, or all.")
  licenses <- .photo_licenses(photo_license)
  if (source == "opendata" && length(licenses) && !any(licenses %in% names(LICENSE_ABBR)))
    stop("AWS Open Data does not provide rights-reserved photos; choose source='static'.")
  extra <- list(...)
  if (length(extra) && (is.null(names(extra)) || any(!nzchar(names(extra))) || anyDuplicated(names(extra))))
    stop("Additional API filters must have unique names.")
  reserved <- c("page", "per_page", "order", "order_by", "id_above", "photos",
                "photo_license", "photo_licensed", "quality_grade", "geo", "fields")
  if (any(names(extra) %in% reserved)) stop("Use the explicit arguments; pagination controls are reserved.")
  q <- list(q = query, taxon_id = taxon_id, project_id = project_id,
            user_id = user_id, place_id = place_id, year = year, month = month,
            day = day, d1 = date_from, d2 = date_to, photos = TRUE,
            order_by = "id", order = "asc", per_page = 200)
  if (quality != "all") q$quality_grade <- quality
  if (isTRUE(geo)) q$geo <- TRUE
  if (!is.null(annotation)) {
    if (length(annotation) != 2L || anyNA(annotation)) stop("annotation must contain two IDs.")
    q$term_id <- annotation[1]; q$term_value_id <- annotation[2]
  }
  if (!is.null(bounds)) {
    if (length(bounds) != 4L || any(!is.finite(bounds)) ||
        any(abs(bounds[c(1,3)]) > 90) || any(abs(bounds[c(2,4)]) > 180) ||
        bounds[1] > bounds[3] || bounds[2] > bounds[4]) stop("Invalid bounds: use south, west, north, east.")
    q$swlat <- bounds[1]; q$swlng <- bounds[2]; q$nelat <- bounds[3]; q$nelng <- bounds[4]
  }
  for (d in list(date_from, date_to)) if (!is.null(d)) {
    if (length(d) != 1L || is.na(as.Date(d, format = "%Y-%m-%d")) ||
        format(as.Date(d, format = "%Y-%m-%d"), "%Y-%m-%d") != d) stop("Dates must be YYYY-MM-DD.")
  }
  if (!is.null(date_from) && !is.null(date_to) && date_from > date_to) stop("date_from exceeds date_to.")
  q <- utils::modifyList(extra, q)
  if (length(licenses) && !"rights_reserved" %in% licenses) q$photo_license <- licenses
  taxa <- if (is.null(taxon_name)) NA_character_ else unique(as.character(taxon_name))
  if (!is.null(taxon_name) && anyNA(taxa)) stop("taxon_name cannot contain missing names.")
  if (!length(taxa) || any(!is.na(taxa) & !nzchar(taxa))) stop("Invalid taxon_name.")
  if (is.null(dest_dir)) {
    label <- if (length(taxa) > 1L) paste0("inatimgR_", format(Sys.time(), "%Y%m%d_%H%M%S")) else
      sanitize_species(if (!is.na(taxa[1])) taxa[1] else query %||%
        if (!is.null(project_id)) paste0("project_", paste(project_id, collapse = "_")) else
        if (!is.null(user_id)) paste0("user_", paste(user_id, collapse = "_")) else "inatimgR")
    dest_dir <- file.path("downloads", label)
  }
  fs::dir_create(dest_dir)
  if (is.null(csv_path)) csv_path <- file.path(dest_dir, "inat_download_manifest.csv")
  if (is.null(run_log_path)) run_log_path <- paste0(tools::file_path_sans_ext(csv_path), "_run_log.csv")
  if (normalizePath(csv_path, mustWork = FALSE) == normalizePath(run_log_path, mustWork = FALSE))
    stop("csv_path and run_log_path must be different files.")
  fs::dir_create(dirname(csv_path))
  fs::dir_create(dirname(run_log_path))
  run_started <- Sys.time()
  run_id <- basename(tempfile(paste0(format(Sys.time(), "%Y%m%dT%H%M%S"), "_")))
  notice <- paste("Downloading does not grant additional reuse rights. Comply with each photo's license.",
                  "Obtain rights-holder permission for all-rights-reserved images or uses outside the license terms.")
  message(notice)
  rows <- list(); summaries <- list(); last_request <- NULL; active <- FALSE
  request <- function(path, params) {
    if (!is.null(last_request)) Sys.sleep(max(0, sleep_s - as.numeric(difftime(Sys.time(), last_request, units = "secs"))))
    last_request <<- Sys.time()
    if (api_version == "v2" && path == "observations") {
      params$fields <- .inat_v2_fields(include_identifications)
      .inat_get_json(path, params, timeout, connect_timeout, api_version = "v2")
    } else .inat_get_json(path, params, timeout, connect_timeout)
  }
  version <- tryCatch(as.character(utils::packageVersion("inatimgR")), error = function(e) "development")
  utc <- function(time) format(time, "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC")
  current_summary <- function(stop_reason) {
    processed <- manifest()
    if ("species" %in% names(processed)) processed <- processed[
      if (is.na(tx)) is.na(species) else !is.na(species) & species == tx]
    data.table::data.table(run_id = run_id,
      package_version = version, species = tx, target_observations = maxresults,
      run_started_at_utc = utc(run_started), query_started_at_utc = utc(query_started),
      query_finished_at_utc = if (stop_reason == "incomplete") NA_character_ else utc(Sys.time()),
      checkpoint_at_utc = utc(Sys.time()),
      elapsed_seconds = as.numeric(difftime(Sys.time(), query_started, units = "secs")),
      completed_observations = completed, examined_observations = examined,
      name_status = name_status, resolved_taxon_id = resolved_id,
      diagnostic = diagnostic, validation_requests = validation_requests,
      api_requests = requests + validation_requests,
      bytes_downloaded = if ("bytes" %in% names(processed)) sum(processed$bytes[processed$status == "ok"], na.rm = TRUE) else 0,
      bytes_existing = if ("bytes" %in% names(processed)) sum(processed$bytes[processed$status == "skipped"], na.rm = TRUE) else 0,
      requests = requests, stop_reason = stop_reason,
      photos_downloaded = sum(processed$status == "ok"),
      photos_existing = sum(processed$status == "skipped"),
      photos_failed = sum(processed$status == "error"),
      photos_excluded_license = sum(processed$status == "excluded_license"),
      photos_planned = sum(processed$status == "planned"),
      api_version_requested = api_version, include_identifications = include_identifications,
      exif_requested = exif, selection_order = "observation_id_ascending",
      mode = if (download) "download" else "plan", source = source, photo_mode = photos,
      requested_size = size, overwrite = overwrite,
      name_format_requested = if (is.null(name_format)) "default" else paste(name_format, collapse = ","),
      quality_requested = quality, licenses_requested = paste(photo_license, collapse = ","),
      destination = normalizePath(dest_dir, winslash = "/", mustWork = FALSE),
      manifest_path = normalizePath(csv_path, winslash = "/", mustWork = FALSE),
      max_requests = max_requests, sleep_seconds = sleep_s,
      query_json = jsonlite::toJSON(qq, auto_unbox = TRUE, null = "null"), reuse_notice = notice)
  }
  manifest <- function() if (length(rows)) data.table::rbindlist(rows, fill = TRUE) else
    data.table::data.table(observation_id = integer(), photo_id = integer(), status = character())
  checkpoint <- function() {
    if (isTRUE(write_csv)) {
      data.table::fwrite(manifest(), csv_path)
      saved <- summaries
      if (active) saved[[length(saved) + 1L]] <- current_summary("incomplete")
      if (length(saved)) data.table::fwrite(data.table::rbindlist(saved), run_log_path)
    }
  }
  on.exit(checkpoint(), add = TRUE)
  for (tx in taxa) {
    query_started <- Sys.time()
    qq <- q
    if (!is.na(tx)) qq$taxon_name <- tx
    completed <- 0L; examined <- 0L; requests <- 0L; cursor <- 0
    name_status <- "not_checked"; resolved_id <- NA_real_; diagnostic <- ""
    validation_requests <- 0L
    reason <- "request_limit"
    seen <- character()
    active <- TRUE
    checkpoint()
    if (isTRUE(progress)) message("Checking query: ", if (is.na(tx)) "custom filters" else tx)
    if (!is.na(tx)) {
      checked <- .check_taxon_name(tx, function(path, params) {
        validation_requests <<- validation_requests + 1L
        request(path, params)
      })
      name_status <- checked$status; resolved_id <- checked$id
      if (name_status != "active") {
        diagnostic <- paste0("No unique active exact scientific-name match for '", tx,
          "' in the iNaturalist search (", name_status,
          "). Check spelling, synonyms, and the iNaturalist taxonomy. No substitute was selected.")
        warning(diagnostic, call. = FALSE)
        summaries[[length(summaries) + 1L]] <- current_summary(paste0("name_", name_status))
        active <- FALSE; checkpoint(); next
      }
      qq$taxon_name <- NULL; qq$taxon_id <- resolved_id
    }
    pb <- if (isTRUE(progress)) cli::cli_progress_bar("Qualifying observations", total = if (is.finite(maxresults)) maxresults else NA_real_) else NULL
    repeat {
      if (completed >= maxresults) { reason <- "target_reached"; break }
      if (requests >= max_requests) break
      qq$id_above <- cursor
      requests <- requests + 1L
      if (isTRUE(progress)) message("Fetching batch ", requests, "; ", completed,
        " qualifying observations so far (", examined, " examined).")
      response <- request("observations", qq)
      results <- response$results %||% list()
      if (!length(results)) { reason <- "search_exhausted"; break }
      ids <- vapply(results, function(o) as.numeric(o$id), numeric(1))
      if (any(!is.finite(ids)) || max(ids) <= cursor) stop("API pagination did not advance.")
      cursor <- max(ids)
      for (o in results) {
        key <- as.character(o$id)
        if (key %in% seen) next
        seen <- c(seen, key); examined <- examined + 1L
        dt <- .inat_obs_to_photo_rows(list(o), request_label = tx, include_identifications = include_identifications)
        if (!nrow(dt)) next
        dt <- unique(dt, by = "photo_id")
        accepted <- FALSE
        for (j in seq_len(nrow(dt))) {
          row <- data.table::copy(dt[j])
          lc <- tolower(row$license_code)
          allowed <- if (!length(licenses)) TRUE else if (is.na(lc) || !nzchar(lc))
            "rights_reserved" %in% licenses else lc %in% licenses
          if (source == "opendata") allowed <- allowed && !is.na(lc) && lc %in% names(LICENSE_ABBR)
          row[, `:=`(run_id = run_id, species = tx, source = source, size = size,
                      photo_mode = photos, license_requested = paste(photo_license, collapse = ","),
                      quality_requested = quality, permission_status = "unknown", reuse_notice = notice,
                      retrieved_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))]
          row[, photo_page := paste0("https://www.inaturalist.org/photos/", photo_id)]
          row[, observer_profile := paste0("https://www.inaturalist.org/people/", observer_login)]
          row[, license_url := .license_url(license_code)]
          row[, attribution := photo_attribution]
          row[is.na(attribution) | !nzchar(attribution), attribution :=
                attribution(observer_name, observer_login, license_code)]
          row[, extension := extension_from_url(image_url)]
          row[is.na(extension), extension := "jpg"]
          row[, `:=`(status = "excluded_license", path = NA_character_, url = NA_character_)]
          if (allowed && photos == "first" && accepted) row[, status := "not_selected"]
          if (allowed && (photos == "all" || !accepted)) {
            folder <- if (length(taxa) > 1L) file.path(dest_dir, sanitize_species(tx)) else dest_dir
            row[, file_stem := .photo_stem(row, name_format, size)]
            if (isTRUE(download)) {
              got <- download_photos(row, folder, size, source, overwrite, timeout, connect_timeout, verbose,
                                     progress = progress)
              row[, `:=`(status = got$status, path = got$path, url = got$url, extension = got$ext,
                          error_message = got$error_message, bytes = got$bytes,
                          checksum_md5 = got$checksum_md5)]
            } else {
              builder <- if (source == "opendata") opendata_photo_url else static_photo_url
              row[, `:=`(status = "planned", path = file.path(folder, paste0(file_stem, ".", extension)),
                          url = builder(photo_id, size, extension))]
            }
            if (row$status %in% c("ok", "skipped", "planned")) accepted <- TRUE
          }
          rows[[length(rows) + 1L]] <- row
        }
        if (accepted) completed <- completed + 1L
        if (isTRUE(progress)) cli::cli_progress_update(id = pb, set = completed)
        checkpoint()
        if (completed >= maxresults) break
      }
    }
    if (isTRUE(progress)) cli::cli_progress_done(id = pb)
    if (completed == 0L && reason == "search_exhausted" && is.finite(resolved_id)) {
      validation_requests <- validation_requests + 1L
      baseline <- request("observations", list(taxon_id = resolved_id, per_page = 1,
        quality_grade = c("research", "needs_id", "casual")))
      if (is.null(baseline$total_results)) diagnostic <- "Could not determine unfiltered observation availability."
      else if (baseline$total_results == 0) diagnostic <- "The taxon exists in iNaturalist but has no observations."
      else diagnostic <- if (examined == 0L) "The taxon has observations, but none match these filters." else
        "The taxon has observations, but none yielded eligible downloadable photos under these settings."
      warning(diagnostic, call. = FALSE)
    }
    if (isTRUE(progress)) {
      stats <- current_summary(reason)
      message("Finished ", if (is.na(tx)) "query" else tx, ": ", completed,
        " observations; ", round(stats$bytes_downloaded / 1024^2, 2), " MiB downloaded; ",
        round(stats$elapsed_seconds, 1), " seconds (", reason, ").")
    }
    summaries[[length(summaries) + 1L]] <- current_summary(reason)
    active <- FALSE
    checkpoint()
    if (completed < maxresults) warning("Target shortfall for ", tx, ": ", completed, "/", maxresults, " (", reason, ").", call. = FALSE)
  }
  out <- manifest()
  summary <- data.table::rbindlist(summaries)
  summary[, `:=`(run_elapsed_seconds = as.numeric(difftime(Sys.time(), run_started, units = "secs")),
                 run_bytes_downloaded = sum(bytes_downloaded), run_bytes_existing = sum(bytes_existing))]
  summaries <- list(summary)
  if (isTRUE(write_csv)) {
    checkpoint()
    data.table::fwrite(summary, run_log_path)
  }
  attr(out, "run_summary") <- summary
  attr(out, "run_totals") <- list(elapsed_seconds = as.numeric(difftime(Sys.time(), run_started, units = "secs")),
    bytes_downloaded = sum(summary$bytes_downloaded), bytes_existing = sum(summary$bytes_existing), destination = dest_dir)
  if (exif) {
    selected <- out[out$status %in% c("ok", "skipped", "planned"), ]
    photo_metadata <- fetch_photo_metadata(selected, sleep_s = sleep_s, timeout = timeout,
      connect_timeout = connect_timeout, progress = progress)
    attr(out, "photo_metadata") <- photo_metadata
    if (isTRUE(write_csv)) data.table::fwrite(photo_metadata,
      paste0(tools::file_path_sans_ext(csv_path), "_photo_metadata.csv"))
  }
  invisible(out)
}

.photo_licenses <- function(x) {
  if (is.null(x)) return(character())
  x <- tolower(x)
  if (anyNA(x) || !length(x)) stop("Invalid photo_license.")
  if (length(x) == 1L) {
    if (x %in% c("all", "all_l")) return(character())
    if (x %in% c("open", "any", "cc", "all_cc", "noncc")) return(names(LICENSE_ABBR))
    if (x %in% c("wikicommons", "wikimedia", "commons")) return(c("cc0", "cc-by", "cc-by-sa"))
    if (x == "none") return("rights_reserved")
  }
  if (any(!x %in% c(names(LICENSE_ABBR), "rights_reserved"))) stop("Unknown photo license.")
  unique(x)
}

.license_url <- function(x) {
  x <- tolower(x)
  out <- rep(NA_character_, length(x))
  out[!is.na(x) & x == "cc0"] <- "https://creativecommons.org/publicdomain/zero/1.0/"
  i <- !is.na(x) & x %in% setdiff(names(LICENSE_ABBR), "cc0")
  # API codes do not identify a license version; link to the license family.
  out[i] <- paste0("https://creativecommons.org/licenses/", sub("^cc-", "", x[i]), "/")
  out
}
