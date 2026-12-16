# Phone ↔ watch protocol

All messages are Connect IQ app messages (dictionaries with string keys). Keys are short to keep Bluetooth traffic low.
Every message has a type field `t`.

## Phone → watch

### `nav` – turn-by-turn state (about once per second while guiding)

| key  | type          | meaning |
|------|---------------|---------|
| `m`  | int           | maneuver base code (table below) |
| `sd` | int           | side: 0 = right, 1 = left |
| `rx` | int           | roundabout exit number (0 = unknown) |
| `ra` | int           | roundabout exit direction, base code `STRAIGHT/TURN/SLIGHT/SHARP/UTURN` |
| `rs` | int           | roundabout exit side: 0 = right, 1 = left |
| `cw` | int           | 1 = clockwise roundabout (left-hand traffic) |
| `d`  | int           | metres to the maneuver |
| `s`  | string        | road name / instruction target (max 40 chars) |
| `ln` | array<string> | lanes, left to right. Each string lists the lane's directions, one char each (see below). An **upper-case** char is the recommended direction. Empty array = no lane data. |
| `te` | int           | seconds to destination |
| `de` | int           | metres to destination |
| `tr` | int           | traffic delay: 0 none/unknown, 1 light, 2 medium, 3 heavy |
| `ns` | int           | 1 guiding, 2 rerouting, 3 arrived |
| `v`  | float         | speed m/s |
| `h`  | float         | course in degrees (0 = north), -1 if unknown/standing |
| `la`, `lo` | float   | current position |

Maneuver base codes: `1 STRAIGHT, 2 TURN, 3 SLIGHT, 4 SHARP, 5 UTURN, 6 FORK, 7 RAMP_OFF, 8 RAMP_ON, 9 MERGE, 10 ROUNDABOUT, 11 DEST, 12 FERRY, 13 DEPART, 0 UNKNOWN`.

Lane direction chars: `s` straight, `l` left, `r` right, `a` slight left, `b` slight right, `x` sharp left, `y` sharp right, `u` U-turn left, `v` U-turn right.
Example: `["l", "s", "sR"]` = left-turn lane, straight lane, straight-or-right lane (right recommended).

### `map` – map image (every ~4 s while guiding)

| key  | meaning |
|------|---------|
| `u`  | full Google Maps Static API URL (north-up, centred on `la/lo`, route drawn as `path`) |
| `la`, `lo` | image centre |
| `z`  | zoom level used |
| `sz` | requested pixel size (square) |

### `fav` – favourites for the watch menu: `n` = array of names (max 8)

### `end` – guidance stopped

## Watch → phone

| `t`    | fields | meaning |
|--------|--------|---------|
| `hi`   | `w` = map image size in px, `v` = protocol version (1) | watch app opened |
| `bye`  | – | watch app closed (phone stops sending map images) |
| `go`   | `i` = favourite index | start navigation to favourite `i` |
| `stop` | – | stop guidance |
