# Layout of the DMG window for dmgbuild (see release.sh): the app and an Applications link on top,
# over a background with the steps to open an app macOS cannot verify.
# The background is rendered with `PetDesk --export-dmg-background <dir>` and packed into one HiDPI file:
#   tiffutil -cathidpicheck background.png background@2x.png -out Resources/dmg-background.tiff
# Icon positions are icon centers in points and must match the arrow on the background
# (PreviewRenderer.drawDMGBackground).
import os.path

app = defines["app"]
files = [app]
symlinks = {"Applications": "/Applications"}
icon = defines["icon"]
background = defines["background"]

format = "UDZO"
# The background is 640×520; the window bounds also hold the title bar (32 pt on macOS 26).
# A bar Finder may still draw at the bottom covers 28 pt under the steps card.
window_rect = ((200, 120), (640, 552))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
hide_extensions = [os.path.basename(app)]
icon_size = 128
text_size = 13
icon_locations = {
    os.path.basename(app): (160, 165),
    "Applications": (480, 165),
}
