-- Shared pixel sprites (lib.kit.draw.sprites), a draw module `(S, theme,
-- draw)` a package names in its manifest's `draw`: 12 x 12 base glyphs and
-- 16 x 16 hero shell sprites drawn at whole pixels under
-- `tokens.extra.halo.sprites`.
local ui = require("morf.ui")

local SPRITES = {
  activity = "M1 6h2V4h1V2h1v2h1v3h1v1h1V6h1V5h2v1h-1v1H9v2H8v1H7V9H6V8H5V6H4v1H1z",
  book = "M1 2h4v1h2V2h4v8H7v1H5v-1H1zM2 3v6h3V4H4V3zM10 3H8v1H7v5h3z",
  box = "M4 1h4v1h2v1h1v6h-1v1H8v1H4v-1H2V9H1V3h1V2h2zM4 2v1H3v1h2v1h2V4h2V3H8V2zM2 5v3h1v1h2V6H4V5zM10 5H8v1H7v3h2V8h1z",
  branch = "M1 1h3v3H3v3h1V6h3V5h2V4H8V1h3v3h-1v2H8v1H5v1H4v3H1V8h1V4H1zM2 2v1h1V2zM9 2v1h1V2zM2 9v1h1V9z",
  builds = "M5 1h2v2H5zM5 9h2v2H5zM1 5h2v2H1zM9 5h2v2H9zM2 2h2v2H2zM8 2h2v2H8zM2 8h2v2H2zM8 8h2v2H8zM4 4h4v4H4zM5 5v2h2V5z",
  check = "M1 6h2v1h1v1h1V7h1V6h1V5h1V4h1V3h2v2h-1v1H9v1H8v1H7v1H6v1H4V9H3V8H2V7H1z",
  clock = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1zM3 2v1H2v6h1v1h6V9h1V3H9V2zM5 3h1v3h2v1H5z",
  copy = "M1 3h8v8H1zM2 4v6h6V4zM3 1h8v8h-1V2H3z",
  database = "M3 1h6v1h2v8H9v1H3v-1H1V2h2zM3 2v1h6V2zM2 4v2h1v1h6V6h1V4H9v1H3V4zM2 7v2h1v1h6V9h1V7H9v1H3V7z",
  disk = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1zM3 2v1H2v6h1v1h6V9h1V3H9V2zM4 4h4v4H4zM5 5v2h2V5z",
  drive = "M1 2h10v8H1zM2 3v6h8V3zM3 6h2v2H3zM6 7h3v1H6z",
  folder = "M1 2h4v1h1v1h5v6H1zM2 5v4h8V5z",
  fork = "M1 1h3v3H3v1h6V4H8V1h3v3h-1v2H7v2h1v3H4V8h1V6H2V4H1zM2 2v1h1V2zM9 2v1h1V2zM5 9v1h2V9z",
  globe = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1zM3 2v1H2v2h2V3h1V2zM9 2H7v1h1v2h2V3H9zM2 7v2h1v1h2V9H4V7zM10 7H8v2H7v1h2V9h1zM5 4v1h2V4zM5 7v1h2V7z",
  issue = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1zM3 2v1H2v6h1v1h6V9h1V3H9V2zM5 5h2v2H5z",
  key = "M6 1h4v1h1v4h-1v1H6v1H5v1H4v2H1V8h1V7h1V6h1V5h1V2h1zM7 3v2h2V3z",
  list = "M1 2h2v2H1zM5 2h6v2H5zM1 5h2v2H1zM5 5h6v2H5zM1 8h2v2H1zM5 8h6v2H5z",
  lock = "M4 1h4v1h1v3h2v6H1V5h2V2h1zM5 2v1H4v2h4V3H7V2zM2 6v4h8V6zM5 7h2v2H5z",
  overview = "M1 1h4v4H1zM2 2v2h2V2zM7 1h4v4H7zM8 2v2h2V2zM1 7h4v4H1zM2 8v2h2V8zM7 7h4v4H7zM8 8v2h2V8z",
  paths = "M3 1h4v1h1v1h1v4H8v1h1v1h1v1h1v1H9v-1H8V9H7V8H3V7H2V6H1V3h1V2h1zM3 2v1H2v3h1v1h4V6h1V3H7V2z",
  plus = "M5 2h2v3h3v2H7v3H5V7H2V5h3z",
  pr = "M1 1h3v3H3v4h1v3H1V8h1V4H1zM2 2v1h1V2zM2 9v1h1V9zM7 1h1v1h2v1h1v8H8V8h1V4H8v1H7V4H6V3H5V2h2zM9 9v1h1V9z",
  private = "M4 1h4v1h1v3h2v6H1V5h2V2h1zM5 2v1H4v2h4V3H7V2zM2 6v4h8V6zM5 7h2v2H5z",
  remove = "M2 5h8v2H2z",
  repo = "M3 1h8v9H3v1H2v-1H1V3h1V2h1zM3 2v6h7V2H8v4L7 5 6 6V2z",
  search = "M3 1h4v1h1v1h1v4H8v1h1v1h1v1h1v1H9v-1H8V9H7V8H3V7H2V6H1V3h1V2h1zM3 2v1H2v3h1v1h4V6h1V3H7V2z",
  server = "M1 1h10v4H1zM2 2v2h8V2zM3 3h2v1H3zM1 7h10v4H1zM2 8v2h8V8zM3 9h2v1H3z",
  settings = "M1 3h2V2h3v1h5v1H6v1H3V4H1zM1 8h5V7h3v1h2v1H9v1H6V9H1z",
  shield = "M5 1h2v1h3v1h1v4h-1v1H9v1H8v1H7v1H5v-1H4V9H3V8H2V7H1V3h1V2h3zM5 3H3v4h1v1h1v1h2V8h1V7h1V3H7V2H5z",
  star = "M5 1h2v2h1v1h3v2h-1v1H9v2h1v2H8v-1H7V9H5v1H4v1H2V9h1V7H2V6H1V4h3V3h1zM5 4v1H3v1h1v3h1V8h2v1h1V6h1V5H7V4z",
  user = "M4 1h4v1h1v3H8v1H4V5H3V2h1zM5 2v1H4v1h1v1h2V4h1V3H7V2zM3 7h6v1h1v1h1v2H1V9h1V8h1zM4 8v1H3v1h6V9H8V8z",
  x = "M2 2h2v1h1v1h2V3h1V2h2v2H9v1H8v2h1v1h1v2H8V9H7V8H5v1H4v1H2V8h1V7h1V5H3V4H2z",
  wifi = "M3 2h6v1h2v1H9V3H3v1H1V3h2zM4 5h4v1h1v1H7V6H5v1H3V6h1zM5 8h2v2H5z",
  bluetooth = "M5 1h1v10H5zM3 3h1v1H3zM4 4h1v1H4zM4 7h1v1H4zM3 8h1v1H3zM6 1h1v1H6zM7 2h1v1H7zM8 3h1v1H8zM7 4h1v1H7zM6 5h1v2H6zM7 7h1v1H7zM8 8h1v1H8zM7 9h1v1H7zM6 10h1v1H6z",
  volume = "M1 4h3V3h1V2h2v8H5V9H4V8H1zM8 4h1v4H8zM10 2h1v8h-1z",
  volume_off = "M1 4h3V3h1V2h2v8H5V9H4V8H1zM8 4h1v1h1V4h1v1h-1v2h1v1h-1V7H9v1H8V7h1V5H8V4z",
  brightness = "M5 1h2v2H5zM5 9h2v2H5zM1 5h2v2H1zM9 5h2v2H9zM2 2h1v1H2zM9 2h1v1H9zM2 9h1v1H2zM9 9h1v1H9zM4 4h4v4H4z",
  battery = "M1 3h9v2h1v2h-1v2H1V3zM2 4v4h7V4H2zM3 5h4v2H3V5z",
  bell = "M5 1h2v1h2v2h1v4h1v1H1V8h1V4h1V2h2V1zM4 3h4v1h1v4H3V4h1V3zM5 10h2v1H5z",
  moon = "M4 1h3v1H6v1H4v4h1v1h1v1h2V8h1V7h1v3H9v1H5v-1H4V9H3V8H2V3h1V2h1V1z",
  power = "M5 1h2v5H5V1zM3 2h1v2H3v4h6V4H8V2h1v1h1v6H9v1H3V9H2V3h1V2z",
  mic = "M4 1h4v5H4V1zM2 5h1v2h6V5h1v3H7v2h2v1H3v-1h2V8H2V5z",
  headphones = "M3 2h6v1h1v6H8V6h1V4H3v2h1v3H2V3h1V2z",
  terminal = "M1 2h10v8H1V2zM2 3v6h8V3H2zM3 4h1v1h1v1H4v1H3V6h1V5H3V4zM6 7h3v1H6V7z",
  calendar = "M1 2h2V1h1v1h4V1h1v1h2v9H1V2zM2 4v6h8V4H2zM3 5h2v2H3V5zM7 5h2v2H7V5z",
  bolt = "M6 1h3v1H8v2h2v1H9v1H8v1H7v1H6v2H4V8h1V6H3V5h1V4h1V3h1V1z",
  keyboard = "M1 3h10v6H1V3zM2 4v4h8V4H2zM3 5h1v1H3zM5 5h1v1H5zM7 5h1v1H7zM3 7h6v1H3z",
  camera = "M4 2h4v1h3v7H1V3h3V2zM2 4v5h8V4H2zM5 5h2v3H5V5z",
  tune = "M1 3h4V2h2v3H5V4H1V3zM7 3h4v1H7V3zM1 8h2v1H1V8zM3 7h2v3H3V7zM5 8h6v1H5V8z",
  palette = "M3 1h6v1h2v5H9v1H7v2H4V9H2V7H1V3h2V2zM3 3h2v2H3zM7 3h2v2H7zM3 6h2v2H3z",
  play = "M3 2h2v1h2v1h2v1h1v2H9v1H7v1H5v1H3V2z",
  pause = "M2 2h3v8H2V2zM7 2h3v8H7V2z",
  skip_next = "M2 2h2v1h2v1h2v4H6v1H4v1H2V2zM9 2h2v8H9V2z",
  skip_prev = "M1 2h2v8H1V2zM8 2h2v8H8V9H6V8H4V4h2V3h2V2z",
  chevron_right = "M4 2h2v1h1v1h1v1h1v2H8v1H7v1H6v1H4V8h1V7h1V5H5V4H4V2z",
  expand_more = "M2 4h2v1h1v1h2V5h1V4h2v2H9v1H8v1H7v1H5V8H4V7H3V6H2V4z",
  dnd = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1V1zM3 2v1H2v6h1v1h6V9h1V3H9V2H3zM3 5h6v2H3V5z",
  airplane = "M5 1h2v3h4v2H7v2h2v2H7V9H5v1H3V8h2V6H1V4h4V1z",
  display = "M1 2h10v7H1V2zM2 3v5h8V3H2zM4 10h4v1H4v-1z",
  memory = "M3 3h6v6H3V3zM4 4v4h4V4H4zM4 1h1v2H4V1zM7 1h1v2H7V1zM4 9h1v2H4V9zM7 9h1v2H7V9zM1 4h2v1H1V4zM1 7h2v1H1V7zM9 4h2v1H9V4zM9 7h2v1H9V7z",
  speed = "M3 2h6v1h1v1h1v4h-1v1H2V8H1V4h1V3h1V2zM3 3v1H2v4h8V4H9V3H3zM6 5h2v2H6V5z",
}

-- 16 x 16 hero pixel-art sprites used when size >= 16.
local SPRITES_16 = {
  overview = "M2 2h5v5H2zM3 3v3h3V3zM9 2h5v5H9zM10 3v3h3V3zM2 9h5v5H2zM3 10v3h3v-3zM9 9h5v5H9zM10 10v3h3v-3z",
  wifi = "M4 2h8v1H4zM2 3h3v1H2zM11 3h3v1h-3zM1 4h2v1H1zM13 4h2v1h-2zM5 6h6v1H5zM3 7h3v1H3zM10 7h3v1h-3zM6 9h4v1H6zM5 10h2v1H5zM9 10h2v1H9zM7 12h2v2H7z",
  bluetooth = "M7 1h2v14H7zM9 2h1v1H9zM10 3h2v1h-2zM11 4h2v1h-2zM10 5h2v1h-2zM9 6h1v1H9zM9 9h1v1H9zM10 10h2v1h-2zM11 11h2v1h-2zM10 12h2v1h-2zM9 13h1v1H9zM3 4h2v1H3zM4 5h2v1H4zM5 6h2v1H5zM6 7h1v2H6zM5 9h2v1H5zM4 10h2v1H4zM3 11h2v1H3z",
  volume = "M1 5h7v6H1zM5 4h3v1H5zM6 3h2v1H6zM7 2h1v1H7zM5 11h3v1H5zM6 12h2v1H6zM7 13h1v1H7zM10 5h1v1h-1zM11 6h1v4h-1zM10 10h1v1h-1zM12 3h1v1h-1zM13 4h1v1h-1zM14 5h1v6h-1zM13 11h1v1h-1zM12 12h1v1h-1z",
  volume_off = "M1 5h7v6H1zM5 4h3v1H5zM6 3h2v1H6zM7 2h1v1H7zM5 11h3v1H5zM6 12h2v1H6zM7 13h1v1H7zM10 5h1v1h-1zM14 5h1v1h-1zM11 6h1v1h-1zM13 6h1v1h-1zM12 7h1v2h-1zM11 9h1v1h-1zM13 9h1v1h-1zM10 10h1v1h-1zM14 10h1v1h-1z",
  brightness = "M7 1h2v2H7zM7 13h2v2H7zM1 7h2v2H1zM13 7h2v2h-2zM3 3h1v1H3zM4 4h1v1H4zM12 3h1v1h-1zM11 4h1v1h-1zM3 12h1v1H3zM4 11h1v1H4zM12 12h1v1h-1zM11 11h1v1h-1zM6 5h4v1H6zM6 10h4v1H6zM5 6h1v4H5zM10 6h1v4h-1z",
  bell = "M7 1h2v1H7zM5 2h6v1H5zM4 3h8v1H4zM3 4h2v5H3zM11 4h2v5h-2zM2 9h3v1H2zM11 9h3v1h-3zM1 10h14v2H1zM6 13h4v1H6zM7 14h2v1H7z",
  moon = "M6 1h3v1H6zM4 2h4v1H4zM3 3h3v1H3zM2 4h3v2H2zM1 6h3v3H1zM1 9h4v1H1zM2 10h4v1H2zM14 10h1v1h-1zM2 11h5v1H2zM12 11h3v1h-3zM3 12h11v1H3zM4 13h9v1H4zM6 14h5v1H6zM11 3h2v2h-2z",
  battery = "M1 4h12v8H1zM2 5v6h10V5zM3 6h2v4H3zM6 6h2v4H6zM9 6h2v4H9zM13 6h2v4h-2z",
  power = "M7 1h2v7H7zM3 3h2v1H3zM11 3h2v1h-2zM2 4h2v1H2zM12 4h2v1h-2zM1 5h2v6H1zM13 5h2v6h-2zM2 11h2v1H2zM12 11h2v1h-2zM3 12h2v1H3zM11 12h2v1h-2zM4 13h8v1H4zM5 14h6v1H5z",
  mic = "M6 1h4v1H6zM5 2h6v6H5zM6 8h4v1H6zM2 7h1v3H2zM13 7h1v3h-1zM3 10h1v1H3zM12 10h1v1h-1zM4 11h8v1H4zM7 12h2v2H7zM4 14h8v1H4z",
  headphones = "M5 1h6v1H5zM3 2h2v1H3zM11 2h2v1h-2zM2 3h1v1H2zM13 3h1v1h-1zM1 4h1v4H1zM14 4h1v4h-1zM1 8h3v1H1zM12 8h3v1h-3zM1 9h4v4H1zM11 9h4v4h-4zM1 13h3v1H1zM12 13h3v1h-3z",
  settings = "M7 1h2v2H7zM3 3h2v1H3zM6 3h4v1H6zM11 3h2v1h-2zM3 4h10v1H3zM4 5h8v1H4zM3 6h3v1H3zM10 6h3v1h-3zM1 7h5v2H1zM10 7h5v2h-5zM3 9h3v1H3zM10 9h3v1h-3zM4 10h8v1H4zM3 11h10v1H3zM3 12h2v1H3zM6 12h4v1H6zM11 12h2v1h-2zM7 13h2v2H7z",
  search = "M4 1h4v1H4zM2 2h2v1H2zM8 2h2v1H8zM2 3h1v1H2zM9 3h1v1H9zM1 4h1v4H1zM10 4h1v4h-1zM2 8h1v1H2zM9 8h1v1H9zM2 9h2v1H2zM8 9h3v1H8zM4 10h4v1H4zM10 10h2v1h-2zM11 11h2v1h-2zM12 12h2v1h-2zM13 13h2v1h-2zM14 14h1v1h-1z",
  lock = "M5 1h6v1H5zM4 2h8v1H4zM4 3h2v3H4zM10 3h2v3h-2zM2 6h12v2H2zM2 8h2v5H2zM12 8h2v5h-2zM7 9h2v3H7zM2 13h12v2H2z",
  private = "M5 1h6v1H5zM4 2h8v1H4zM4 3h2v3H4zM10 3h2v3h-2zM2 6h12v2H2zM2 8h2v5H2zM12 8h2v5h-2zM7 9h2v3H7zM2 13h12v2H2z",
  terminal = "M1 2h14v12H1zM2 3v10h12V3zM3 5h2v1H3zM4 6h2v1H4zM5 7h2v2H5zM4 9h2v1H4zM3 10h2v1H3zM8 9h4v2H8z",
  calendar = "M4 1h2v1H4zM10 1h2v1h-2zM1 2h14v13H1zM2 3v2h12V3zM2 6v8h12V6zM4 7h2v2H4zM7 7h2v2H7zM10 7h2v2h-2zM4 11h2v2H4zM7 11h2v2H7zM10 11h2v2h-2z",
  bolt = "M10 1h2v1h-2zM8 2h3v1H8zM7 3h4v1H7zM6 4h4v1H6zM5 5h4v1H5zM4 6h5v1H4zM3 7h10v2H3zM7 9h5v1H7zM7 10h4v1H7zM6 11h4v1H6zM5 12h4v1H5zM5 13h3v1H5zM4 14h2v1H4z",
  keyboard = "M1 3h14v10H1zM2 4v8h12V4zM3 5h2v1H3zM7 5h2v1H7zM11 5h2v1h-2zM3 7h1v1H3zM5 7h2v1H5zM9 7h2v1H9zM12 7h1v1h-1zM4 9h8v2H4z",
  camera = "M5 2h6v1H5zM4 3h1v1H4zM11 3h1v1h-1zM1 4h4v1H1zM11 4h4v1h-4zM1 5h1v8H1zM14 5h1v8h-1zM1 13h14v1H1zM12 5h1v1h-1zM6 6h4v1H6zM6 11h4v1H6zM5 7h1v4H5zM10 7h1v4h-1zM7 8h2v2H7z",
  tune = "M1 3h3v1H1zM7 3h8v1H7zM4 2h3v3H4zM5 3v1h1V3zM1 7h8v1H1zM12 7h3v1h-3zM9 6h3v3H9zM10 7v1h1V7zM1 11h4v1H1zM8 11h7v1H8zM5 10h3v3H5zM6 11v1h1v-1z",
  palette = "M4 1h8v1H4zM2 2h2v1H2zM12 2h2v1h-2zM1 3h1v7H1zM14 3h1v6h-1zM9 9h6v1H9zM2 10h1v2H2zM9 10h1v3H9zM3 12h1v1H3zM4 13h5v1H4zM3 5h2v2H3zM6 3h2v2H6zM10 4h2v2h-2zM4 9h2v2H4z",
  play = "M3 2h2v1H3zM3 3h4v1H3zM3 4h6v1H3zM3 5h8v1H3zM3 6h10v1H3zM3 7h11v2H3zM3 9h10v1H3zM3 10h8v1H3zM3 11h6v1H3zM3 12h4v1H3zM3 13h2v1H3z",
  pause = "M3 2h3v12H3zM10 2h3v12h-3z",
  skip_next = "M2 2h2v1H2zM2 3h3v1H2zM2 4h5v1H2zM2 5h6v1H2zM2 6h8v1H2zM2 7h9v2H2zM2 9h8v1H2zM2 10h6v1H2zM2 11h5v1H2zM2 12h3v1H2zM2 13h2v1H2zM12 2h2v12h-2z",
  skip_prev = "M2 2h2v12H2zM12 2h2v1h-2zM11 3h3v1h-3zM9 4h5v1H9zM8 5h6v1H8zM6 6h8v1H6zM5 7h9v2H5zM6 9h8v1H6zM8 10h6v1H8zM9 11h5v1H9zM11 12h3v1h-3zM12 13h2v1h-2z",
  chevron_right = "M5 2h2v1H5zM6 3h2v1H6zM7 4h2v1H7zM8 5h2v1H8zM9 6h2v1H9zM10 7h2v2h-2zM9 9h2v1H9zM8 10h2v1H8zM7 11h2v1H7zM6 12h2v1H6zM5 13h2v1H5z",
  expand_more = "M2 5h1v2H2zM3 6h1v2H3zM4 7h1v2H4zM5 8h1v2H5zM6 9h1v2H6zM7 10h2v2H7zM9 9h1v2H9zM10 8h1v2h-1zM11 7h1v2h-1zM12 6h1v2h-1zM13 5h1v2h-1z",
  dnd = "M5 1h6v1H5zM3 2h2v1H3zM11 2h2v1h-2zM2 3h1v2H2zM13 3h1v2h-1zM1 5h1v6H1zM14 5h1v6h-1zM2 11h1v2H2zM13 11h1v2h-1zM3 13h2v1H3zM11 13h2v1h-2zM5 14h6v1H5zM4 7h8v2H4z",
  airplane = "M7 1h2v3H7zM6 4h4v1H6zM4 5h8v1H4zM2 6h12v1H2zM1 7h14v1H1zM1 8h4v1H1zM7 8h2v3H7zM11 8h4v1h-4zM6 11h4v1H6zM4 12h8v1H4zM4 13h2v1H4zM7 13h2v2H7zM10 13h2v1h-2z",
  display = "M1 2h14v9H1zM2 3v7h12V3zM7 11h2v2H7zM4 13h8v1H4z",
  memory = "M3 3h10v10H3zM4 4v8h8V4zM6 6h4v4H6zM4 1h2v2H4zM7 1h2v2H7zM10 1h2v2h-2zM4 13h2v2H4zM7 13h2v2H7zM10 13h2v2h-2zM1 4h2v2H1zM1 7h2v2H1zM1 10h2v2H1zM13 4h2v2h-2zM13 7h2v2h-2zM13 10h2v2h-2z",
  speed = "M5 3h6v1H5zM3 4h2v1H3zM11 4h2v1h-2zM2 5h1v1H2zM13 5h1v1h-1zM1 6h1v5H1zM14 6h1v5h-1zM2 11h1v1H2zM13 11h1v1h-1zM3 12h10v1H3zM7 9h2v2H7zM9 8h1v1H9zM10 7h1v1h-1zM11 6h1v1h-1z",
  check = "M12 3h2v1h-2zM11 4h3v1h-3zM10 5h3v1h-3zM9 6h3v1H9zM2 7h2v1H2zM8 7h3v1H8zM2 8h3v1H2zM7 8h3v1H7zM3 9h6v1H3zM4 10h4v1H4zM5 11h2v1H5z",
}

-- Material Symbols names to the sprite drawn for them.
local NAMES = {
  account_circle = "user",
  account_tree = "branch",
  add = "plus",
  book = "book",
  build = "builds",
  check = "check",
  check_small = "check",
  clear = "x",
  close = "x",
  code = "repo",
  content_copy = "copy",
  dashboard = "overview",
  database = "database",
  dns = "server",
  done = "check",
  error = "issue",
  folder = "folder",
  folder_open = "folder",
  fork_right = "fork",
  format_list_bulleted = "list",
  grid_view = "overview",
  hard_drive = "drive",
  inventory_2 = "box",
  key = "key",
  language = "globe",
  list = "list",
  lock = "lock",
  lock_outline = "private",
  menu_book = "book",
  merge = "pr",
  monitoring = "activity",
  person = "user",
  public = "globe",
  route = "paths",
  save = "disk",
  schedule = "clock",
  search = "search",
  security = "shield",
  settings = "settings",
  shield = "shield",
  star = "star",
  storage = "database",
  view_list = "list",
  vpn_key = "key",
  remove = "remove",
  wifi = "wifi",
  wifi_1_bar = "wifi",
  wifi_2_bar = "wifi",
  network_wifi = "wifi",
  bluetooth = "bluetooth",
  bluetooth_connected = "bluetooth",
  bluetooth_searching = "bluetooth",
  volume_up = "volume",
  volume_down = "volume",
  volume_mute = "volume_off",
  volume_off = "volume_off",
  brightness_6 = "brightness",
  brightness_high = "brightness",
  brightness_medium = "brightness",
  brightness_low = "brightness",
  light_mode = "brightness",
  dark_mode = "moon",
  battery_full = "battery",
  battery_charging_full = "battery",
  battery_std = "battery",
  notifications = "bell",
  notifications_active = "bell",
  notifications_none = "bell",
  power_settings_new = "power",
  mic = "mic",
  mic_none = "mic",
  headphones = "headphones",
  terminal = "terminal",
  calendar_today = "calendar",
  event = "calendar",
  bolt = "bolt",
  flash_on = "bolt",
  keyboard = "keyboard",
  camera = "camera",
  photo_camera = "camera",
  tune = "tune",
  palette = "palette",
  apps = "overview",
  play_arrow = "play",
  pause = "pause",
  skip_next = "skip_next",
  skip_previous = "skip_prev",
  chevron_right = "chevron_right",
  expand_more = "expand_more",
  do_not_disturb_on = "dnd",
  do_not_disturb_off = "dnd",
  airplane_mode_active = "airplane",
  airplanemode_active = "airplane",
  nightlight = "moon",
  bedtime = "moon",
  computer = "display",
  monitor = "display",
  desktop_windows = "display",
  wallpaper = "display",
  screenshot = "camera",
  memory = "memory",
  speed = "speed",
}

local PLACE = { "id", "x", "y", "anchors", "visible", "opacity", "scale", "z", "translate_x", "translate_y",
  "rotation", "transform_origin_x", "transform_origin_y", "accessible_name", "accessible_hidden" }

return function(_, theme, draw)
  local H = (theme.extra or {}).halo or {}
  if not H.sprites then return end
  local P, icon = theme.P, draw.icon

  local function key_of(name)
    if type(name) == "function" then name = name() end
    return NAMES[name] or ""
  end

  local function sprite12(name) return SPRITES[key_of(name)] end
  local function sprite16(name) return SPRITES_16[key_of(name)] end

  function draw.icon(name, size, color, props)
    local dyn = type(name) == "function"
    size = size or 16
    local use16 = size >= 16
    local static_d, grid
    if not dyn then
      local key = key_of(name)
      if use16 and SPRITES_16[key] then
        static_d, grid = SPRITES_16[key], 16
      else
        static_d, grid = SPRITES[key], 12
      end
      if not static_d then return icon(name, size, color, props) end
    end
    props = props or {}
    local w, h = props.width or size, props.height or size
    local fill = color or function() return P().window_fg end
    if not dyn then
      local cell = math.max(1, math.floor(size / grid))
      local px = grid * cell
      local vb = { 0, 0, grid, grid }
      if w == px and h == px then
        local p = { width = px, height = px, view_box = vb, d = static_d,
          fill_rule = "evenodd", fill_color = fill }
        for _, key in ipairs(PLACE) do p[key] = props[key] end
        if p.accessible_name == nil and p.accessible_hidden == nil then p.accessible_hidden = true end
        if props.behavior then
          p.behavior = {}
          for key, value in pairs(props.behavior) do
            if key ~= "axes" then p.behavior[key == "color" and "fill_color" or key] = value end
          end
        end
        local path = ui.Path(p)
        if draw.reink_with then draw.reink_with(path, function(c) path.fill_color = c end) end
        return path
      end
      local p = { anchors = { center_in = true }, width = px, height = px, view_box = vb,
        d = static_d, fill_rule = "evenodd", fill_color = fill }
      if props.behavior and props.behavior.color then p.behavior = { fill_color = props.behavior.color } end
      local path = ui.Path(p)
      local box = { width = w, height = h, path }
      for _, key in ipairs(PLACE) do box[key] = props[key] end
      if box.accessible_name == nil and box.accessible_hidden == nil then box.accessible_hidden = true end
      if props.behavior then
        local beh = {}
        for key, value in pairs(props.behavior) do
          if key ~= "axes" and key ~= "color" then beh[key] = value end
        end
        if next(beh) ~= nil then box.behavior = beh end
      end
      local node = ui.Item(box)
      if draw.reink_with then draw.reink_with(node, function(c) path.fill_color = c end) end
      return node
    end
    local px12 = 12 * math.max(1, math.floor(size / 12))
    local face_props = { anchors = { center_in = true }, fill = props.fill,
      visible = function()
        return (not use16 or sprite16(name) == nil) and sprite12(name) == nil
      end }
    if props.behavior and props.behavior.color then face_props.behavior = { color = props.behavior.color } end
    local face = icon(name, size, fill, face_props)
    local p12_props = { anchors = { center_in = true }, width = px12, height = px12, view_box = { 0, 0, 12, 12 },
      d = function() return sprite12(name) or "" end, fill_rule = "evenodd", fill_color = fill,
      visible = function()
        return (not use16 or sprite16(name) == nil) and sprite12(name) ~= nil
      end }
    if props.behavior and props.behavior.color then p12_props.behavior = { fill_color = props.behavior.color } end
    local path12 = ui.Path(p12_props)
    local path16
    if use16 then
      local px16 = 16 * math.max(1, math.floor(size / 16))
      local p16_props = { anchors = { center_in = true }, width = px16, height = px16, view_box = { 0, 0, 16, 16 },
        d = function() return sprite16(name) or "" end, fill_rule = "evenodd", fill_color = fill,
        visible = function() return sprite16(name) ~= nil end }
      if props.behavior and props.behavior.color then p16_props.behavior = { fill_color = props.behavior.color } end
      path16 = ui.Path(p16_props)
    end
    local box = path16 and { width = w, height = h, face, path12, path16 } or { width = w, height = h, face, path12 }
    for _, key in ipairs(PLACE) do box[key] = props[key] end
    if box.accessible_name == nil and box.accessible_hidden == nil then box.accessible_hidden = true end
    if props.behavior then
      local beh = {}
      for key, value in pairs(props.behavior) do
        if key ~= "axes" and key ~= "color" then beh[key] = value end
      end
      if next(beh) ~= nil then box.behavior = beh end
    end
    local node = ui.Item(box)
    if draw.reink_with then
      draw.reink_with(node, function(c)
        path12.fill_color = c
        if path16 then path16.fill_color = c end
        draw.ink_icon(face, c)
      end)
    end
    return node
  end
end
