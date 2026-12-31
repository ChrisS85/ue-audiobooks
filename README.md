Audiobookshelf
==============

An Audiobookshelf client applet for a Logitech Squeezebox Radio or UE Smart
Radio running the [UE Smart Radio Toolkit](https://github.com/HieronymusFox/ue-smart-radio-toolkit).
It browses the server, opens the books heard recently at their saved position,
and plays them through the radio's player and its stock Now Playing screen.
Preset slots are provided by the Favorites applet (Settings > Favorites);
without it holding a preset key shows a message that it is not installed.

The applet is a 3rd-party package for the UE Smart Radio Toolkit. It relies on
the Toolkit's Standalone Radio Apps package, which supplies the on-radio player
(`StandaloneRadio` / `StreamPlayer`) and the Now Playing screen used here.

Install
-------

The radio needs Community Firmware 9.0.2, Standalone Radio Apps 1.0.21 or newer
and the UE Smart Radio Toolkit 1.1.80 or newer. Install it from the Toolkit's
**3rd party packages** card: copy the package zip to the Toolkit's packages
folder, select it and install. For preset favorite slots also install the
optional [Favorites](https://github.com/ChrisS85/ue-favorites) applet from its
own repository; without it the applet still browses and plays, but holding a
preset key says that Favorites is not installed.

What it does
------------

- **Continue listening** is the first entry of the applet menu: it lists the books
  in progress, newest first, with author, percent and position, and opens the one
  picked at the track that contains its saved position. The preset key opens the
  same list (newest first), so a press costs one screen and no guessing.
- **Browse**: books A-Z, recently added, series (a series opens its books),
  authors (opens the author's books) and free-text search. Lists are ordered by
  the server where it honours the sort (`sort=media.metadata.title` for books,
  `sort=name` for authors and series — a bare `sort=title` is silently ignored)
  and by title on the device for search results. A book's screen offers Resume at
  <position>, Play from start and its details.
- **An audiobook is a queue of tracks.** Each audio file is handed to the
  Standalone Radio player as an ordinary episode station; when a track ends the
  next one is handed over. Forward/back on the device move within the book while
  a book is playing and are the stock keys otherwise.
- **The Now Playing screen is the stock one**: the player publishes the current
  track to the radio's Standalone Base service, so the radio's own screen draws
  title, author, track number and the cover, and Pause/Stop/the knob work as
  they always do. `duration_ms` must be an integer — sbbase parses it with
  `strtoull` and answers `400 invalid_track` (leaving the screen empty) for a
  fractional value.
- **Play** while a book owns the audio resumes a pause, shows the screen while it
  runs, and continues from the position the player holds after a stop — the stock
  handler would restart the whole station, replaying the chapter.
- **Progress is written back** to `/api/session/<id>/sync` every 30 s, on a track
  change and when playback pauses or stops, so the phone app and the radio agree.

Settings (Settings > Audiobookshelf server, also the applet's own menu entry)
----------------------------------------------------------------------------
Servers lists every Audiobookshelf address with its own Name (shown in the
menus), Server, Port, API key, library id (empty = the first book library), the
"report listening position" switch and a connection test; Add new creates one,
Delete asks first and removes that server's resume cache, its favorite entries
in the Favorites applet and its part of a playing queue (stopping playback when
that server is playing).
With one configured server its Continue listening and Browse rows are the
Audiobookshelf menu itself; with several, each server is one row there and
Settings stays at the bottom.

Preset keys
-----------

Preset slots are provided by the optional [Favorites](https://github.com/ChrisS85/ue-favorites)
applet (Settings > Favorites). Hold a preset key while an Audiobookshelf screen
is up and the key is bound to what is on that screen, stored in that slot:

- the **highlighted row's target** when it has one — a book, a series, one author,
  a book list, the recently played list;
- otherwise the **screen itself** — the browse menu, the search screen.

A short press opens the slot through Favorites (directly for one entry, with a
chooser when the slot holds several entries from different applets). Slots are
managed in Settings > Favorites: hold a key to replace a slot, select an entry
there to open, move or remove it. Without the Favorites applet holding a preset
key shows a message saying it is not installed; browsing and playback still work.

Limits worth knowing
--------------------

- **Resume works inside a file, through a byte range.** The server's `file`
  endpoint honours `Range`. To use it, a compatible player is given two station
  fields: `rangeStart` (a byte offset to request) and `positionOffsetMs` (where
  in the file that byte is, added to the reported position). This applet turns
  the saved position into bytes with the file size from the item detail, and
  consumes the offset once so a later revisit of the same track starts at its
  beginning. A 3rd-party package cannot patch the Apps package, so an unpatched
  player does not advertise `SUPPORTS_RANGE`; the applet then falls back to
  starting the containing track at 0 and says so in the log. A byte offset from
  a time offset is exact for constant-bitrate files and slightly off for
  variable-bitrate ones; the decoder resynchronises on the next frame either
  way.
- **Native formats only**: MP3, FLAC (16-bit/48 kHz), AAC, AIFF, WAV and Ogg play
  directly. Books whose files the radio's decoder cannot take (m4b/ALAC, Opus)
  are played through the server's HLS session, which is transcoded — that path
  starts at the beginning of the book and has not been exercised in testing.
- One API key, one server, one library: no per-user accounts, no podcast
  libraries, no ebook support.

Files
-----

| File | Role |
|---|---|
| `package.ini` | package manifest (name, version, author, minimum Toolkit) |
| `Audiobookshelf/AudiobookshelfMeta.lua` | manifest: services, Home and Settings entries, defaults |
| `Audiobookshelf/AudiobookshelfApplet.lua` | the applet: API, browsing, the track queue, progress |
| `Audiobookshelf/strings.txt` | UI strings (token, then `\t<LANG>\t<text>` lines — the leading tab matters) |
| `LICENSE` | MIT license |

API calls used: `GET /api/libraries`, `GET /api/libraries/:id/items`,
`/series`, `/authors`, `/search`, `GET /api/items/:id`,
`GET /api/authors/:id?include=items` (an author's books: neither the item query's
author filter nor a search by name returns them on server 3.0.1),
`POST /api/items/:id/play` (`forceDirectPlay`), `GET /api/me`,
`GET /api/me/items-in-progress`, `POST /api/session/:id/sync`, and the streams
`GET /api/items/:id/file/:ino?token=<key>` (the player sends no headers, so the
key rides in the query; Range is supported by the server even though the radio
does not use it).

Related applets
---------------

These applets use the same UE Smart Radio Toolkit and Standalone Radio Apps
packages. Each has its own repository:

| Applet | What it does | Repository |
|---|---|---|
| Audiobookshelf | Audiobookshelf client with progress sync (this applet) | <https://github.com/ChrisS85/ue-audiobooks> |
| Favorites | Shared favorite slots for preset keys (optional for this applet) | <https://github.com/ChrisS85/ue-favorites> |
| Subsonic | Subsonic / OpenSubsonic music, podcast and radio client | <https://github.com/ChrisS85/ue-subsonic> |
| UPnP Renderer | UPnP / DLNA MediaRenderer for the radio | <https://github.com/ChrisS85/ue-upnp-renderer> |