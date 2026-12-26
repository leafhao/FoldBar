from pathlib import Path

build = Path(".build/release").resolve()
app = build / "FoldBar.app"
files = [str(app)]
symlinks = {"Applications": "/Applications"}
icon = str(app / "Contents/Resources/FoldBar.icns")
background = str(build / "background.png")
window_rect = ((180, 160), (560, 320))
icon_locations = {"FoldBar.app": (138, 182), "Applications": (422, 182)}
icon_size = 104
text_size = 14
