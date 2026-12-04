library(tidyverse)
library(arrow)
library(sf)

sf_use_s2(FALSE)

archive <- path.expand("~/Dropbox/Projects/2023/December/wisc-elections-archive")
ward.gis <- path.expand("~/Dropbox/Projects/2026/september/ward-gis")
out.root <- "election-results/source-geo"

for (level in c("reporting-units", "mcd", "muni")) {
  dir.create(file.path(out.root, level), recursive = TRUE, showWarnings = FALSE)
}

file.copy(
  file.path(ward.gis, "reporting-units-simplified/2026-nov.fgb"),
  file.path(out.root, "reporting-units/2026-NOVEMBER.fgb"),
  overwrite = TRUE
)

all.mcd <- read_rds(file.path(archive, "gis/all-mcd.rds"))
election.units <- open_dataset(file.path(archive, "processed-data/parquet")) |>
  filter(year == 2026, month == "NOVEMBER") |>
  distinct(mcd_fips) |>
  collect() |>
  mutate(mcd_fips = as.character(mcd_fips))

mcd.1 <- election.units |>
  inner_join(all.mcd, by = "mcd_fips") |>
  mutate(timediff = abs(year - 2026)) |>
  group_by(mcd_fips) |>
  slice_min(order_by = timediff, n = 1, with_ties = FALSE) |>
  ungroup()

mcd.2 <- mcd.1 |>
  st_sf() |>
  st_make_valid() |>
  mutate(area = st_area(geometry)) |>
  arrange(area) |>
  st_difference() |>
  arrange(mcd_fips)
stopifnot(nrow(mcd.1) == nrow(mcd.2))

mcd.3 <- mcd.2 |>
  st_collection_extract("POLYGON")
if (nrow(mcd.3) > nrow(mcd.2)) {
  mcd.3 <- mcd.3 |>
    group_by(mcd_fips, area) |>
    summarise(geometry = st_combine(geometry), .groups = "drop")
}
stopifnot(nrow(mcd.3) == nrow(mcd.2))

mcd.3 |>
  select(mcd_fips) |>
  rmapshaper::ms_simplify(keep_shapes = TRUE) |>
  st_write(file.path(out.root, "mcd/2026-NOVEMBER.fgb"), delete_dsn = TRUE, quiet = TRUE)

mcd.3 |>
  mutate(muni_fips = paste0("55", str_sub(mcd_fips, -5, -1))) |>
  group_by(muni_fips) |>
  summarise(geometry = st_combine(geometry), .groups = "drop") |>
  rmapshaper::ms_simplify(keep_shapes = TRUE) |>
  st_write(file.path(out.root, "muni/2026-NOVEMBER.fgb"), delete_dsn = TRUE, quiet = TRUE)
