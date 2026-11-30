import subprocess, sys

SCRIPT = "D:/Projects/WOW_Addons/.manners-selftest-tmp/looks-gemini/gemini.py"
OUT = "D:/Projects/WOW_Addons/.manners-selftest-tmp/looks-gemini/urgent"
REF = OUT + "/r3-p-neon-01.jpg"

PROMPT = (
    "Repaint the attached neon frame as a clean final game asset. A square frame made only of light: a thin"
    " bright red outer line and a thin bright red inner line with a narrow dark gap between them, perfectly"
    " straight and square, crisp, with hot near-white cores to the lines, and a soft even red bloom glowing"
    " outward from the outer line and faintly inward from the inner line. The background everywhere, inside and"
    " outside the frame, is PURE BLACK (#000000), flat, with no texture, no slate, no glass, no reflections, no"
    " vignette. The frame is centred and fills about 70 percent of the picture, the bloom fading to pure black"
    " before the picture's edges. Perfectly symmetrical. No letters, words, numbers, symbols, flames or sparks."
)

subprocess.run([sys.executable, SCRIPT, "--out", OUT, "--prefix", "r4-neon", "--count", "2",
                "--aspect", "1:1", "--size", "2K", "--ref", REF, "--prompt", PROMPT], check=False)
