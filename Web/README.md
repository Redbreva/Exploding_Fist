# The Way of the Exploding Fist on the web

The Mac game, running in a browser: the 1985 ZX Spectrum picture and the Hi-Res one, one player or two, and the charging bull, with keys or controllers.
The fighting, screens, drawing and sound are the Mac game's own source, compiled to WebAssembly and drawn with WebGL 2. The download is about 7.8 MB, most of it
the Hi-Res pictures and lettering.

```zsh
./web.sh build                      # puts the site in ~/Developer/Builds/Exploding-Fist-Web/site
./web.sh serve                      # plays it on this Mac
./web.sh test <pictures folder>     # plays it in a hidden, silent copy of Chrome
```

The tools and the page are shared by all the games and are in [BBCGameKit](https://github.com/Redbreva/BBCGameKit/tree/main/Web),
which must be cloned to `~/Developer/BBCGameKit` first. Its README says what else is needed, how to put the site on a web server, and
how the web version differs from the Mac's.

| File | What |
|---|---|
| `game.sh` | The game's name, files, lettering and port, for the shared tools, and the few lines of the Mac's source that are changed on the way |
| `shaders.js` | The shaders of `Shaders.swift`, written again for WebGL. A change to one needs the same change in the other |
| `look.js` | How the sound is played, and which `Shift` is which |
| `Join.swift` | Joins the game to the page: what `main.swift`'s window does on the Mac, and what the tests ask |
| `Export.swift` | Draws the key strip's lettering on the Mac with the game's own `Atlas.swift`, to be packed as a picture |
| `test.mjs` | What the shared test needs to know about the game |

The keys are the Mac game's. These things are different:

- **The number keys** `1` to `9`, `0`, `-` and `=` do the same as `F1` to `F12`, as browsers and Windows use some of those. While you type a name for the scores, the digits are digits.
- **Full screen** is `F10`, or `Cmd+Ctrl+F` or `Cmd+F` on a Mac and `Ctrl+F` elsewhere. The browser uses `Esc` to leave full screen, so there it may need a second press to leave the fight.
- **The scores and settings** are kept by the browser, for this site only. Clearing the site's data deletes them.
- **Two controllers** work as on the Mac: `F8` gives each player one (`2P PAD`). The browser sees a controller only after a button on it is pressed.
- **WebGL 2** is needed, for both pictures.

`Join.swift` can also draw the pictures that the Mac's `--snapshot` saves, and run the Mac's `--trace`, in the browser (`test_picture` and `test_trace`).
The trace is the same as the Mac's. The 1985 pictures are the same to within 2 parts in 255, and the Hi-Res ones but for the smoothing of edges and lettering.
