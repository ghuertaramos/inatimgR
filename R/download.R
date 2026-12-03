# Core helpers and downloader for the iNaturalist Open Dataset (AWS)

#' @keywords internal
OPENDATA_BASE <- "https://inaturalist-open-data.s3.amazonaws.com"

#' @keywords internal
STATIC_BASE <- "https://static.inaturalist.org"

#' @keywords internal
VALID_SIZES <- c("square", "thumb", "small", "medium", "large", "original")

#' @keywords internal
LICENSE_ABBR <- list(
  "cc0"          = "CC0",
  "cc-by"        = "CC-BY",
  "cc-by-sa"     = "CC-BY-SA",
  "cc-by-nd"     = "CC-BY-ND",
  "cc-by-nc"     = "CC-BY-NC",
  "cc-by-nc-sa"  = "CC-BY-NC-SA",
  "cc-by-nc-nd"  = "CC-BY-NC-ND"
)

#' @keywords internal
`%||%` <- function(x, y) {
  if (is.null(x) || length(x) == 0L || all(is.na(x))) y else x
}

#' @keywords internal
normalize_ext_vec <- function(ext, n, default = "jpg") {
  if (is.null(ext) || length(ext) == 0L) {
    ext <- rep(default, n)
  } else {
    if (length(ext) == 1L) ext <- rep(ext, n)
    if (length(ext) != n) {
      stop(
        "normalize_ext_vec(): 'ext' must be length 1 or the same length as 'photo_id'. ",
        "Got length(ext)=", length(ext), " and n=", n, "."
      )
    }
  }
  
  ext <- tolower(as.character(ext))
  ext[is.na(ext) | !nzchar(ext)] <- default
  ext
}

#' Build a static.iNaturalist image URL
#'
#'   https://static.inaturalist.org/photos/{photo_id}/{size}.{ext}
#'
#' @keywords internal
#' @noRd
static_photo_url <- function(photo_id, size = "large", ext = "jpg") {
  size <- match.arg(tolower(size), VALID_SIZES)
  
  photo_id <- as.integer(photo_id)
  n <- length(photo_id)
  
  ext <- normalize_ext_vec(ext, n, default = "jpg")
  
  paste0(STATIC_BASE, "/photos/", photo_id, "/", size, ".", ext)
}

#' Build an iNaturalist Open Data image URL
#'
#' Construct URLs from photo IDs without making network requests.
#' @param photo_id Numeric vector of iNaturalist photo IDs.
#' @param size Image version: square, thumb, small, medium, large, or original.
#' @param ext File extension, length one or matching photo_id.
#' @return Character vector of AWS image URLs. Availability is not checked.
#' @author Guillermo Huerta Ramos
#' @seealso [download_photos()], [photo_id_from_url()]
#' @examples
#' opendata_photo_url(c(123, 456), size = "medium", ext = "jpg")
#' @export
opendata_photo_url <- function(photo_id, size = "large", ext = "jpg") {
  size <- match.arg(tolower(size), VALID_SIZES)
  
  photo_id <- as.integer(photo_id)
  n <- length(photo_id)
  
  ext <- normalize_ext_vec(ext, n, default = "jpg")
  
  paste0(OPENDATA_BASE, "/photos/", photo_id, "/", size, ".", ext)
}

#' Generate attribution strings from metadata (vectorised)
#'
#' Follows iNaturalist Open Dataset attribution guidance:
#' - CC0: "name or login, no rights reserved (CC0)"
#' - Other CC: "© name or login, some rights reserved (license abbreviation)"
#'
#' @param observer_name Character vector of observer names (may contain NA).
#' @param observer_login Character vector of observer logins/handles (may contain NA).
#' @param license_code Character vector of license codes (e.g. 'cc0','cc-by','cc-by-nc').
#' @return Character vector of attribution strings.
#' @author Guillermo Huerta Ramos
#' @details Missing license codes are not treated as permission to reuse an image.
#' @seealso [download_inat_photos()]
#' @examples
#' attribution(observer_login = "example_observer", license_code = "cc-by")
#' @export
attribution <- function(observer_name  = NA_character_,
                        observer_login = NA_character_,
                        license_code   = NA_character_) {
  n <- max(length(observer_name), length(observer_login), length(license_code))
  if (n == 0L) return(character(0))
  
  observer_name  <- rep_len(observer_name,  n)
  observer_login <- rep_len(observer_login, n)
  license_code   <- rep_len(license_code,   n)
  
  who <- ifelse(!is.na(observer_name) & nzchar(observer_name),
                observer_name,
                ifelse(!is.na(observer_login) & nzchar(observer_login),
                       observer_login,
                       "Unknown"))
  
  lc <- tolower(ifelse(is.na(license_code), "", license_code))
  
  out <- character(n)
  
  is_cc0 <- lc == "cc0"
  if (any(is_cc0)) {
    out[is_cc0] <- sprintf("%s, no rights reserved (CC0)", who[is_cc0])
  }
  
  if (any(!is_cc0)) {
    lc_non  <- lc[!is_cc0]
    who_non <- who[!is_cc0]
    
    abbr_non <- toupper(lc_non)
    
    known <- lc_non %in% names(LICENSE_ABBR)
    if (any(known)) {
      abbr_non[known] <- unlist(LICENSE_ABBR[lc_non[known]], use.names = FALSE)
    }
    
    out[!is_cc0] <- sprintf("\u00A9 %s, some rights reserved (%s)", who_non, abbr_non)
  }
  
  missing <- !nzchar(lc) | lc == "none"
  out[missing] <- sprintf("%s, all rights reserved or license unknown", who[missing])
  out
}

#' Filter a photos table by license and/or id
#'
#' Works with any table that has `photo_id` and `extension`. License information
#' can be in 'license', 'license_code', or 'photo_license'.
#'
#' @param photos data.table with at least 'photo_id' and 'extension'.
#' @param licenses Character vector of license codes to keep (lowercase).
#'   If NULL, keep all licenses.
#' @param photo_ids Optional numeric vector of photo_ids to keep.
#' @param limit Optional integer; return only the first N rows after filtering.
#' @return Filtered data.table with at least photo_id and extension.
#' @author Guillermo Huerta Ramos
#' @details This filters photo rows, not observation quotas. It makes no requests.
#' @seealso [find_inat_photos()], [download_photos()]
#' @examples
#' photos <- data.table::data.table(photo_id = c(1, 2), extension = "jpg",
#'                                  license_code = c("cc0", "cc-by-nc"))
#' filter_photos(photos, licenses = "cc0")
#' @export
filter_photos <- function(photos,
                          licenses  = NULL,
                          photo_ids = NULL,
                          limit     = NULL) {
  stopifnot(data.table::is.data.table(photos))
  dt <- data.table::copy(photos)
  
  lic_cols <- intersect(c("license", "license_code", "photo_license"), names(dt))
  
  if (!is.null(licenses)) {
    licenses <- tolower(licenses)
    if (!length(lic_cols)) {
      cli::cli_alert_warning("No license column found; skipping license filter.")
    } else {
      lic_col <- lic_cols[1L]
      dt <- dt[tolower(get(lic_col)) %in% licenses]
    }
  }
  
  if (!is.null(photo_ids)) {
    dt <- dt[photo_id %in% photo_ids]
  }
  
  if (!is.null(limit)) {
    dt <- dt[seq_len(min(limit, .N))]
  }
  
  dt[]
}

#' @keywords internal
.safe_stem <- function(stem, pid, size) {
  stem <- as.character(stem %||% NA_character_)
  if (is.na(stem) || !nzchar(stem)) stem <- sprintf("%s_%s", pid, size)
  # prevent path separators / traversal
  stem <- gsub("[/\\\\]+", "_", stem)
  stem
}

#' Download photos from the iNaturalist Open Dataset (or static)
#'
#' Given a table of photo ids and extensions, download images directly from:
#' - https://inaturalist-open-data.s3.amazonaws.com (open-licensed photos)
#' - https://static.inaturalist.org (may include non-open licenses)
#'
#' If column `file_stem` exists, it is used for output file naming:
#'   `{dest_dir}/{file_stem}.{ext}`
#' Otherwise defaults to:
#'   `{dest_dir}/{photo_id}_{size}.{ext}`
#'
#' @param photos data.table with columns 'photo_id' and 'extension'.
#'   Optional: 'file_stem' for custom filenames.
#' @param dest_dir Directory to save files.
#' @param size Image size ('square','thumb','small','medium','large','original').
#' @param source One of 'opendata' or 'static' (URL host selection).
#' @param overwrite Logical; if TRUE, re-download and overwrite existing files.
#' @param timeout Numeric timeout in seconds for each HTTP request.
#' @param connect_timeout Numeric connect timeout in seconds.
#' @param verbose Logical; if TRUE, log each URL being downloaded.
#' @param progress Logical; show download progress.
#' @return data.table with columns: photo_id, size, ext, url, path, status
#'   plus file_stem if provided.
#' @author Guillermo Huerta Ramos
#' @details This low-level function does not discover observations, apply license
#'   filters, or write a manifest. Preserve candidate metadata alongside its return
#'   value. Existing nonempty files are skipped unless overwrite is TRUE.
#' @seealso [download_inat_photos()], [find_inat_photos()], [filter_photos()]
#' @examples
#' \dontrun{
#' candidates <- find_inat_photos(taxon_name = "Ipomoea purpurea", maxresults = 5)
#' files <- download_photos(candidates[status == "planned"], dest_dir = "images")
#' }
#' @export
download_photos <- function(photos,
                            dest_dir        = "downloads",
                            size            = "large",
                            source          = c("opendata", "static"),
                            overwrite       = FALSE,
                            timeout         = 60,
                            connect_timeout = 10,
                            verbose         = FALSE,
                            progress        = TRUE) {
  stopifnot(data.table::is.data.table(photos))
  req_cols <- c("photo_id", "extension")
  if (!all(req_cols %in% names(photos))) {
    stop("download_photos(): 'photos' must contain columns: ", paste(req_cols, collapse = ", "))
  }
  
  size   <- match.arg(tolower(size), VALID_SIZES)
  source <- match.arg(tolower(source), c("opendata","static"))
  
  fs::dir_create(dest_dir)
  n <- nrow(photos)
  
  pb <- if (isTRUE(progress)) cli::cli_progress_bar(
    sprintf("Downloading %s photos (%s) via %s",
            format(n, big.mark = ","), size, source),
    total = n
  ) else NULL
  
  h <- curl::new_handle()
  curl::handle_setopt(h, timeout = timeout, connecttimeout = connect_timeout)
  
  ext_candidates <- function(ext0, size) {
    ext0 <- tolower(as.character(ext0 %||% ""))
    ext0 <- ext0[nzchar(ext0)]
    
    if (size != "original") {
      base <- c("jpg","jpeg")
      if (length(ext0) && !(ext0 %in% base)) base <- c(base, ext0)
      return(unique(base))
    }
    
    if (!length(ext0)) return(c("jpg","jpeg","png"))
    unique(c(ext0, setdiff(c("jpg","jpeg","png"), ext0)))
  }
  
  url_for <- function(pid, size, ext) {
    if (source == "static") static_photo_url(pid, size = size, ext = ext)
    else                   opendata_photo_url(pid, size = size, ext = ext)
  }
  
  has_file_stem <- "file_stem" %in% names(photos)
  res <- vector("list", n)
  
  for (i in seq_len(n)) {
    pid  <- as.integer(photos$photo_id[i])
    ext0 <- photos$extension[i]
    
    if (is.na(pid)) stop("download_photos(): photo_id is NA at row ", i)
    
    tried_exts <- ext_candidates(ext0, size)
    
    status    <- "skipped"
    ok        <- FALSE
    url_used  <- NA_character_
    out_used  <- NA_character_
    ext_used  <- tried_exts[1]
    
    stem_in <- if (has_file_stem) photos$file_stem[i] else NA_character_
    stem <- .safe_stem(stem_in, pid = pid, size = size)
    
    # ---- skip if exists (only when !overwrite) ----
    if (!isTRUE(overwrite)) {
      for (e in tried_exts) {
        e <- tolower(e)
        out_try <- as.character(fs::path(dest_dir, sprintf("%s.%s", stem, e)))
        if (fs::file_exists(out_try) && isTRUE(file.info(out_try)$size > 0)) {
          ext_used <- e
          url_used <- url_for(pid, size, e)
          out_used <- out_try
          ok <- TRUE
          status <- "skipped"
          break
        }
      }
    }
    
    # ---- download attempts ----
    if (!ok) {
      status <- "error"
      for (e in tried_exts) {
        e <- tolower(e)
        url_try <- url_for(pid, size, e)
        out_try <- as.character(fs::path(dest_dir, sprintf("%s.%s", stem, e)))
        
        # keep last attempt for manifest even on failure
        url_used <- url_try
        out_used <- out_try
        ext_used <- e
        
        if (isTRUE(verbose)) message(sprintf(">> [%d/%d] %s", i, n, url_try))
        
        ok <- FALSE
        temp_path <- tempfile(".inatimgR-", tmpdir = dest_dir)
        error_message <- NA_character_
        tryCatch({
          curl::curl_download(url_try, destfile = temp_path, mode = "wb", handle = h)
          if (!isTRUE(file.info(temp_path)$size > 0)) stop("Empty image response")
          if (!file.copy(temp_path, out_try, overwrite = TRUE)) stop("Cannot save downloaded image")
          ok <- TRUE
        }, error = function(e) { error_message <<- conditionMessage(e) })
        unlink(temp_path)
        
        if (ok) {
          status <- "ok"
          break
        }
      }
    }
    
    row <- data.table::data.table(
      photo_id = pid,
      size     = as.character(size),
      ext      = as.character(ext_used),
      url      = as.character(url_used),
      path     = as.character(out_used),
      status   = as.character(status),
      error_message = if (status == "error") error_message else NA_character_,
      bytes = if (ok) as.numeric(file.info(out_used)$size) else NA_real_,
      checksum_md5 = if (ok) unname(tools::md5sum(out_used)) else NA_character_
    )
    
    if (has_file_stem) row[, file_stem := as.character(stem)]
    
    res[[i]] <- row
    
    if (isTRUE(progress)) cli::cli_progress_update(id = pb)
  }
  
  if (isTRUE(progress)) cli::cli_progress_done(id = pb)
  
  data.table::rbindlist(res, use.names = TRUE, fill = TRUE, ignore.attr = TRUE)
}
