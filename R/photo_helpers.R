#' Extract iNaturalist photo_id from an image URL
#'
#' Works for both static.iNaturalist and Open Data URLs, e.g.:
#'   https://static.inaturalist.org/photos/71002344/large.jpg?1581761020
#'   https://inaturalist-open-data.s3.amazonaws.com/photos/71002344/large.jpg
#'
#' @param urls Character vector of image URLs.
#' @return Integer vector of photo_id (NA if not parsable).
#' @author Guillermo Huerta Ramos
#' @seealso [extension_from_url()], [opendata_photo_url()]
#' @examples
#' photo_id_from_url("https://static.inaturalist.org/photos/123/large.jpg")
#' @export
photo_id_from_url <- function(urls) {
  if (length(urls) == 0L) return(integer())
  ids <- sub(".*/photos/([0-9]+)/.*", "\\1", urls)
  has <- grepl("/photos/[0-9]+/", urls)
  ids[!has] <- NA_character_
  as.integer(ids)
}

#' Extract file extension from an iNaturalist image URL
#'
#' Strips any query string and returns the lowercase extension (e.g. "jpg",
#' "jpeg", "png").
#'
#' @param urls Character vector of image URLs.
#' @return Character vector of extensions, NA if not parsable.
#' @author Guillermo Huerta Ramos
#' @seealso [photo_id_from_url()]
#' @examples
#' extension_from_url("https://static.inaturalist.org/photos/123/large.jpg?1")
#' @export
extension_from_url <- function(urls) {
  if (length(urls) == 0L) return(character())
  base <- sub("\\?.*$", "", urls)
  ext  <- sub("^.*\\.([A-Za-z0-9]+)$", "\\1", base)
  has  <- grepl("\\.[A-Za-z0-9]+$", base)
  ext[!has] <- NA_character_
  tolower(ext)
}

# Internal folder-name helper.
sanitize_species <- function(x) {
  x <- as.character(x)
  x[is.na(x) | !nzchar(x)] <- "unknown_species"
  x <- gsub("[^A-Za-z0-9._-]+", "_", x)
  x[x %in% c(".", "..")] <- "query"
  x
}
