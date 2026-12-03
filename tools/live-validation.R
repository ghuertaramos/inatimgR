# Live integration checks. Run from the inatimgR repository root.
# These make real API requests and small AWS transfers; ordinary package tests do not.
run_random_live_tests <- function() {
  required <- c("data.table", "curl", "fs", "cli", "jsonlite")
  missing <- required[!vapply(required, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing)) stop("Install missing dependencies: ", paste(missing, collapse = ", "))
  stopifnot(file.exists("R/workflow.R"))
  e <- new.env(parent = globalenv())
  for (f in list.files("R", pattern = "[.]R$", full.names = TRUE)) sys.source(f, e)
  root <- tempfile(paste0("live_", format(Sys.time(), "%Y%m%d_%H%M%S"), "_"), tmpdir = "downloads")
  dir.create(root, recursive = TRUE)
  root <- normalizePath(root, winslash = "/")
  set.seed(20261203)
  pool <- c("Ipomoea hederifolia", "Ipomoea purpurea", "Danaus plexippus",
            "Apis mellifera", "Harmonia axyridis", "Passer domesticus",
            "Canis latrans", "Monstera deliciosa")
  species <- sample(pool, 4)
  sizes <- sample(c("small", "medium", "large", "original"))
  modes <- sample(c("wikicommons", "cc-by", "open", "wikicommons"))
  summary <- list(); reports <- list(); plans <- list(); downloads <- list()
  add_case <- function(label, fun) {
    cat("\n=== ", label, " ===\n", sep = "")
    Sys.sleep(1) # separate independent calls as well as the client's internal pacing
    start <- Sys.time(); warns <- character(); state <- "PASS"; error <- ""
    value <- tryCatch(withCallingHandlers(fun(), warning = function(w) {
      warns <<- c(warns, conditionMessage(w)); invokeRestart("muffleWarning")
    }), error = function(err) { state <<- "FAIL"; error <<- conditionMessage(err); NULL })
    if (is.list(value) && isTRUE(value$skip)) { state <- "SKIP"; error <- value$reason }
    summary[[length(summary) + 1L]] <<- data.frame(test = label, status = state,
      elapsed_seconds = as.numeric(difftime(Sys.time(), start, units = "secs")),
      warning = paste(warns, collapse = " | "), detail = error)
    write.csv(do.call(rbind, summary), file.path(root, "test_summary.csv"), row.names = FALSE)
    saveRDS(reports, file.path(root, "reports.rds"))
    cat(state, if (nzchar(error)) paste0(": ", error) else "", "\n", sep = "")
    invisible(value)
  }
  fetch <- function(folder, ...) e$download_inat_photos(..., dest_dir = file.path(root, folder),
    timeout = 30, connect_timeout = 10, max_requests = 2, progress = FALSE)
  selected <- function(r) r[r$status %in% c("planned", "ok", "skipped"), ]
  image_check <- function(paths, size) {
    limit <- c(small = 240, medium = 500, large = 1024, original = 2048)[size]
    for (path in unique(paths)) {
      stopifnot(file.exists(path), file.info(path)$size > 0)
      con <- file(path, "rb"); sig <- readBin(con, "raw", 12); close(con)
      jpeg <- length(sig) >= 3 && identical(as.integer(sig[1:3]), c(255L,216L,255L))
      png <- length(sig) >= 8 && identical(as.integer(sig[1:8]), c(137L,80L,78L,71L,13L,10L,26L,10L))
      stopifnot(jpeg || png)
      pixels <- NULL
      if (jpeg && requireNamespace("jpeg", quietly = TRUE)) pixels <- jpeg::readJPEG(path)
      if (png && requireNamespace("png", quietly = TRUE)) pixels <- png::readPNG(path)
      if (!is.null(pixels)) stopifnot(max(dim(pixels)[1:2]) <= limit)
    }
  }
  validate <- function(r, n, live = FALSE, first = TRUE, licenses = NULL, size = "small") {
    stopifnot(data.table::is.data.table(r))
    s <- attr(r, "run_summary"); good <- selected(r)
    stopifnot(nrow(s) == 1L, s$completed_observations == n,
      data.table::uniqueN(good$observation_id) == n)
    if (first) stopifnot(!anyDuplicated(good$observation_id))
    if (!is.null(licenses)) stopifnot(all(good$license_code %in% e$.photo_licenses(licenses)))
    if (live) {
      stopifnot(all(grepl("^https://inaturalist-open-data[.]s3[.]amazonaws[.]com/", good$url)),
        all(unname(tools::md5sum(good$path)) == good$checksum_md5),
        all(as.numeric(file.info(good$path)$size) == good$bytes))
      image_check(good$path, size)
    } else stopifnot(!any(file.exists(good$path)))
    stopifnot(all(good$permission_status == "unknown"), s$elapsed_seconds >= 0,
              !is.na(s$query_finished_at_utc))
    invisible(good)
  }
  cat("Seed: 20261203\nSpecies: ", paste(species, collapse = ", "),
      "\nOutput: ", root, "\n", sep = "")
  for (i in seq_along(species)) {
    local({
      j <- i; sp <- species[j]
      add_case(paste("preview", sp), function() {
        r <- fetch(paste0("preview_",j), taxon_name = sp, maxresults = 3, download = FALSE,
          date_from = "2023-01-01", date_to = "2025-12-31", photo_license = modes[j], size = sizes[j])
        reports[[paste0("preview_",j)]] <<- r
        validate(r, 3, licenses = modes[j])
        stopifnot(all(as.Date(selected(r)$observed_on) >= as.Date("2023-01-01")),
          all(as.Date(selected(r)$observed_on) <= as.Date("2025-12-31")))
        plans[[j]] <<- r
      })
      add_case(paste("AWS download", sp, sizes[j], modes[j]), function() {
        r <- fetch(paste0("images_",j), taxon_name = sp, maxresults = 2,
          date_from = "2023-01-01", date_to = "2025-12-31", photo_license = modes[j], size = sizes[j])
        reports[[paste0("images_",j)]] <<- r
        good <- validate(r, 2, live = TRUE, licenses = modes[j], size = sizes[j])
        stopifnot(all(good$status == "ok"),
          attr(r,"run_totals")$bytes_downloaded == sum(good$bytes))
        downloads[[j]] <<- r
      })
    })
  }
  add_case("existing files are skipped", function() {
    stopifnot(length(downloads) >= 1L, !is.null(downloads[[1]]))
    r <- fetch("images_1", taxon_name = species[1], maxresults = 2,
      date_from = "2023-01-01", date_to = "2025-12-31", photo_license = modes[1], size = sizes[1])
    reports$repeat_download <<- r
    good <- validate(r, 2, live = TRUE, licenses = modes[1], size = sizes[1])
    stopifnot(all(good$status == "skipped"), attr(r,"run_totals")$bytes_downloaded == 0)
  })
  add_case("overwrite replaces matches without clearing folder", function() {
    sentinel <- file.path(root,"images_1","keep_this_file.txt"); writeLines("keep",sentinel)
    r <- fetch("images_1", taxon_name = species[1], maxresults = 2, overwrite = TRUE,
      date_from = "2023-01-01", date_to = "2025-12-31", photo_license = modes[1], size = sizes[1])
    reports$overwrite <<- r
    good <- validate(r, 2, live = TRUE, licenses = modes[1], size = sizes[1])
    stopifnot(all(good$status == "ok"), file.exists(sentinel))
  })
  add_case("all photos from one multi-photo observation", function() {
    choice <- NULL; choice_species <- NULL
    for (i in seq_along(plans)) {
      r <- plans[[i]]; if (is.null(r)) next
      eligible <- r[r$license_code %in% names(e$LICENSE_ABBR), ]
      counts <- eligible[, .N, by = observation_id]
      ids <- counts[N >= 2 & N <= 5]$observation_id
      if (length(ids)) { choice <- eligible[observation_id == ids[1]]; choice_species <- species[i]; break }
    }
    if (is.null(choice)) return(list(skip=TRUE,reason="No small multi-photo observation in this seeded preview sample"))
    r <- fetch("all_photos", taxon_name = choice_species, id = choice$observation_id[1],
      maxresults = 1, photos = "all", photo_license = "open", size = "small")
    reports$all_photos <<- r
    validate(r, 1, live = TRUE, first = FALSE, licenses = "open", size = "small")
    attempted <- r[r$status %in% c("ok","skipped","error"), ]
    stopifnot(setequal(attempted$photo_id, choice$photo_id))
  })
  add_case("Mexico bounds, dates, all quality grades", function() {
    r <- fetch("geography", taxon_name = "Ipomoea hederifolia", maxresults = 2,
      download = FALSE, quality = "all", photo_license = "open",
      date_from = "2020-01-01", date_to = "2025-12-31", bounds = c(14,-118,33,-86))
    reports$geography <<- r
    good <- validate(r, 2, licenses = "open")
    stopifnot(all(good$latitude >= 14 & good$latitude <= 33),
      all(good$longitude >= -118 & good$longitude <= -86),
      all(as.Date(good$observed_on) >= as.Date("2020-01-01")),
      all(as.Date(good$observed_on) <= as.Date("2025-12-31")))
  })
  add_case("needs-ID quality filter", function() {
    r <- fetch("needs_id", taxon_name = "Harmonia axyridis", maxresults = 2,
      download = FALSE, quality = "needs_id", photo_license = "open", year = 2025)
    reports$needs_id <<- r
    good <- validate(r, 2, licenses = "open")
    stopifnot(all(good$quality_grade_returned == "needs_id"))
  })
  add_case("flowering annotation", function() {
    r <- fetch("flowering", taxon_name = "Ipomoea hederifolia", maxresults = 2,
      download = FALSE, annotation = c(12,13), photo_license = "open", year = 2025)
    reports$flowering <<- r
    good <- validate(r, 2, licenses = "open")
    annotated <- vapply(good$annotations_json, function(x) {
      a <- jsonlite::fromJSON(x,simplifyVector=FALSE)
      any(vapply(a,function(z) isTRUE(z$controlled_attribute_id == 12 && z$controlled_value_id == 13),logical(1)))
    },logical(1))
    stopifnot(all(annotated))
  })
  add_case("observer filter from a real returned observation", function() {
    stopifnot(length(downloads) >= 1L, !is.null(downloads[[1]]))
    who <- selected(downloads[[1]])$observer_login[1]
    r <- fetch("observer", taxon_name = species[1], user_id = who,
      maxresults = 1, download = FALSE, photo_license = "open")
    reports$observer <<- r
    good <- validate(r, 1, licenses = "open")
    stopifnot(all(good$observer_login == who))
  })
  add_case("photo metadata matches the live API", function() {
    stopifnot(length(downloads) >= 1L, !is.null(downloads[[1]]))
    row <- selected(downloads[[1]])[1]
    o <- e$.inat_get_json(paste0("observations/", row$observation_id))$results[[1]]
    ph <- Filter(function(x) x$id == row$photo_id, o$photos)[[1]]
    stopifnot(identical(as.character(ph$license_code), row$license_code),
              identical(as.character(o$user$login), row$observer_login))
    reports$raw_observation <<- o
  })
  add_case("project filter from a real associated project", function() {
    o <- reports$raw_observation
    if (is.null(o)) return(list(skip=TRUE,reason="Raw observation lookup unavailable"))
    ids <- unique(c(unlist(o$project_ids),
      unlist(lapply(o$project_observations,function(x)x$project_id)),
      unlist(lapply(o$non_traditional_projects,function(x)x$id))))
    if (!length(ids)) return(list(skip=TRUE,reason="Selected observation has no returned project membership"))
    r <- fetch("project", project_id = ids[1], maxresults = 1,
      download = FALSE, quality = "all", photo_license = "open")
    reports$project <<- r
    validate(r, 1, licenses = "open")
  })
  add_case("deliberate typo never silently substituted", function() {
    r <- fetch("typo", taxon_name = "Ipomoea notarealtaxonzzzz", maxresults = 1, download = FALSE)
    reports$typo <<- r
    stopifnot(attr(r,"run_summary")$stop_reason == "name_not_found", nrow(selected(r)) == 0)
  })
  add_case("valid taxon but no eligible future observations", function() {
    r <- fetch("empty", taxon_name = "Ipomoea hederifolia", maxresults = 1,
      date_from = "2099-01-01", date_to = "2099-01-02", download = FALSE)
    reports$empty <<- r
    s <- attr(r,"run_summary")
    stopifnot(s$name_status == "active", s$completed_observations == 0,
      grepl("none match these filters",s$diagnostic))
  })
  result <- do.call(rbind,summary)
  write.csv(result,file.path(root,"test_summary.csv"),row.names=FALSE)
  saveRDS(reports,file.path(root,"reports.rds"))
  print(result[,c("test","status","detail")],row.names=FALSE)
  cat("\nResults:",root,"\n")
  if (any(result$status == "FAIL")) stop(sum(result$status == "FAIL")," live check(s) failed; inspect test_summary.csv")
  invisible(list(output_dir=root,summary=result,reports=reports))
}
live_validation <- run_random_live_tests()
