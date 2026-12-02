#' Find candidate iNaturalist photos without downloading images
#'
#' Convenience wrapper around download_inat_photos with download = FALSE.
#' Candidates have not been verified for remote file availability. The observation
#' quota and individual photo license rules are the same as the main workflow.
#' @param ... Arguments to download_inat_photos, except download.
#' @return Invisible photo-level data.table with run_summary attribute.
#' @examples
#' \dontrun{
#' candidates <- find_inat_photos(taxon_name = "Ipomoea purpurea", maxresults = 10)
#' }
#' @export
find_inat_photos <- function(...) {
  args <- list(...)
  if ("download" %in% names(args)) stop("find_inat_photos always uses download = FALSE.")
  do.call(download_inat_photos, c(args, list(download = FALSE)))
}
