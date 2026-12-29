# What BBCGameKit/Web/web.sh needs to know about this game.
NAME="Exploding Fist"
KIND=painted                              # its scoreboard is painted with Core Graphics; shaders.js has the rest, which Metal draws
APP_FILES=(Renderer Retro1985Renderer NextGen2027Renderer Batch GameScene InputManager KeyboardChordStabilizer AudioEngine ClassicAudioSynth NextGenAudioSynth)
PICTURES=(Sources/ExplodingFistApp/Resources/HiRes=HiRes)
FONTS=('Palatino-Bold:°•—' 'MonospacedDigitSystem-Bold@'{13,14,15,16,17,18,20,22,32,36}':°•—')      # the sizes in NextGen2027Renderer.swift
ART=(Atlas)                               # Export.swift draws the strip's lettering with this
PORT=8149                                 # where ./web.sh serve puts it on this Mac
take() {
  FILES=("$BUILD/made/glyphs.txt=glyphs.txt")        # made by Export.swift
  # The strip's lettering comes ready drawn, and Join.swift has the class that finds each letter in it.
  web "$FROM/Atlas.swift" | sed '/^\/\/\/ Builds the single texture atlas/,$d' > "$APP/AtlasTypes.swift"
  echo 'let shaderSource = ""' > "$APP/Shaders.swift"
  # Pictures go straight from the page to WebGL, and the scoreboard is painted on a sheet of the page's.
  perl -0pi -e 's/aTex\.replace\(.*?bytesPerRow: atlas\.width \* 4\)/aTex.webFill(atlas.picture)/s' "$APP/Renderer.swift"
  perl -0pi -e 's/(static func resourceURL\(name: String, ext: String\) -> URL\? \{).*?\n    \}\n/$1 Bundle.main.resourceURL?.appendingPathComponent("HiRes\/\\(name).\\(ext)") }\n/s;
    s/        var bytes = \[UInt8\]\(repeating: 0, count: w \* h \* 4\)\n.*?(        let desc = )/$1/s; s/tex\.replace\([^\n]*withBytes: bytes[^\n]*\n.*?        return tex\n/tex.webFill(cgImg)\n        return tex\n/s;
    s/    private var hudPixels = [^\n]*\n//; s/        hudPixels\.withUnsafeMutableBytes \{ raw in\n.*?memset[^\n]*\n/        do {\n/s; s/CGContext\(data: base,/CGContext(data: nil,/;
    s/        \}\n        hTex\.replace\([^\n]*\n/            if let painted = ctx.makeImage() { hTex.webFill(painted) }\n        }\n/' "$APP/NextGen2027Renderer.swift"
  sed -i '' 's/%016llx/%016x/' "$TO/ExplodingFistCore/Trace.swift"
  # The script of moments that the Mac's --snapshot saves, for the tests
  { echo 'import AppleShims'; echo 'import ExplodingFistCore'; echo 'enum Snapshot {'; echo '    static func run(_ scene: GameScene, _ shoot: (String) -> Void) {'
    sed -n '/^        \/\/ 00: /,/^        \/\/ 120-frame/{ /^        \/\/ 120-frame/d; p; }' "$FROM/Snapshot.swift"; echo '    }'; echo '}'; } > "$APP/Snapshot.swift"
}
